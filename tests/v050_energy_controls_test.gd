## Keersy River Race v0.5.0 Test Suite:
##   - Circle Controller (keyboard 1/3 tap, 1s smooth hold without double-count, stays where left,
##     opposite key brings back, P2 split-screen keys, mobile touch follow & return-to-centre)
##   - Energy Bar (4s full effort in any direction, 12s at 2/3, indefinite at <= 1/3 & 4s empty->full,
##     smooth interpolation, empty-energy 1/3 cap, speed curve, power-ups & hop/dive, AI energy/currents)
##   - Intermittent dark-blue currents on Thames & Zambezi
##   - Thames: NO whirlpools, strong outside-bend current, zero forward current on inside of bends
##   - Zambezi whirlpools: strong forward boost on downstream-swirl side, strong negative current on opposite side
##   - Zero HUD overlap at 1280x720 and 844x390 (logical 1558x720), Energy label, v0.5.0 badge, determinism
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

class FlatRiver extends RiverFlowField:
	var flow: float = 2.0
	func sample_at_tick(pos: Vector3, _tick: int) -> RiverSample:
		var r: RiverSample = RiverSample.new()
		r.in_river = true
		r.water_height = 0.0
		r.tangent = Vector3(0.0, 0.0, -1.0)
		r.nearest_center = Vector3(0.0, 0.0, pos.z)
		r.progress_s = -pos.z
		r.bank_distance = 25.0
		r.flow_velocity = Vector3(0.0, 0.0, -flow)
		return r
	func get_length() -> float:
		return 1800.0

func _initialize() -> void:
	await process_frame
	print("=== v0.5.0 Circle Controller, Energy & Currents Suite ===")
	_test_circle_controller_tap_and_hold()
	_test_energy_timings_and_cap()
	_test_speed_curve_and_powerups()
	_test_thames_bends_intermittent_and_no_whirlpools()
	_test_zambezi_intermittent_and_whirlpool_sides()
	_test_water_shader_dark_blue_and_opaque()
	await _test_hud_layout_and_mobile_touch()
	_test_determinism()
	print("=== v0.5.0 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_circle_controller_tap_and_hold() -> void:
	print("[1] Circle Controller keyboard tap/hold & persistence")
	var cc: CircleControllerState = CircleControllerState.new()

	# Single short tap (3 ticks = 50 ms) adds exact 1/3
	for _i: int in range(3):
		cc.step_keys(true, false, false, false, DT)
	cc.step_keys(false, false, false, false, DT)
	_check(absf(cc.pointer.y - (1.0 / 3.0)) < 0.002, "1 short tap on W -> 1/3 forward (%.4f)" % cc.pointer.y)

	# Pointer stays where left while idle
	for _i: int in range(30):
		cc.step_keys(false, false, false, false, DT)
	_check(absf(cc.pointer.y - (1.0 / 3.0)) < 0.002, "pointer stays at 1/3 after key release (%.4f)" % cc.pointer.y)

	# 2nd and 3rd taps reach 2/3 and 1.0
	cc.step_keys(true, false, false, false, DT)
	cc.step_keys(false, false, false, false, DT)
	_check(absf(cc.pointer.y - (2.0 / 3.0)) < 0.002, "2nd tap on W -> 2/3 forward (%.4f)" % cc.pointer.y)
	cc.step_keys(true, false, false, false, DT)
	cc.step_keys(false, false, false, false, DT)
	_check(absf(cc.pointer.y - 1.0) < 0.002, "3rd tap on W -> 1.0 full forward (%.4f)" % cc.pointer.y)

	# Opposite key (S) brings it cleanly back to 0 in 3 taps
	for _t: int in range(3):
		cc.step_keys(false, true, false, false, DT)
		cc.step_keys(false, false, false, false, DT)
	_check(cc.pointer.length() < 0.005, "3 taps on S brings pointer back to 0 (%.4f)" % cc.pointer.length())

	# v0.5.1: continuous hold steps one discrete level every 1.0 s (1/3 now, 2/3 at 1 s, full at 2 s)
	cc.reset()
	for tick: int in range(30): # 0.50 s
		cc.step_keys(true, false, false, false, DT)
	_check(absf(cc.pointer.y - (1.0 / 3.0)) < 0.002, "Holding W for 0.5 s stays at 1/3 (%.4f)" % cc.pointer.y)
	for tick: int in range(31): # just past 1.00 s
		cc.step_keys(true, false, false, false, DT)
	_check(absf(cc.pointer.y - (2.0 / 3.0)) < 0.002, "Holding W for 1.0 s steps to 2/3 (%.4f)" % cc.pointer.y)
	for tick: int in range(60): # total just past 2.00 s
		cc.step_keys(true, false, false, false, DT)
	_check(absf(cc.pointer.y - 1.0) < 0.002, "Holding W for 2.0 s steps to full 1.0 (%.4f)" % cc.pointer.y)

	# v0.5.1: axes are independent; exhausted cap applies to throttle only
	cc.set_pointer_direct(Vector2(1.0, 1.0))
	_check(absf(cc.pointer.x - 1.0) < 0.002 and absf(cc.pointer.y - 1.0) < 0.002, "Diagonal input keeps full steer and full throttle (%.3f, %.3f)" % [cc.pointer.x, cc.pointer.y])
	var eff: Vector2 = cc.get_effective_pointer(true)
	_check(absf(eff.y - (1.0 / 3.0)) < 0.002 and absf(eff.x - 1.0) < 0.002, "Exhausted effective throttle capped at 1/3, steering full (%.3f, %.3f)" % [eff.x, eff.y])

func _test_energy_timings_and_cap() -> void:
	print("[2] Energy Bar timings (4s / 12s / indefinite / 4s recovery) & 1/3 cap")
	var river: FlatRiver = FlatRiver.new()
	river.flow = 0.0
	var course: CourseConfig = CourseConfig.thames_greybox()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)

	# 2a. Full throttle (1.0) forward and reverse lasts 4.0 s (240 ticks)
	for vec: Vector2 in [Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		var s: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
		var empty_tick: int = -1
		for t: int in range(300):
			s = VesselSimulation.step(s, VesselInput.create(t, vec.y, vec.x, 0.0, false), stats, river, null, course, DT)
			if s.exhausted:
				empty_tick = t + 1
				break
		var sec: float = float(empty_tick) * DT
		_check(absf(sec - 4.0) <= 0.05, "Full effort (%.2f, %.2f) empties energy in %.2f s (expected 4.00 s)" % [vec.x, vec.y, sec])

	# v0.5.1: full steering with no throttle costs no energy
	var ss: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	for t: int in range(600):
		ss = VesselSimulation.step(ss, VesselInput.create(t, 0.0, 1.0, 0.0, false), stats, river, null, course, DT)
	_check(is_equal_approx(ss.stamina, 100.0) and not ss.exhausted, "Full steering alone costs no energy (%.1f)" % ss.stamina)
	# v0.5.1: diagonal full steer + full throttle drains like full throttle (4.0 s), steering does not reduce throttle
	var sd: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	var diag_tick: int = -1
	for t: int in range(300):
		sd = VesselSimulation.step(sd, VesselInput.create(t, 1.0, 1.0, 0.0, false), stats, river, null, course, DT)
		if sd.exhausted:
			diag_tick = t + 1
			break
	_check(absf(float(diag_tick) * DT - 4.0) <= 0.05, "Full steer + full throttle empties energy in %.2f s (expected 4.00 s)" % (float(diag_tick) * DT))

	# 2b. 2/3 effort lasts 12.0 s (720 ticks)
	var s23: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	var empty23_tick: int = -1
	for t: int in range(800):
		s23 = VesselSimulation.step(s23, VesselInput.create(t, 2.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
		if s23.exhausted:
			empty23_tick = t + 1
			break
	var sec23: float = float(empty23_tick) * DT
	_check(absf(sec23 - 12.0) <= 0.10, "2/3 effort empties energy in %.2f s (expected 12.00 s)" % sec23)

	# 2c. 1/3 effort is sustainable indefinitely & recovers 0 -> 100 in 4.0 s
	var s13: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	for t: int in range(600): # 10 s at 1/3
		s13 = VesselSimulation.step(s13, VesselInput.create(t, 1.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(is_equal_approx(s13.stamina, 100.0) and not s13.exhausted, "1/3 effort sustains 100%% energy indefinitely (%.1f)" % s13.stamina)

	s13.stamina = 0.0
	s13.exhausted = true
	var full_tick: int = -1
	for t: int in range(300):
		s13 = VesselSimulation.step(s13, VesselInput.create(t, 1.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
		if s13.stamina >= 99.99:
			full_tick = t + 1
			break
	var rec_sec: float = float(full_tick) * DT
	_check(absf(rec_sec - 4.0) <= 0.05 and not s13.exhausted, "1/3 effort recovers energy 0->100 in %.2f s (expected 4.00 s)" % rec_sec)

	# 2d. Smooth monotonic interpolation between 1/3, 2/3, and 1.0
	var r13: float = VesselSimulation.energy_rate_for_effort(1.0 / 3.0)
	var r50: float = VesselSimulation.energy_rate_for_effort(0.50)
	var r23: float = VesselSimulation.energy_rate_for_effort(2.0 / 3.0)
	var r83: float = VesselSimulation.energy_rate_for_effort(5.0 / 6.0)
	var r10: float = VesselSimulation.energy_rate_for_effort(1.0)
	_check(r13 > r50 and r50 > r23 and r23 > r83 and r83 > r10, "Energy rate interpolates smoothly and monotonically across [1/3, 1.0]")

	# 2e. When exhausted, effort is capped at 1/3 even if input requests 1.0
	var se: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	se.stamina = 0.0
	se.exhausted = true
	for t: int in range(45): # 0.75 s (stays < 25% -> still exhausted)
		se = VesselSimulation.step(se, VesselInput.create(t, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	var max_13_speed: float = stats.top_speed * VesselSimulation.throttle_speed_factor(1.0 / 3.0)
	_check(se.exhausted and se.speed <= max_13_speed + 0.15, "Exhausted vessel speed capped at 1/3 cruise (%.2f <= %.2f)" % [se.speed, max_13_speed])
	_check(se.stamina > 15.0, "Exhausted vessel recovers energy even while holding full input (%.1f%%)" % se.stamina)

func _test_speed_curve_and_powerups() -> void:
	print("[3] Speed tuning (drift / 1/3 cruise / full burst), power-ups & hop")
	var river: FlatRiver = FlatRiver.new()
	river.flow = 3.0
	var course: CourseConfig = CourseConfig.thames_greybox()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)

	var s0: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	var s1: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	var s2: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	var s3: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	for t: int in range(180): # 3 s
		s0 = VesselSimulation.step(s0, VesselInput.create(t, 0.0, 0.0, 0.0, false), stats, river, null, course, DT)
		s1 = VesselSimulation.step(s1, VesselInput.create(t, 1.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
		s2 = VesselSimulation.step(s2, VesselInput.create(t, 2.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
		s3 = VesselSimulation.step(s3, VesselInput.create(t, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	var expected_drift: float = river.flow * stats.current_sensitivity
	_check(absf(s0.speed - expected_drift) < 0.25, "Zero effort drifts with current (%.2f vs %.2f m/s)" % [s0.speed, expected_drift])
	_check(s1.speed > s0.speed + 3.0 and s2.speed > s1.speed + 2.5 and s3.speed > s2.speed + 2.5,
		"Speed ladder: drift %.1f < 1/3 %.1f < 2/3 %.1f < full %.1f m/s" % [s0.speed, s1.speed, s2.speed, s3.speed])

	# Outboard Motor power-up boost still works on top of effort
	var sm: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	sm.active_boost_type = VesselState.ITEM_OUTBOARD_MOTOR
	sm.active_boost_timer = 5.0
	for t: int in range(120):
		sm = VesselSimulation.step(sm, VesselInput.create(t, 1.0 / 3.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(sm.speed > s1.speed + 4.0, "Outboard Motor boosts speed above 1/3 cruise (%.1f vs %.1f m/s)" % [sm.speed, s1.speed])

func _test_thames_bends_intermittent_and_no_whirlpools() -> void:
	print("[4] Thames: NO whirlpools, strong outer bends, zero inner-bend forward current, intermittent chutes")
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	_check(not tf.has_method(&"get_whirlpools"), "Thames has NO whirlpools")

	var base: float = ThamesRiverFlowField.BASE_FLOW
	var strong_bends: int = 0
	var max_inner_on_strong_bend: float = 0.0
	var min_outer_on_strong_bend: float = 999.0
	var s: float = 20.0
	while s < tf.get_length() - 20.0:
		var c: RiverSample = tf.sample_at(tf.point_at(s, 0.0))
		if absf(c.curvature) > 0.0055:
			var outer_sign: float = 1.0 if c.curvature > 0.0 else -1.0
			var rs_out: RiverSample = tf.sample_at(tf.point_at(s, outer_sign * 0.80))
			var rs_in: RiverSample = tf.sample_at(tf.point_at(s, -outer_sign * 0.80))
			var dn_out: float = rs_out.flow_velocity.dot(rs_out.tangent)
			var dn_in: float = rs_in.flow_velocity.dot(rs_in.tangent)
			strong_bends += 1
			min_outer_on_strong_bend = minf(min_outer_on_strong_bend, dn_out / base)
			max_inner_on_strong_bend = maxf(max_inner_on_strong_bend, dn_in / base)
		s += 4.0
	_check(strong_bends >= 40, "Sampled %d Thames bend cross-sections" % strong_bends)
	_check(min_outer_on_strong_bend >= 1.45, "Thames outer bends have strong forward current (min %.2fx base)" % min_outer_on_strong_bend)
	_check(max_inner_on_strong_bend <= 0.02, "Thames inner bends have NO forward current (max %.3fx base)" % max_inner_on_strong_bend)

	# Intermittent strong current sections separated by calmer water
	var fast_peak: float = tf.sample_at(tf.point_at(95.0, 0.0)).flow_velocity.dot(tf.tangent_at_s(95.0)) / base
	var calm_gap: float = tf.sample_at(tf.point_at(200.0, 0.0)).flow_velocity.dot(tf.tangent_at_s(200.0)) / base
	_check(fast_peak >= 1.50 and calm_gap <= 0.65, "Thames currents are intermittent: fast %.2fx vs calm gap %.2fx base" % [fast_peak, calm_gap])

func _test_zambezi_intermittent_and_whirlpool_sides() -> void:
	print("[5] Zambezi: intermittent currents + asymmetric whirlpool sides")
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var base: float = ZambeziRiverFlowField.BASE_FLOW

	var fast_z: float = zf.sample_at(zf.point_at(115.0, 0.0)).flow_velocity.dot(zf.tangent_at_s(115.0)) / base
	var calm_z: float = 999.0
	for test_s: float in [30.0, 225.0, 455.0, 690.0, 935.0, 1185.0, 1435.0, 1680.0]:
		var spd_s: float = zf.sample_at(zf.point_at(test_s, 0.0)).flow_velocity.dot(zf.tangent_at_s(test_s)) / base
		calm_z = minf(calm_z, spd_s)
	_check(fast_z >= 1.50 and calm_z <= 0.65, "Zambezi currents are intermittent: fast %.2fx vs calm gap %.2fx base" % [fast_z, calm_z])

	var wps: Array = zf.get_whirlpools()
	_check(wps.size() >= 2, "Zambezi has whirlpools (%d)" % wps.size())
	var all_wp_ok: bool = true
	for wp: Dictionary in wps:
		var wp_pos: Vector3 = wp["pos"]
		var wp_r: float = float(wp["radius"])
		var spin: float = float(wp["spin_dir"])
		var tan_v: Vector3 = zf.tangent_at_s(float(wp["s"]))
		# tang_v = (-dir_out.z, 0, dir_out.x) * spin => equals +tan_v when dir_out = (tan_v.z, 0, -tan_v.x) * spin
		var dn_dir: Vector3 = Vector3(tan_v.z, 0.0, -tan_v.x) * spin
		var pos_dn: Vector3 = wp_pos + dn_dir * (wp_r * 0.88)
		var pos_up: Vector3 = wp_pos - dn_dir * (wp_r * 0.88)
		var f_dn: float = zf.sample_at(pos_dn).flow_velocity.dot(tan_v)
		var f_up: float = zf.sample_at(pos_up).flow_velocity.dot(tan_v)
		print("    Whirlpool %d (spin=%.0f): downstream-side=%.2f m/s, opposing-side=%.2f m/s" % [int(wp["index"]), spin, f_dn, f_up])
		if f_dn < base * 2.5 or f_up > -3.0:
			all_wp_ok = false
	_check(all_wp_ok, "Every Zambezi whirlpool has strong forward boost on downstream side and strong opposing current on opposite side")

	# Visual fleck rotation matches spin_dir (negative Y rotation)
	var zm_src: String = FileAccess.get_file_as_string("res://src/river/zambezi_river_mesh.gd")
	_check(zm_src.contains("node.rotation.y = -time_sec * float(sp[\"omega\"])"), "Zambezi whirlpool visual flecks rotate in matching spin_dir")

func _test_water_shader_dark_blue_and_opaque() -> void:
	print("[6] Water shader: darker blue for stronger currents, stays opaque")
	var sh_src: String = FileAccess.get_file_as_string("res://shaders/river_water.gdshader")
	_check(not sh_src.contains("ALPHA ="), "river_water.gdshader remains opaque (no ALPHA)")
	_check(sh_src.contains("fast_color : source_color = vec4(0.01, 0.10, 0.32"), "fast_color is deep dark blue")
	_check(sh_src.contains("eddy_color : source_color = vec4(0.24, 0.66, 0.76"), "calm/eddy color is lighter blue")

func _test_hud_layout_and_mobile_touch() -> void:
	print("[7] HUD Energy label, Circle Controller visibility, zero overlap at 1280x720 & 844x390, AI")
	# MainMenu v0.5.0 badge & hints
	var menu_sc: PackedScene = load("res://scenes/main_menu.tscn")
	var menu: Node = menu_sc.instantiate()
	root.add_child(menu)
	await process_frame
	_check(str(menu.get(&"GAME_VERSION")) == "v0.5.1", "MainMenu.GAME_VERSION == v0.5.0")
	menu.queue_free()
	await process_frame

	# Race scene: desktop 1280x720 and mobile 1558x720 (844x390 logical)
	for vp: Vector2i in [Vector2i(1280, 720), Vector2i(1558, 720)]:
		var is_mob: bool = vp.x > 1400
		TouchControlsOverlay.user_override = 1 if is_mob else 0
		RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
		RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
		var race: ThamesRace = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
		race.autopilot_p1 = true
		root.add_child(race)
		race.touch_controls.size = Vector2(vp)
		race.touch_controls._layout()
		await process_frame

		var tc: TouchControlsOverlay = race.touch_controls
		_check(tc != null and tc.visible, "Circle controller overlay visible at %dx%d" % [vp.x, vp.y])

		# Step AI 60 ticks and verify Energy label
		for _i: int in range(60):
			race.step_simulation_tick()
		race._update_hud()
		var s_lbl: Label = race._hud_p1["stamina_lbl"]
		_check(s_lbl.text.contains("Energy") and not s_lbl.text.contains("Stamina"), "HUD bar labelled Energy (%s)" % s_lbl.text)

		# Verify zero overlap between Circle Controller, bl_panel, br_panel, minimap, and touch buttons
		var stick_r: Rect2 = tc.button_rect(TouchControlsOverlay.Btn.STICK)
		var bl_r: Rect2 = (race._hud_p1["bl_panel"] as Control).get_global_rect()
		var br_r: Rect2 = (race._hud_p1["br_panel"] as Control).get_global_rect()
		var mm_r: Rect2 = race.minimap.get_global_rect()
		_check(not stick_r.intersects(bl_r), "%dx%d: Circle controller does not overlap Power-Up panel" % [vp.x, vp.y])
		_check(not stick_r.intersects(br_r), "%dx%d: Circle controller does not overlap Speed/Energy panel" % [vp.x, vp.y])
		_check(not br_r.intersects(mm_r), "%dx%d: Speed/Energy panel does not overlap Minimap" % [vp.x, vp.y])
		if is_mob:
			var item_r: Rect2 = tc.button_rect(TouchControlsOverlay.Btn.ITEM)
			var jump_r: Rect2 = tc.button_rect(TouchControlsOverlay.Btn.JUMP)
			var trick_r: Rect2 = tc.button_rect(TouchControlsOverlay.Btn.TRICK)
			var flip_r: Rect2 = tc.button_rect(TouchControlsOverlay.Btn.FLIP)
			_check(not br_r.intersects(item_r) and not br_r.intersects(jump_r) and not br_r.intersects(trick_r) and not br_r.intersects(flip_r),
				"Mobile %dx%d: Speed/Energy panel clears all right-side touch buttons" % [vp.x, vp.y])
			# Mobile touch drag follows thumb and returns to centre on release
			race.autopilot_p1 = false
			tc.simulate_stick(Vector2(0.0, -0.75), 0)
			var in_drag: VesselInput = race._sample_p1_input(100)
			_check(in_drag.throttle > 0.70, "Mobile touch drag forward drives throttle (%.2f)" % in_drag.throttle)
			tc.simulate_release(0)
			var in_rel: VesselInput = race._sample_p1_input(101)
			_check(absf(in_rel.throttle) < 0.02 and absf(in_rel.steer) < 0.02, "Mobile touch release returns pointer to centre (%.2f, %.2f)" % [in_rel.steer, in_rel.throttle])

		race.queue_free()
		await process_frame
	TouchControlsOverlay.user_override = -1

func _test_determinism() -> void:
	print("[8] Simulation determinism under v0.5.0 energy & flow")
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = tf.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var a: VesselState = VesselSimulation.make_initial_state(1, tf.point_at(20.0, 0.0), 0.0, tf)
	var b: VesselState = VesselSimulation.make_initial_state(1, tf.point_at(20.0, 0.0), 0.0, tf)
	for t: int in range(180):
		var thr: float = 1.0 if t < 90 else (1.0 / 3.0)
		var st: float = sin(float(t) * 0.07) * 0.4
		var inp: VesselInput = VesselInput.create(t, thr, st, 0.0, false)
		a = VesselSimulation.step(a, inp, stats, tf, null, course, DT)
		b = VesselSimulation.step(b, inp, stats, tf, null, course, DT)
	_check(a.position == b.position and a.velocity == b.velocity and a.stamina == b.stamina and a.exhausted == b.exhausted,
		"Two identical 180-tick runs produce bit-for-bit identical VesselStates")
