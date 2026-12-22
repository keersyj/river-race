extends SceneTree

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

func _init() -> void:
	_test_all_wav_assets()
	_test_sfx_manager_dynamic_ambience_and_oneshots()
	_test_zambezi_waterfalls_and_whirlpools()
	_test_vessel_visual_multilayer_splash()
	_test_jasper_v031_upgrades()

	print("v031_graphics_sfx_test: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_all_wav_assets() -> void:
	var all_names: Array[String] = []
	all_names.append_array(SfxManager.LOOP_NAMES)
	all_names.append_array(SfxManager.RETIRED_LOOP_NAMES)
	all_names.append_array(SfxManager.GENTLE_LAP_NAMES)
	all_names.append_array(SfxManager.ONE_SHOT_NAMES)
	_check(all_names.size() >= 27, "Expected >= 27 SFX names, got %d" % all_names.size())

	for nm: String in all_names:
		var path: String = SfxManager.SFX_DIR + nm + ".wav"
		_check(FileAccess.file_exists(path), "Missing WAV file: " + path)
		var wav: AudioStreamWAV = load(path) as AudioStreamWAV
		if wav == null:
			wav = AudioStreamWAV.load_from_file(path)
		_check(wav != null, "Failed to load AudioStreamWAV: " + path)
		if wav != null:
			_check(wav.data.size() > 1000, "WAV has unexpectedly small data (%d bytes): %s" % [wav.data.size(), path])

func _test_sfx_manager_dynamic_ambience_and_oneshots() -> void:
	var sfx: SfxManager = SfxManager.new()
	root.add_child(sfx)
	_check(sfx.get_loaded_stream_count() >= 27, "SfxManager should load >= 27 streams, got %d" % sfx.get_loaded_stream_count())

	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var st: VesselState = VesselState.new()
	st.speed = 14.0

	# 1. Far from hazards (s = 30m)
	st.progress_s = 30.0
	st.position = zf.point_at(30.0, 0.0)
	st.submerged = false
	for _i in range(25):
		sfx.update_ambience(0.1, st, zf)
	var lv_calm: Dictionary = sfx.get_ambience_levels()
	# v0.3.5: continuous river_ambience noise loop retired -> gentle discrete splish-splash laps
	_check(float(lv_calm["river_ambience"]) == 0.0, "v0.3.5: continuous river_ambience loop level is 0 (retired)")
	_check(sfx.is_gentle_lap_scheduler_active(), "v0.3.5: gentle splish-splash scheduler active while racing")
	_check(not sfx.is_river_ambience_loop_playing(), "v0.3.5: river_ambience loop player is not playing")
	_check(float(lv_calm["waterfall_roar"]) < 0.02, "Waterfall roar should be quiet far from falls")
	_check(float(lv_calm["underwater_loop"]) < 0.02, "Underwater loop should be silent on surface")

	# 2. Approaching Devil's Chute waterfall (s = 520m)
	st.progress_s = 515.0
	st.position = zf.point_at(515.0, 0.0)
	for _i in range(25):
		sfx.update_ambience(0.1, st, zf)
	var lv_wf: Dictionary = sfx.get_ambience_levels()
	_check(float(lv_wf["waterfall_roar"]) > 0.55, "Waterfall roar should swell loudly near Devil's Chute (got %.2f)" % float(lv_wf["waterfall_roar"]))

	# 3. Near Whirlpool 0 (s = 290m) inside Batoka Rapid (140..360m)
	var wp0: Dictionary = zf.get_whirlpools()[0]
	st.progress_s = float(wp0["s"])
	st.position = wp0["pos"]
	for _i in range(25):
		sfx.update_ambience(0.1, st, zf)
	var lv_wp: Dictionary = sfx.get_ambience_levels()
	_check(float(lv_wp["whirlpool_swirl"]) >= 0.14, "Whirlpool swirl should swell clearly at whirlpool rim (got %.2f)" % float(lv_wp["whirlpool_swirl"]))
	_check(float(lv_wp["rapids_roar"]) >= 0.12, "Rapids roar should be loud inside Batoka Rapid (got %.2f)" % float(lv_wp["rapids_roar"]))

	# 4. Underwater dive crossfade + surface ducking
	st.submerged = true
	for _i in range(30):
		sfx.update_ambience(0.1, st, zf)
	var lv_sub: Dictionary = sfx.get_ambience_levels()
	_check(float(lv_sub["underwater_loop"]) > 0.50, "Underwater loop should fade in when submerged (got %.2f)" % float(lv_sub["underwater_loop"]))
	_check(float(lv_sub["river_ambience"]) == 0.0, "v0.3.5: river_ambience stays silent (0) when submerged")

	# 5. All one-shot SFX trigger cleanly & splash selector picks right size
	_check(sfx.play_splash_for_landing(0.6, 2.0) == "splash_small", "Small hop should select splash_small")
	_check(sfx.play_splash_for_landing(2.2, 6.0) == "splash_medium", "Ramp jump should select splash_medium")
	_check(sfx.play_splash_for_landing(9.5, 13.0) == "splash_big", "Waterfall drop should select splash_big")
	for nm: String in SfxManager.ONE_SHOT_NAMES:
		sfx.play(nm, 0.7, true)

	# 6. Mute toggle
	_check(not sfx.is_muted(), "SfxManager should start unmuted")
	_check(sfx.toggle_mute() == true, "toggle_mute should mute")
	_check(sfx.is_muted(), "is_muted should be true after toggle")
	_check(sfx.toggle_mute() == false, "Second toggle_mute should unmute")

	sfx.queue_free()

func _test_zambezi_waterfalls_and_whirlpools() -> void:
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
	root.add_child(zm)
	zm.build(zf)

	var wf_root: Node = zm.get_node_or_null("Waterfalls")
	_check(wf_root != null, "ZambeziRiverMesh should have Waterfalls node")
	if wf_root != null:
		_check(wf_root.get_child_count() == 2, "Expected 2 waterfalls, got %d" % wf_root.get_child_count())
		for i: int in range(2):
			var wf: Node = wf_root.get_node_or_null("Waterfall_%d" % i)
			_check(wf != null, "Missing Waterfall_%d" % i)
			if wf != null:
				var sheet: MeshInstance3D = wf.get_node_or_null("CascadeSheet") as MeshInstance3D
				_check(sheet != null and sheet.material_override is ShaderMaterial, "Waterfall_%d CascadeSheet should use ShaderMaterial" % i)
				_check(wf.get_node_or_null("ChuteRocks") != null, "Waterfall_%d should have ChuteRocks" % i)
				var plunge: MeshInstance3D = wf.get_node_or_null("PlungePoolBoil") as MeshInstance3D
				_check(plunge != null and plunge.material_override is ShaderMaterial, "Waterfall_%d PlungePoolBoil should use ShaderMaterial" % i)
				_check(wf.get_node_or_null("MistPlumes") != null, "Waterfall_%d should have MistPlumes" % i)
				_check(wf.get_node_or_null("MistPlumes/PlungeSpray") != null, "Waterfall_%d should have PlungeSpray" % i)

	var wp_root: Node = zm.get_node_or_null("Whirlpools")
	_check(wp_root != null, "ZambeziRiverMesh should have Whirlpools node")
	if wp_root != null:
		_check(wp_root.get_child_count() == 4, "Expected 4 whirlpools, got %d" % wp_root.get_child_count())
		for i: int in range(4):
			var wp: Node = wp_root.get_node_or_null("Whirlpool_%d" % i)
			_check(wp != null, "Missing Whirlpool_%d" % i)
			if wp != null:
				var funnel: MeshInstance3D = wp.get_node_or_null("VortexFunnel") as MeshInstance3D
				_check(funnel != null and funnel.material_override is ShaderMaterial, "Whirlpool_%d VortexFunnel should use ShaderMaterial" % i)
				if funnel != null and funnel.mesh != null:
					var aabb: AABB = funnel.mesh.get_aabb()
					_check(aabb.size.y > 1.8, "Whirlpool_%d funnel should have true 3D concave depth (height=%.2f)" % [i, aabb.size.y])

	zm.update_props(1.25, {}, {})
	zm.queue_free()

func _test_vessel_visual_multilayer_splash() -> void:
	var vis: VesselVisual = VesselVisual.new()
	root.add_child(vis)
	vis.setup(VesselRoster.LOG_FLUME)
	_check(vis.get_node_or_null("GeyserSplash") != null, "VesselVisual should have GeyserSplash")
	_check(vis.get_node_or_null("SplashFoamRing") != null, "VesselVisual should have SplashFoamRing")
	vis.trigger_splash(1.8)
	vis.queue_free()

func _test_jasper_v031_upgrades() -> void:
	# 1. Log Flume slightly slower on straights than Rubber Duck & Kayak
	var lf_s: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var rd_s: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var ky_s: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	_check(ky_s.top_speed > rd_s.top_speed and rd_s.top_speed > lf_s.top_speed,
		"Top speed order should be Kayak (%.1f) > Rubber Duck (%.1f) > Log Flume (%.1f)" % [ky_s.top_speed, rd_s.top_speed, lf_s.top_speed])

	# 2. Zambezi Gorge canyon walls non-empty & CULL_DISABLED
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
	root.add_child(zm)
	zm.build(zf)
	for wall_name: String in ["BasaltWalls", "CanyonCliffs"]:
		var wmi: MeshInstance3D = zm.get_node_or_null(wall_name) as MeshInstance3D
		_check(wmi != null and wmi.mesh != null, "%s mesh should exist" % wall_name)
		if wmi != null and wmi.mesh != null:
			_check(wmi.mesh.get_surface_count() > 0, "%s should have geometry surfaces" % wall_name)
			var mat: StandardMaterial3D = wmi.material_override as StandardMaterial3D
			_check(mat != null and mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "%s should use CULL_DISABLED" % wall_name)
	zm.queue_free()

	# 3. Whirlpool outer rim slingshot boost + inner core reliable capsize
	var wp0: Dictionary = zf.get_whirlpools()[0]
	var wpos: Vector3 = wp0["pos"]
	var wrad: float = float(wp0["radius"])
	var rim_pos: Vector3 = wpos + Vector3(wrad * 0.88, 0.0, 0.0)
	var core_pos: Vector3 = wpos + Vector3(wrad * 0.15, 0.0, 0.0)
	var rim_z: Dictionary = zf.sample_whirlpool_zone(rim_pos)
	var core_z: Dictionary = zf.sample_whirlpool_zone(core_pos)
	_check(str(rim_z["zone"]) == "rim" and float(rim_z["intensity"]) > 0.5, "Whirlpool outer band should detect rim slingshot zone")
	_check(str(core_z["zone"]) == "core" and float(core_z["intensity"]) > 0.5, "Whirlpool centre should detect core suction zone")

	var rim_flow: RiverSample = zf.sample_at(rim_pos)
	_check(rim_flow.flow_velocity.length() > ZambeziRiverFlowField.BASE_FLOW * 2.0,
		"Whirlpool outer rim should impart strong slingshot flow (got %.2f m/s)" % rim_flow.flow_velocity.length())

	# Simulate boat trapped in whirlpool inner core without boosting -> reliably capsizes!
	var course: CourseConfig = zf.make_course_config()
	var st_core: VesselState = VesselSimulation.make_initial_state(1, core_pos, 0.0, zf)
	var capsized_in_core: bool = false
	for tk: int in range(180):
		var inp: VesselInput = VesselInput.create(tk, 0.4, 0.0, 0.0, false, false, false, false, false)
		st_core = VesselSimulation.step(st_core, inp, ky_s, zf, null, course, GameConfig.TICK_DT)
		if st_core.capsized:
			capsized_in_core = true
			break
	_check(capsized_in_core, "Boat caught in whirlpool inner core should reliably capsize")

	# 4. Bumping: Heavy->Light launches airborne/sideways, NO frame-1 capsize, post-bump deceleration capsizes!
	var a: VesselState = VesselSimulation.make_initial_state(1, Vector3(0.0, 0.0, 0.0), -PI * 0.5, null)
	var b: VesselState = VesselSimulation.make_initial_state(2, Vector3(2.2, 0.0, 0.0), 0.0, null)
	a.velocity = Vector3(11.0, 0.0, 0.0)
	b.velocity = Vector3(0.0, 0.0, -4.0)
	var evs: Array[BumpEvent] = BumpResolver.resolve(a, lf_s, b, ky_s, 42)
	_check(evs.size() == 2, "BumpResolver should return 2 events")
	if evs.size() == 2:
		var ev_ky: BumpEvent = evs[1]
		_check(ev_ky.launch_vy > 2.0, "Heavy Log Flume hitting light Kayak should launch Kayak airborne (vy=%.2f)" % ev_ky.launch_vy)
		_check(ev_ky.impulse.length() > evs[0].impulse.length() * 2.5, "Light Kayak should receive strong mass-scaled launch impulse")
		BumpResolver.apply(b, ev_ky)
		_check(not b.capsized, "Bump contact must NOT instantaneously capsize on frame 1")
		_check(b.bump_skid_timer > 0.5, "Struck boat should enter post-bump deceleration skid window")
		# Step forward through airborne launch + violent water splashdown/deceleration
		var flat_course: CourseConfig = zf.make_course_config()
		var decel_capsized: bool = false
		for tk: int in range(1, 90):
			var inp_b: VesselInput = VesselInput.create(tk, 0.5, 0.0, 0.0, false, false, false, false, false)
			b = VesselSimulation.step(b, inp_b, ky_s, null, null, flat_course, GameConfig.TICK_DT)
			if b.capsized:
				decel_capsized = true
				break
		_check(decel_capsized, "Post-bump splashdown / violent water deceleration should capsize the launched Kayak")

	# 5. Pilot POV screen rotates during Barrel Roll (Greg)
	var st_br: VesselState = VesselState.new()
	st_br.air_height = 2.5
	st_br.trick_type = VesselState.TRICK_BARREL_ROLL
	st_br.trick_progress = 0.5
	var pose_inv: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.PILOT_POV, st_br, 1.0, 0.0)
	var up_inv: Vector3 = pose_inv[2]
	_check(up_inv.y < -0.95, "Pilot POV camera up vector should invert at mid-barrel-roll (up.y=%.2f)" % up_inv.y)
	st_br.trick_progress = 0.25
	var pose_side: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.PILOT_POV, st_br, 1.0, 0.0)
	_check(absf((pose_side[2] as Vector3).y) < 0.05, "Pilot POV camera should be 90 deg sideways at 25%% barrel roll")
	st_br.trick_type = VesselState.TRICK_NONE
	var pose_lvl: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.PILOT_POV, st_br, 1.0, 0.0)
	_check((pose_lvl[2] as Vector3).y > 0.99, "Pilot POV camera returns level after barrel roll")
