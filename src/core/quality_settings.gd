## Graphics quality presets (SPEC §9.2). Presets change VISUALS ONLY, never physics,
## wakes-as-gameplay, networking or determinism, so players on different presets race fairly.
## Default MEDIUM = locked 60 FPS on Greg's PC; HIGH = 120 FPS on Jasper's NVIDIA PC.
class_name QualitySettings
extends RefCounted

enum Preset { LOW, MEDIUM, HIGH }

## Global shader parameter that water shaders read for detail level (0 = low .. 2 = high).
## Workstream 1 declares it in Project Settings > Shader Globals as "water_detail" (float).
const WATER_DETAIL_PARAM: StringName = &"water_detail"
## Group whose members implement set_particle_scale(scale: float) (spray, mist, splashes).
const PARTICLE_GROUP: StringName = &"quality_particles"

static var current_preset: Preset = Preset.MEDIUM

static func preset_name(preset: Preset) -> String:
	match preset:
		Preset.LOW:
			return "Low"
		Preset.HIGH:
			return "High"
		_:
			return "Medium"

## Applies a preset to a viewport (usually get_viewport()). Safe headless and on the
## Compatibility renderer: unsupported features are simply ignored by the renderer.
static func apply_preset(viewport: Viewport, preset: Preset) -> void:
	current_preset = preset
	if viewport == null:
		return
	var water_detail: float = 1.0
	var particle_scale: float = 1.0
	match preset:
		Preset.LOW:
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			viewport.positional_shadow_atlas_size = 1024
			viewport.scaling_3d_scale = 0.75
			water_detail = 0.0
			particle_scale = 0.4
		Preset.HIGH:
			viewport.msaa_3d = Viewport.MSAA_4X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			viewport.positional_shadow_atlas_size = 4096
			viewport.scaling_3d_scale = 1.0
			water_detail = 2.0
			particle_scale = 1.0
		_:
			viewport.msaa_3d = Viewport.MSAA_2X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			viewport.positional_shadow_atlas_size = 2048
			viewport.scaling_3d_scale = 1.0
			water_detail = 1.0
			particle_scale = 0.7
	viewport.use_taa = preset != Preset.LOW
	if RenderingServer.global_shader_parameter_get_list().has(WATER_DETAIL_PARAM):
		RenderingServer.global_shader_parameter_set(WATER_DETAIL_PARAM, water_detail)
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
			return 0.7
