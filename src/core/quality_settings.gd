## Graphics quality presets (SPEC §9.2). Presets change VISUALS ONLY, never physics,
## wakes-as-gameplay, networking or determinism, so players on different presets race fairly.
## v0.4.2: Zero Compatibility/WebGL2 renderer warnings or errors, smart mobile Web auto-preset
## with high-DPR 3D scaling cap and tight directional shadow frustum.
class_name QualitySettings
extends RefCounted

enum Preset { LOW, MEDIUM, HIGH }

## Group whose members implement set_particle_scale(scale: float) (spray, mist, splashes).
const PARTICLE_GROUP: StringName = &"quality_particles"
## Clean camera far plane paired with atmospheric distance fog (130 m -> 350 m).
const CAMERA_FAR_M: float = 360.0

static var current_preset: Preset = Preset.MEDIUM

static func preset_name(preset: Preset) -> String:
	match preset:
		Preset.LOW:
			return "Low"
		Preset.HIGH:
			return "High"
		_:
			return "Medium"

## True when running on WebGL2 / mobile / OpenGL3 Compatibility renderer where Forward+
## features (TAA, FXAA screen-space AA, 4-split PSSM) are unsupported or expensive.
static func is_compatibility_renderer() -> bool:
	if OS.has_feature("web"):
		return true
	var active: String = RenderingServer.get_current_rendering_method()
	if active == "gl_compatibility":
		return true
	if OS.has_feature("mobile"):
		var mob: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))
		if mob == "gl_compatibility":
			return true
	return false

## True on mobile Web browsers (Android Chrome / iOS Safari) where OS.has_feature("mobile") is false.
static func is_mobile_web() -> bool:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		return true
	return false

static func is_mobile_or_web() -> bool:
	return OS.has_feature("web") or OS.has_feature("mobile") or is_mobile_web()

## Default graphics preset: LOW on mobile Web phones, MEDIUM on desktop / non-mobile.
static func default_preset() -> Preset:
	return Preset.LOW if is_mobile_web() else Preset.MEDIUM

static func camera_far_distance() -> float:
	return CAMERA_FAR_M

## Computes a crisp 3D render scale cap for high-DPR phones so 2.6-3.0x DPR screens target
## ~1.25x effective 3D DPR (~35-50% fewer shaded 3D pixels) while 2D HUD text stays native DPR.
static func mobile_3d_scale_for(preset: Preset, dpr: float = -1.0) -> float:
	var base_scale: float = 0.75 if preset == Preset.LOW else 1.0
	if not is_mobile_or_web() and dpr <= 0.0:
		return base_scale
	var eff_dpr: float = dpr if dpr > 0.0 else float(DisplayServer.screen_get_scale())
	if eff_dpr <= 1.0:
		return base_scale
	var target_dpr: float = 1.25 if preset == Preset.LOW else (1.75 if preset == Preset.HIGH else 1.45)
	var min_floor: float = 0.42 if (is_mobile_web() or preset == Preset.LOW) else 0.55
	return clampf(target_dpr / eff_dpr, min_floor, base_scale)

## Configures directional sunlight shadows for crisp visuals at minimal mobile GPU cost.
static func configure_sun_shadows(sun: DirectionalLight3D, preset: Preset) -> void:
	if sun == null:
		return
	if preset == Preset.LOW:
		sun.shadow_enabled = false
		return
	sun.shadow_enabled = true
	if is_mobile_or_web() or is_compatibility_renderer():
		# Single orthogonal shadow cascade tightly fitted around the player's visible stretch.
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 82.0 if preset != Preset.HIGH else 105.0
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.6
		sun.shadow_blur = 1.0
	elif preset == Preset.HIGH:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 160.0
		sun.shadow_bias = 0.025
		sun.shadow_normal_bias = 1.3
		sun.shadow_blur = 1.4
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 110.0
		sun.shadow_bias = 0.03
		sun.shadow_normal_bias = 1.4
		sun.shadow_blur = 1.2

## Applies a preset to a viewport (usually get_viewport()). Safe headless, on WebGL2,
## and on Compatibility/Forward+ renderers with ZERO warnings or editor-only calls.
static func apply_preset(viewport: Viewport, preset: Preset) -> void:
	current_preset = preset
	if OS.has_feature("web"):
		Engine.max_physics_steps_per_frame = 2
	if viewport == null:
		return
	var compat: bool = is_compatibility_renderer()
	var mobile_web: bool = is_mobile_or_web()
	var particle_scale: float = particle_scale_for(preset)

	match preset:
		Preset.LOW:
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.positional_shadow_atlas_size = 512 if mobile_web else 1024
			viewport.scaling_3d_scale = mobile_3d_scale_for(preset)
			if not compat:
				viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				viewport.use_taa = false
		Preset.HIGH:
			viewport.msaa_3d = Viewport.MSAA_2X if mobile_web else Viewport.MSAA_4X
			viewport.positional_shadow_atlas_size = 2048 if mobile_web else 4096
			viewport.scaling_3d_scale = mobile_3d_scale_for(preset)
			if not compat:
				viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				viewport.use_taa = true
		_:
			viewport.msaa_3d = Viewport.MSAA_DISABLED if mobile_web else Viewport.MSAA_2X
			viewport.positional_shadow_atlas_size = 1024 if mobile_web else 2048
			viewport.scaling_3d_scale = mobile_3d_scale_for(preset)
			if not compat:
				viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				viewport.use_taa = true

	if compat:
		# Explicitly leave Forward+-only AA disabled on Compatibility / WebGL2 so zero warnings fire.
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.use_taa = false

	var tree: SceneTree = viewport.get_tree() if viewport.is_inside_tree() else null
	if tree != null:
		for node: Node in tree.get_nodes_in_group(PARTICLE_GROUP):
			if node.has_method(&"set_particle_scale"):
				node.call(&"set_particle_scale", particle_scale)

## Particle amount multiplier for the given preset (for emitters that prefer to poll).
static func particle_scale_for(preset: Preset) -> float:
	match preset:
		Preset.LOW:
			return 0.4
		Preset.HIGH:
			return 1.0
		_:
			return 0.65 if is_mobile_or_web() else 0.7
