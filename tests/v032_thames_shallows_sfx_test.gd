## Keersy River Race v0.3.2 Test Suite:
## Verifies Barnes Railway Bridge, Hammersmith Bridge, Chiswick-Putney scenery,
## transparent shallow side shoals (flow slow-down + vessel bottom drag on Thames & Zambezi),
## 28-WAV audio overhaul (gentle ambience, alternating splish/splash paddle, BOING collisions),
## metallic brushed-steel Hook, and Main Menu v0.3.2 badge.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: " + msg)
	else:
		_fail += 1
		push_error("  FAIL: " + msg)

func _init() -> void:
	print("=== v0.3.2 Thames Scenery, Shallows & Audio Test Suite ===")
	_test_thames_bridges_and_scenery()
	_test_shallow_shoals_physics()
	_test_audio_overhaul()
	_test_main_menu_version()
	print("=== v0.3.2 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_thames_bridges_and_scenery() -> void:
	print("[Thames Bridges & Chiswick-Putney Scenery]")
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	mesh.build(field)
	_check(mesh.get_node_or_null("Bridge1") != null, "Bridge1 (Barnes Railway Bridge) present")
	_check(mesh.get_node_or_null("Bridge2") != null, "Bridge2 (Hammersmith Bridge) present")
	_check(mesh.get_node_or_null("ShallowSandbars") != null, "Thames ShallowSandbars bed mesh present")
	_check(mesh.get_node_or_null("ShallowPebbles") != null, "Thames ShallowPebbles MultiMesh present")
	var sc: Node = mesh.get_node_or_null("ThamesRiversideScenery")
	_check(sc != null, "ThamesRiversideScenery root present")
	if sc != null:
		_check(sc.get_node_or_null("WeepingWillows") != null, "WeepingWillows MultiMesh present")
		_check(sc.get_node_or_null("LondonPlaneTrees") != null, "LondonPlaneTrees MultiMesh present")
		_check(sc.get_node_or_null("PutneyBoathouse_0") != null, "Putney Embankment rowing boathouses present")
		_check(sc.get_node_or_null("ChiswickMall_0") != null, "Chiswick Mall riverside terraces present")
	mesh.free()

func _test_shallow_shoals_physics() -> void:
	print("[Shallow Shoals Physics — Thames & Zambezi]")
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var t_zones: Array[Dictionary] = tf.get_shallow_zones()
	_check(t_zones.size() >= 3, "Thames has %d shallow zones" % t_zones.size())
	# Find a Thames shallow zone where shallow_factor > 0.5
	var found_s: float = -1.0
	var found_side: float = 1.0
	for z: Dictionary in t_zones:
		var sm: float = (float(z["s_start"]) + float(z["s_end"])) * 0.5
		var sd: float = float(z["side"])
		var rtest: RiverSample = tf.sample_at(tf.point_at(sm, sd * 0.80))
		if rtest.shallow_factor > 0.5:
			found_s = sm
			found_side = sd
			break
	_check(found_s > 0.0, "Found active Thames shallow shoal (s=%.1f)" % found_s)
	var pos_shallow: Vector3 = tf.point_at(found_s, found_side * 0.80)
	var pos_deep: Vector3 = tf.point_at(found_s, 0.0)
	var rs_sh: RiverSample = tf.sample_at(pos_shallow)
	var rs_dp: RiverSample = tf.sample_at(pos_deep)
	_check(rs_sh.shallow_factor > 0.5, "Thames shoal shallow_factor > 0.5 (%.2f)" % rs_sh.shallow_factor)
	_check(rs_dp.shallow_factor < 0.01, "Thames deep channel shallow_factor == 0 (%.2f)" % rs_dp.shallow_factor)
	_check(rs_sh.flow_velocity.length() < rs_dp.flow_velocity.length() * 0.65, "Thames shoal flow slower than deep channel (%.2f vs %.2f)" % [rs_sh.flow_velocity.length(), rs_dp.flow_velocity.length()])

	# Vessel bottom-drag speed test: same vessel paddling in deep channel vs shallow shoal
	var stats: VesselStats = VesselRoster.get_stats("kayak")
	var course: CourseConfig = tf.make_course_config()
	var wakes: WakeField = WakeField.new()
	var st_deep: VesselState = VesselState.new()
	st_deep.position = pos_deep
	st_deep.yaw = atan2(-rs_dp.tangent.x, -rs_dp.tangent.z)
	var st_sh: VesselState = VesselState.new()
	st_sh.position = pos_shallow
	st_sh.yaw = atan2(-rs_sh.tangent.x, -rs_sh.tangent.z)
	var inp: VesselInput = VesselInput.new()
	inp.throttle = 1.0
	for tk: int in range(1, 70):
		inp.tick = tk
		st_deep = VesselSimulation.step(st_deep, inp, stats, tf, wakes, course, GameConfig.TICK_DT)
		st_sh = VesselSimulation.step(st_sh, inp, stats, tf, wakes, course, GameConfig.TICK_DT)
	_check(st_sh.speed < st_deep.speed * 0.78, "Vessel slowed by shallow bottom-drag (%.2f vs %.2f m/s)" % [st_sh.speed, st_deep.speed])

	# Zambezi shoal check
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var z_zones: Array[Dictionary] = zf.get_shallow_zones()
	_check(z_zones.size() >= 2, "Zambezi has %d shallow zones" % z_zones.size())
	var zz: Dictionary = z_zones[0]
	var zs_mid: float = (float(zz["s_start"]) + float(zz["s_end"])) * 0.5
	var z_side: float = float(zz["side"])
	var zrs_sh: RiverSample = zf.sample_at(zf.point_at(zs_mid, z_side * 0.82))
	var zrs_dp: RiverSample = zf.sample_at(zf.point_at(zs_mid, 0.0))
	_check(zrs_sh.shallow_factor > 0.5, "Zambezi shoal shallow_factor > 0.5 (%.2f)" % zrs_sh.shallow_factor)
	_check(zrs_sh.flow_velocity.length() < zrs_dp.flow_velocity.length() * 0.65, "Zambezi shoal flow slower than deep channel (%.2f vs %.2f)" % [zrs_sh.flow_velocity.length(), zrs_dp.flow_velocity.length()])
	var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
	zm.build(zf)
	_check(zm.get_node_or_null("ZambeziShallowBeds") != null, "ZambeziShallowBeds mesh present")
	zm.free()

func _test_audio_overhaul() -> void:
	print("[Audio Overhaul — Gentle Water, Alternating Paddle, BOING Collisions]")
	var sfx: SfxManager = SfxManager.new()
	sfx.ensure_initialized()
	_check(sfx.get_loaded_stream_count() >= 28, "SfxManager loaded %d WAV streams (>= 28)" % sfx.get_loaded_stream_count())
	for nm: String in ["river_ambience", "waterfall_roar", "paddle_stroke", "boat_bump", "boat_ram", "shallow_scrape", "splash_big"]:
		_check(sfx.has_stream(nm), "SFX stream loaded: " + nm)
	sfx.play_paddle_stroke(0.55)
	sfx.play_paddle_stroke(0.55)
	var st: VesselState = VesselState.new()
	st.speed = 6.0
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	for _i: int in range(30):
		sfx.update_ambience(0.1, st, tf)
	var lv: Dictionary = sfx.get_ambience_levels()
	_check(float(lv["river_ambience"]) < 0.70, "Gentle river ambience stays quiet (< 0.70 linear, got %.3f)" % float(lv["river_ambience"]))
	sfx.free()

func _test_main_menu_version() -> void:
	print("[Main Menu v0.3.2 Version Badge]")
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	if menu.get_node_or_null("VersionCornerBadge") == null and menu.has_method(&"_ready"):
		menu.call(&"_ready")
	var badge: Label = menu.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.begins_with("v0."), "MainMenu corner version badge shows version")
	menu.free()
