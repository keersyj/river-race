## Keersy River Race v0.5.5 Test Suite: Mountain Torrent Course
##   1. Course selection, MainMenu v0.5.5 badge, 3rd course card (desktop & mobile), minimap
##   2. Geometry: narrower & steeper than Thames/Zambezi, dark-blue strong currents, sample_at_near_s
##   3. Solid mid-stream boulders & fallen pine trees (deterministic deflection, no wedging, clean gaps)
##   4. Trapping eddies: passive boat stays trapped orbiting in a circle; active paddling escapes
##   5. Standing waves: slow entry is held & capsizes with recovery penalty; fast burst punches through
##   6. AI rivals navigate Mountain Torrent cleanly, escape eddies, and finish the course
##   7. Simulation determinism & CPU performance budget
extends SceneTree

const DT: float = 1.0 / 60.0

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: " + msg)
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _initialize() -> void:
	await process_frame
	print("=== v0.5.5 Mountain Torrent Course Suite ===")
	await _test_course_selection_and_menu()
	_test_geometry_gradient_and_currents()
	_test_boulder_and_fallen_tree_collisions()
	_test_eddy_trapping_and_escape()
	_test_standing_wave_capsize_and_punch_through()
	await _test_ai_navigation_and_completion()
	_test_determinism_and_cpu_budget()
	print("=== v0.5.5 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_course_selection_and_menu() -> void:
	print("[1] Course selection, MainMenu v0.5.5 & minimap")
	_check(RaceLaunchConfig.COURSE_MOUNTAIN == "mountain", "COURSE_MOUNTAIN id == mountain")
	_check(RaceLaunchConfig.course_display_name(RaceLaunchConfig.COURSE_MOUNTAIN) == "Mountain Torrent", "Display name is Mountain Torrent")

	var MenuScript: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	_check(str(MenuScript.get_script_constant_map().get("GAME_VERSION", "")) == "v0.5.5", "MainMenu.GAME_VERSION == v0.5.5")

	# Desktop menu has Mountain Torrent button and selects it
	MenuScript.call("set_compact_mobile_override", 0)
	var menu_d: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu_d)
	await process_frame
	var c_btns: Dictionary = menu_d.get("_course_buttons")
	_check(c_btns.has(RaceLaunchConfig.COURSE_MOUNTAIN), "Desktop MainMenu has Mountain Torrent course button")
	if c_btns.has(RaceLaunchConfig.COURSE_MOUNTAIN):
		(c_btns[RaceLaunchConfig.COURSE_MOUNTAIN] as Button).pressed.emit()
		await process_frame
		_check(RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_MOUNTAIN, "Clicking desktop Mountain Torrent selects COURSE_MOUNTAIN")
	menu_d.queue_free()
	await process_frame

	# Mobile menu has Mountain Torrent card with >= 20 px title
	MenuScript.call("set_compact_mobile_override", 1)
	var menu_m: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu_m)
	await process_frame
	var mob_btn: Button = menu_m.find_child("MobileCourse_" + RaceLaunchConfig.COURSE_MOUNTAIN, true, false) as Button
	_check(mob_btn != null, "Mobile MainMenu has MobileCourse_mountain card")
	if mob_btn != null:
		mob_btn.pressed.emit()
		await process_frame
		_check(RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_MOUNTAIN, "Tapping mobile Mountain Torrent selects COURSE_MOUNTAIN")
	menu_m.queue_free()
	MenuScript.call("set_compact_mobile_override", -1)
	await process_frame

	# Race scene instantiates MountainRiverFlowField, MountainRiverMesh, and CourseMinimap
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_MOUNTAIN
	var race: ThamesRace = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	await process_frame
	_check(race.river is MountainRiverFlowField, "Race builds MountainRiverFlowField for COURSE_MOUNTAIN")
	_check(race.river_mesh is MountainRiverMesh, "Race builds MountainRiverMesh for COURSE_MOUNTAIN")
	_check(race.course != null and race.course.display_name == "Mountain Torrent", "CourseConfig display_name is Mountain Torrent")
	_check(race.minimap != null and race.minimap.course.display_name == "Mountain Torrent", "CourseMinimap configured for Mountain Torrent")
	race.queue_free()
	await process_frame
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES

func _test_geometry_gradient_and_currents() -> void:
	print("[2] Geometry (narrower & steeper), fast currents & sample_at_near_s")
	var mf: MountainRiverFlowField = MountainRiverFlowField.new()
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()

	_check(mf.get_length() >= 1500.0 and mf.get_length() <= 2100.0, "Mountain Torrent length in ~1.5-2.1 km range (%.1f m)" % mf.get_length())
	_check(mf.half_width_at_s(300.0) < zf.half_width_at_s(300.0) and mf.half_width_at_s(300.0) < tf.half_width_at_s(300.0),
		"Mountain Torrent narrower than Zambezi & Thames (half_w %.1f vs %.1f / %.1f)" % [mf.half_width_at_s(300.0), zf.half_width_at_s(300.0), tf.half_width_at_s(300.0)])

	var drop_m: float = mf.water_elevation_at_s(0.0) - mf.water_elevation_at_s(mf.get_length())
	var z_drop: float = zf.water_elevation_at_s(0.0) - zf.water_elevation_at_s(zf.get_length())
	_check(drop_m > 65.0 and drop_m > z_drop * 2.5, "Mountain Torrent significantly steeper downhill drop (%.1f m vs Zambezi %.1f m)" % [drop_m, z_drop])
	_check(mf.water_elevation_at_s(400.0) > mf.water_elevation_at_s(900.0) and mf.water_elevation_at_s(900.0) > mf.water_elevation_at_s(1400.0),
		"Continuous downhill descent along the whole course")

	# Strong dark-blue current tongue vs calmer recovery stretch
	var fast_pos: Vector3 = mf.point_at(255.0, 0.12)
	var calm_pos: Vector3 = mf.point_at(340.0, 0.0)
	var fast_spd: float = mf.sample_at(fast_pos).flow_velocity.dot(mf.tangent_at_s(255.0))
	var calm_spd: float = mf.sample_at(calm_pos).flow_velocity.dot(mf.tangent_at_s(340.0))
	_check(fast_spd > calm_spd * 1.45, "Intermittent strong current tongues noticeably faster than calmer stretches (%.2f vs %.2f m/s)" % [fast_spd, calm_spd])

	# sample_at_near_s matches sample_at_tick exactly
	var near_ok: bool = true
	for s_val: float in [60.0, 275.0, 305.0, 665.0, 1175.0, 1560.0]:
		var p: Vector3 = mf.point_at(s_val, 0.2)
		var a: RiverSample = mf.sample_at_tick(p, 42)
		var b: RiverSample = mf.sample_at_near_s(p, s_val - 4.0, 42)
		if a.position if false else (a.flow_velocity.distance_to(b.flow_velocity) > 0.001 or absf(a.water_height - b.water_height) > 0.001):
			near_ok = false
	_check(near_ok, "sample_at_near_s matches sample_at_tick across hazards")

func _test_boulder_and_fallen_tree_collisions() -> void:
	print("[3] Mid-stream boulders & fallen pine trees")
	var mf: MountainRiverFlowField = MountainRiverFlowField.new()
	var course: CourseConfig = mf.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)

	var boulders: Array[Dictionary] = mf.get_river_boulders()
	var trees: Array[Dictionary] = mf.get_fallen_trees()
	_check(boulders.size() >= 10, "At least 10 mid-stream boulders (%d)" % boulders.size())
	_check(trees.size() >= 1, "At least 1 signature fallen tree (%d)" % trees.size())

	# Drive straight into Boulder 0 and verify solid deflection (never penetrates boulder center)
	var b0: Dictionary = boulders[0]
	var bs: float = float(b0["s"])
	var blat: float = float(b0["lat"])
	var bpos: Vector3 = b0["pos"]
	var brad: float = float(b0["radius"])
	var tan_b: Vector3 = mf.tangent_at_s(bs - 14.0)
	var sb: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(bs - 14.0, blat + 0.12), atan2(-tan_b.x, -tan_b.z), mf)
	var min_clearance: float = 999.0
	var deflected: bool = false
	for t: int in range(180):
		var prev_v: Vector3 = sb.velocity
		sb = VesselSimulation.step(sb, VesselInput.create(t, 0.85, 0.0, 0.0, false), stats, mf, null, course, DT)
		var d_xz: float = Vector2(sb.position.x - bpos.x, sb.position.z - bpos.z).length()
		min_clearance = minf(min_clearance, d_xz)
		if d_xz < brad + stats.collision_radius + 0.35 and (sb.velocity - prev_v).length() > 1.5:
			deflected = true
	_check(min_clearance >= brad + stats.collision_radius - 0.15, "Boat never penetrates boulder (min dist %.2f >= %.2f)" % [min_clearance, brad + stats.collision_radius])
	_check(deflected, "Boat collides and deflects cleanly off boulder")
	_check(sb.progress_s > bs + 4.0, "Boat does not get permanently wedged on boulder (passed to s=%.1f)" % sb.progress_s)

	# Drive straight into Fallen Tree 0 trunk -> blocked/deflected; drive through gap_lat -> passes cleanly
	var ft0: Dictionary = trees[0]
	var ts: float = float(ft0["s"])
	var gap_lat: float = float(ft0["gap_lat"])
	var block_lat: float = -gap_lat * 0.5
	var tan_t: Vector3 = mf.tangent_at_s(ts - 16.0)
	var st_hit: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(ts - 16.0, block_lat), atan2(-tan_t.x, -tan_t.z), mf)
	var tree_hit: bool = false
	for t: int in range(140):
		var pv: Vector3 = st_hit.velocity
		st_hit = VesselSimulation.step(st_hit, VesselInput.create(t, 0.85, 0.0, 0.0, false), stats, mf, null, course, DT)
		if absf(st_hit.progress_s - ts) < 4.5 and (st_hit.velocity - pv).length() > 2.0:
			tree_hit = true
	_check(tree_hit, "Fallen tree trunk has solid collision when hit directly")

	# Clean pass through the open gap beside the fallen tree
	var st_gap: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(ts - 18.0, gap_lat), atan2(-tan_t.x, -tan_t.z), mf)
	for t: int in range(240):
		var tgt: Vector3 = mf.point_at(minf(st_gap.progress_s + 16.0, mf.get_length()), gap_lat)
		var d_v: Vector3 = tgt - st_gap.position
		var dyaw: float = wrapf(atan2(-d_v.x, -d_v.z) - st_gap.yaw, -PI, PI)
		var str_cmd: float = clampf(-dyaw * 1.6, -1.0, 1.0)
		st_gap = VesselSimulation.step(st_gap, VesselInput.create(t, 0.67, str_cmd, 0.0, false), stats, mf, null, course, DT)
	_check(st_gap.progress_s > ts + 8.0 and not st_gap.capsized, "Boat steers cleanly through fallen tree open gap (s=%.1f > %.1f)" % [st_gap.progress_s, ts + 8.0])

func _test_eddy_trapping_and_escape() -> void:
	print("[4] Trapping eddies (circular loop passively, escape when paddling out)")
	var mf: MountainRiverFlowField = MountainRiverFlowField.new()
	var course: CourseConfig = mf.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var ed0: Dictionary = mf.get_eddies()[0]
	var ep: Vector3 = ed0["pos"]
	var erad: float = float(ed0["radius"])
	var esc_dir: Vector3 = ed0["escape_dir"]

	# Passive drift inside eddy: stays trapped inside radius and orbits around the center
	var start_p: Vector3 = ep + Vector3(erad * 0.52, 0.0, 0.0)
	start_p.y = mf.sample_at(start_p).water_height
	var s_trap: VesselState = VesselSimulation.make_initial_state(1, start_p, 0.0, mf)
	var prev_ang: float = atan2(s_trap.position.z - ep.z, s_trap.position.x - ep.x)
	var total_orbit_rad: float = 0.0
	var stayed_inside: bool = true
	for t: int in range(360): # 6.0 s passive drift
		s_trap = VesselSimulation.step(s_trap, VesselInput.create(t, 0.0, 0.0, 0.0, false), stats, mf, null, course, DT)
		var d_xz: float = Vector2(s_trap.position.x - ep.x, s_trap.position.z - ep.z).length()
		if d_xz > erad * 1.25:
			stayed_inside = false
		var cur_ang: float = atan2(s_trap.position.z - ep.z, s_trap.position.x - ep.x)
		total_orbit_rad += absf(wrapf(cur_ang - prev_ang, -PI, PI))
		prev_ang = cur_ang
	_check(stayed_inside, "Drifting boat stays trapped inside eddy for 6 s")
	_check(total_orbit_rad > PI * 1.2, "Trapped boat orbits in a circular path (%.2f rad accumulated)" % total_orbit_rad)

	# Active paddling out: steer toward escape_dir at full throttle -> breaks free cleanly!
	var s_esc: VesselState = s_trap.duplicate_state()
	var escaped_tick: int = -1
	for t: int in range(240):
		var esc_yaw: float = atan2(-esc_dir.x, -esc_dir.z)
		var yerr: float = wrapf(esc_yaw - s_esc.yaw, -PI, PI)
		var steer_cmd: float = clampf(-yerr * 2.0, -1.0, 1.0)
		s_esc = VesselSimulation.step(s_esc, VesselInput.create(360 + t, 1.0, steer_cmd, 0.0, false), stats, mf, null, course, DT)
		var ed_chk: Dictionary = mf.sample_eddy_zone(s_esc.position)
		if not bool(ed_chk.get("in_eddy", false)):
			escaped_tick = t + 1
			break
	_check(escaped_tick > 0 and escaped_tick <= 210, "Active paddling breaks free of eddy cleanly (escaped in %.2f s)" % (float(escaped_tick) * DT))

func _test_standing_wave_capsize_and_punch_through() -> void:
	print("[5] Standing waves (slow entry held & capsized; fast burst punches through)")
	var mf: MountainRiverFlowField = MountainRiverFlowField.new()
	var course: CourseConfig = mf.make_course_config()
	var sw0: Dictionary = mf.get_standing_waves()[0]
	var ws: float = float(sw0["s"])
	var tan_w: Vector3 = sw0["tangent"]
	var yaw_w: float = atan2(-tan_w.x, -tan_w.z)

	for vid: String in [VesselRoster.KAYAK, VesselRoster.LOG_FLUME]:
		var stats: VesselStats = VesselRoster.get_stats(vid)
		# Slow entry (throttle = 0.0 / drifting into the wave) -> held & capsizes!
		var s_slow: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(ws - 8.0, 0.0), yaw_w, mf)
		s_slow.velocity = tan_w * 5.0
		var capsized_in_wave: bool = false
		var min_down_spd: float = 999.0
		var max_cap_timer: float = 0.0
		for t: int in range(360): # 6.0 s
			s_slow = VesselSimulation.step(s_slow, VesselInput.create(t, 0.0, 0.0, 0.0, false), stats, mf, null, course, DT)
			var in_w: bool = bool(mf.sample_standing_wave(s_slow.position).get("in_wave", false))
			if in_w:
				min_down_spd = minf(min_down_spd, s_slow.velocity.dot(tan_w))
			if s_slow.capsized:
				capsized_in_wave = true
				max_cap_timer = maxf(max_cap_timer, s_slow.capsize_timer)
		_check(capsized_in_wave and max_cap_timer >= 1.8, "%s slow entry into standing wave capsizes with recovery penalty (timer %.2f s, min_spd %.2f)" % [vid, max_cap_timer, min_down_spd])
		_check(not s_slow.capsized and s_slow.progress_s > ws + 2.0, "%s recovers after capsize and washes clear of wave (s=%.1f)" % [vid, s_slow.progress_s])

		# Fast burst entry (full throttle from 30 m upstream) -> punches cleanly through without capsizing!
		var s_fast: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(ws - 30.0, 0.0), yaw_w, mf)
		var ever_capsized: bool = false
		for t: int in range(270): # 4.5 s burst
			var tgt: Vector3 = mf.point_at(minf(s_fast.progress_s + 18.0, mf.get_length()), 0.0)
			var dv: Vector3 = tgt - s_fast.position
			var ye: float = wrapf(atan2(-dv.x, -dv.z) - s_fast.yaw, -PI, PI)
			s_fast = VesselSimulation.step(s_fast, VesselInput.create(t, 1.0, clampf(-ye * 1.5, -1.0, 1.0), 0.0, false), stats, mf, null, course, DT)
			if s_fast.capsized:
				ever_capsized = true
			if s_fast.progress_s > ws + 12.0:
				break
		_check(not ever_capsized and s_fast.progress_s > ws + 12.0, "%s fast full-throttle burst punches cleanly through standing wave (s=%.1f)" % [vid, s_fast.progress_s])

func _test_ai_navigation_and_completion() -> void:
	print("[6] AI rivals navigate Mountain Torrent & finish cleanly")
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_MOUNTAIN
	RaceLaunchConfig.p1_vessel_id = VesselRoster.KAYAK
	var race: ThamesRace = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
	race.autopilot_p1 = true
	race.set_physics_process(false)
	root.add_child(race)
	await process_frame

	# Step full race (up to 160 s of simulated 60 Hz ticks = 9600 ticks)
	var all_finished: bool = false
	var ticks_run: int = 0
	for _t: int in range(9600):
		race.step_simulation_tick()
		ticks_run += 1
		var done_cnt: int = 0
		for pid: int in race.states.keys():
			if (race.states[pid] as VesselState).finished:
				done_cnt += 1
		if done_cnt == race.states.size():
			all_finished = true
			break

	for pid: int in race.states.keys():
		var st: VesselState = race.states[pid]
		_check(st.finished, "AI/autopilot racer %d finishes Mountain Torrent (s=%.1f / %.1f in %.1f s)" % [pid, st.progress_s, race.river.get_length(), float(ticks_run) * DT])
	_check(all_finished, "All 3 racers complete Mountain Torrent without getting trapped")

	race.queue_free()
	await process_frame
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES

func _test_determinism_and_cpu_budget() -> void:
	print("[7] Simulation determinism & CPU performance budget")
	var mf: MountainRiverFlowField = MountainRiverFlowField.new()
	var course: CourseConfig = mf.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var t0_v: Vector3 = mf.tangent_at_s(20.0)
	var a: VesselState = VesselSimulation.make_initial_state(1, mf.point_at(20.0, 0.0), atan2(-t0_v.x, -t0_v.z), mf)
	var b: VesselState = a.duplicate_state()

	var t_start: int = Time.get_ticks_usec()
	for tick: int in range(900):
		var thr: float = 1.0 if (tick % 300) < 120 else (1.0 / 3.0)
		var str_v: float = sin(float(tick) * 0.04) * 0.5
		var inp: VesselInput = VesselInput.create(tick, thr, str_v, 0.0, false)
		a = VesselSimulation.step(a, inp, stats, mf, null, course, DT)
		b = VesselSimulation.step(b, inp, stats, mf, null, course, DT)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t_start) / 1000.0
	var per_vessel_tick_ms: float = elapsed_ms / 1800.0
	_check(a.position == b.position and a.velocity == b.velocity and a.yaw == b.yaw and a.roll == b.roll and a.stamina == b.stamina and a.capsized == b.capsized,
		"900 ticks on Mountain Torrent are bit-identical across two runs")
	_check(per_vessel_tick_ms < 0.35, "Mountain Torrent per-vessel step CPU fast (%.4f ms/vessel-tick < 0.35 ms)" % per_vessel_tick_ms)
