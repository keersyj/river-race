## Headless automated test suite for Keersy River Race v0.3.0:
##   1. Zambezi Gorge spline, 2 dramatic Waterfalls (real elevation drop + launch airtime),
##      4 spinning Whirlpools (outer-rim slingshot boost + centre vortex turbulence/pull),
##      3 Whitewater Rapids zones (+45% surging flow + high turbulence), buoys/mines/ramps.
##   2. 5th Vessel Attribute: Jump Height (Kayak > Rubber Duck > Log Flume) & stamina-cost jumping.
##   3. Hold-Jump Underwater Dive: submerge_timer strictly correlated to peak air/waterfall height
##      (waterfall dive > ramp dive > normal hop dive), clean resurface, binary serialization.
##   4. Timed Hook & Anchor Dive Dodge: underwater target dodges incoming Hook and Anchor cleanly
##      and triggers dodge_popup_item / dodge_popup_timer.
##   5. Both courses ("thames" and "zambezi") load and step cleanly in thames_race.tscn with CourseMinimap.
extends SceneTree

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: %s" % label)
		print("  [FAIL] %s" % label)

func _initialize() -> void:
	print("=== Keersy River Race v0.3.0 Zambezi Gorge & Underwater Dive Tests ===")
	_test_zambezi_course_and_hazards()
	_test_jump_height_and_stamina_cost()
	_test_underwater_dive_and_serialization()
	_test_waterfall_launch_and_deep_dive()
	_test_timed_hook_and_anchor_dive_dodge()
	await _test_both_courses_in_race_scene()
	await _test_touch_controls_overlay()

	print("=== v0.3.0 Test Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_zambezi_course_and_hazards() -> void:
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var cfg: CourseConfig = zf.make_course_config()
	_check(cfg.course_id == "zambezi", "Zambezi course_id is 'zambezi'")
	_check(cfg.display_name == "Zambezi Gorge", "Zambezi display_name is 'Zambezi Gorge'")
	_check(zf.get_length() >= 1650.0 and zf.get_length() <= 2100.0, "Zambezi length ~1.8km (got %.1f)" % zf.get_length())
	_check(not zf.is_loop(), "Zambezi is point-to-point")
	_check(zf.course_hash() != ThamesRiverFlowField.new().course_hash(), "Zambezi course hash differs from Thames")

	# 2 Waterfalls with real elevation drops
	var wfs: Array[Dictionary] = zf.get_waterfalls()
	_check(wfs.size() == 2, "Zambezi has 2 waterfalls")
	var wf0_s: float = float(wfs[0]["s"])
	var wf0_drop: float = float(wfs[0]["drop_m"])
	var wf0_len: float = float(wfs[0]["drop_len"])
	var h_above: float = zf.water_elevation_at_s(wf0_s - 2.0)
	var h_below: float = zf.water_elevation_at_s(wf0_s + wf0_len + 2.0)
	_check((h_above - h_below) >= wf0_drop - 0.3, "Waterfall 1 drops >= %.1fm vertically (got %.2fm)" % [wf0_drop, h_above - h_below])

	var wf1_s: float = float(wfs[1]["s"])
	var wf1_drop: float = float(wfs[1]["drop_m"])
	var wf1_len: float = float(wfs[1]["drop_len"])
	var h_above2: float = zf.water_elevation_at_s(wf1_s - 2.0)
	var h_below2: float = zf.water_elevation_at_s(wf1_s + wf1_len + 2.0)
	_check((h_above2 - h_below2) >= wf1_drop - 0.3, "Waterfall 2 drops >= %.1fm vertically (got %.2fm)" % [wf1_drop, h_above2 - h_below2])

	# Whirlpools: outer rim speed boost & centre high turbulence
	var wps: Array[Dictionary] = zf.get_whirlpools()
	_check(wps.size() >= 3, "Zambezi has >= 3 whirlpools (got %d)" % wps.size())
	var wp0: Dictionary = wps[0]
	var wp_pos: Vector3 = wp0["pos"]
	var wp_r: float = float(wp0["radius"])
	var s_center: RiverSample = zf.sample_at_tick(wp_pos + Vector3(0.5, 0.0, 0.0), 10)
	var s_rim: RiverSample = zf.sample_at_tick(wp_pos + Vector3(wp_r * 0.92, 0.0, 0.0), 10)
	var s_calm: RiverSample = zf.sample_at_tick(zf.point_at(60.0, 0.0), 10)
	_check(s_center.turbulence > 0.65, "Whirlpool centre has heavy turbulence (got %.2f)" % s_center.turbulence)
	_check(s_rim.flow_velocity.length() > s_calm.flow_velocity.length() + 1.5, "Whirlpool outer rim gives slingshot speed boost (rim %.2f vs calm %.2f)" % [s_rim.flow_velocity.length(), s_calm.flow_velocity.length()])

	# Whitewater rapids zones: faster flow & higher turbulence than calm water
	var raps: Array[Dictionary] = zf.get_rapids_zones()
	_check(raps.size() >= 3, "Zambezi has >= 3 whitewater rapids zones")
	var mid_rap_s: float = (float(raps[0]["s_start"]) + float(raps[0]["s_end"])) * 0.5
	var s_rap: RiverSample = zf.sample_at_tick(zf.point_at(mid_rap_s, 0.0), 20)
	_check(s_rap.flow_velocity.length() > s_calm.flow_velocity.length() * 1.25, "Rapids flow surges faster than calm section")
	_check(s_rap.turbulence > s_calm.turbulence + 0.35, "Rapids have significantly higher turbulence")

	# Props present
	_check(zf.get_powerup_buoys().size() >= 10, "Zambezi has power-up buoys")
	_check(zf.get_river_mines().size() >= 8, "Zambezi has river mines")
	_check(zf.get_jump_ramps().size() >= 5, "Zambezi has jump ramps")

	# Determinism
	var s_det1: RiverSample = zf.sample_at_tick(wp_pos + Vector3(3.0, 0.0, -2.0), 42)
	var s_det2: RiverSample = zf.sample_at_tick(wp_pos + Vector3(3.0, 0.0, -2.0), 42)
	_check(s_det1.water_height == s_det2.water_height and s_det1.flow_velocity == s_det2.flow_velocity, "Zambezi flow sampling is bit-for-bit deterministic")

func _test_jump_height_and_stamina_cost() -> void:
	var kayak_r: Dictionary = VesselRoster.get_ratings(VesselRoster.KAYAK)
	var duck_r: Dictionary = VesselRoster.get_ratings(VesselRoster.RUBBER_DUCK)
	var log_r: Dictionary = VesselRoster.get_ratings(VesselRoster.LOG_FLUME)
	_check(float(kayak_r["jump_height"]) == 4.5, "Kayak Jump Height rating is 4.5")
	_check(float(duck_r["jump_height"]) == 4.0, "Rubber Duck Jump Height rating is 4.0")
	_check(float(log_r["jump_height"]) == 2.5, "Log Flume Jump Height rating is 2.5")

	var k_stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var l_stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	_check(k_stats.jump_impulse > l_stats.jump_impulse, "Kayak jump_impulse > Log Flume jump_impulse")

	var dt: float = 1.0 / 60.0
	var k_st: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, null)
	var l_st: VesselState = VesselSimulation.make_initial_state(2, Vector3.ZERO, 0.0, null)
	var init_stam: float = k_st.stamina

	var hop_inp: VesselInput = VesselInput.create(1, 0.5, 0.0, 0.0, false, false, true, false, false, false)
	k_st = VesselSimulation.step(k_st, hop_inp, k_stats, null, null, null, dt)
	l_st = VesselSimulation.step(l_st, hop_inp, l_stats, null, null, null, dt)
	_check(k_st.stamina < init_stam - 8.0, "Jumping consumes stamina (was %.1f, now %.1f)" % [init_stam, k_st.stamina])

	var k_peak: float = k_st.air_height
	var l_peak: float = l_st.air_height
	for t: int in range(2, 60):
		var neutral: VesselInput = VesselInput.create(t, 0.5, 0.0, 0.0, false)
		k_st = VesselSimulation.step(k_st, neutral, k_stats, null, null, null, dt)
		l_st = VesselSimulation.step(l_st, neutral, l_stats, null, null, null, dt)
		k_peak = maxf(k_peak, k_st.air_height)
		l_peak = maxf(l_peak, l_st.air_height)
	_check(k_peak > l_peak + 0.25, "Kayak jumps higher than Log Flume (%.2fm vs %.2fm)" % [k_peak, l_peak])

func _test_underwater_dive_and_serialization() -> void:
	var dt: float = 1.0 / 60.0
	var k_stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var st: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, null)

	# Hop and HOLD jump until landing -> should plunge underwater!
	var hop_hold: VesselInput = VesselInput.create(1, 1.0, 0.0, 0.0, false, false, true, false, false, true)
	st = VesselSimulation.step(st, hop_hold, k_stats, null, null, null, dt)
	var submerged_seen: bool = false
	var hop_dive_dur: float = 0.0
	for t: int in range(2, 90):
		var hold: VesselInput = VesselInput.create(t, 1.0, 0.0, 0.0, false, false, false, false, false, true)
		st = VesselSimulation.step(st, hold, k_stats, null, null, null, dt)
		if st.submerged and not submerged_seen:
			submerged_seen = true
			hop_dive_dur = st.submerge_timer
			break
	_check(submerged_seen, "Holding Jump on landing triggers submerged = true")
	_check(hop_dive_dur >= 0.65 and hop_dive_dur <= 1.2, "Normal hop dive duration ~0.7-1.0s (got %.2fs)" % hop_dive_dur)

	# Round-trip VesselInput (8 bytes) & VesselState (89 bytes) serialization
	var inp_ser: PackedByteArray = hop_hold.serialize()
	_check(inp_ser.size() == 8, "VesselInput stays 8 bytes with hop_held")
	var inp_back: VesselInput = VesselInput.deserialize(inp_ser)
	_check(inp_back.hop_held == true, "VesselInput.hop_held round-trips cleanly")

	st.dodge_popup_item = VesselState.ITEM_HOOK
	st.dodge_popup_timer = 1.8
	var st_ser: PackedByteArray = st.serialize()
	_check(st_ser.size() == VesselState.SERIALIZED_SIZE, "VesselState serializes to SERIALIZED_SIZE (%d B)" % st_ser.size())
	var st_back: VesselState = VesselState.deserialize(st_ser)
	_check(st_back.submerged == true, "VesselState.submerged round-trips cleanly")
	_check(absf(st_back.submerge_timer - st.submerge_timer) < 0.05, "VesselState.submerge_timer round-trips cleanly")
	_check(absf(st_back.peak_air_height - st.peak_air_height) < 0.15, "VesselState.peak_air_height round-trips cleanly")
	_check(st_back.dodge_popup_item == VesselState.ITEM_HOOK, "VesselState.dodge_popup_item round-trips cleanly")

	# Step until resurfacing
	for t2: int in range(90, 220):
		var neutral: VesselInput = VesselInput.create(t2, 1.0, 0.0, 0.0, false)
		st = VesselSimulation.step(st, neutral, k_stats, null, null, null, dt)
	_check(not st.submerged and st.submerge_timer == 0.0, "Boat resurfaces cleanly when submerge_timer expires")

func _test_waterfall_launch_and_deep_dive() -> void:
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var cfg: CourseConfig = zf.make_course_config()
	var k_stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var dt: float = 1.0 / 60.0

	# Place boat 25 m upstream of Waterfall 1 (s = 520) moving fast downstream and holding Jump
	var start_s: float = 495.0
	var start_pos: Vector3 = zf.point_at(start_s, 0.0)
	var tan_v: Vector3 = zf.tangent_at_s(start_s)
	var yaw: float = atan2(-tan_v.x, -tan_v.z)
	var st: VesselState = VesselSimulation.make_initial_state(1, start_pos, yaw, zf)
	st.velocity = tan_v * 14.0

	var max_air: float = 0.0
	var wf_dive_dur: float = 0.0
	for t: int in range(1, 260):
		var inp: VesselInput = VesselInput.create(t, 1.0, 0.0, 0.0, false, false, false, false, false, true)
		st = VesselSimulation.step(st, inp, k_stats, zf, null, cfg, dt)
		max_air = maxf(max_air, st.air_height)
		if st.submerged and wf_dive_dur == 0.0:
			wf_dive_dur = st.submerge_timer
			break
	_check(max_air >= 4.0, "Waterfall launch produces huge airtime height (got %.2fm)" % max_air)
	_check(wf_dive_dur >= 1.5, "Waterfall plunge dive lasts much longer than a normal hop (got %.2fs)" % wf_dive_dur)

func _test_timed_hook_and_anchor_dive_dodge() -> void:
	var attacker: VesselState = VesselSimulation.make_initial_state(1, Vector3(0.0, 0.0, 0.0), 0.0, null)
	var target: VesselState = VesselSimulation.make_initial_state(2, Vector3(0.0, 0.0, -15.0), 0.0, null)
	target.progress_s = 15.0
	target.submerged = true
	target.submerge_timer = 2.1
	target.peak_air_height = 7.5
	var states: Dictionary = {1: attacker, 2: target}

	# Hook fired at submerged target -> 100% dodged on deep waterfall dive!
	attacker.held_item = VesselState.ITEM_HOOK
	var used_h: bool = PowerUpResolver.activate_item(attacker, states)
	_check(used_h, "Hook was fired and consumed")
	_check(target.hooked_by_peer == 0 and attacker.hook_target_peer == 0, "Submerged target dodged incoming Hook cleanly")
	_check(target.dodge_popup_item == VesselState.ITEM_HOOK and target.dodge_popup_timer > 1.0, "Hook Dive Dodge popup triggered")

	# Anchor fired at submerged target -> 100% dodged on deep waterfall dive!
	target.dodge_popup_item = VesselState.ITEM_NONE
	target.dodge_popup_timer = 0.0
	attacker.held_item = VesselState.ITEM_ANCHOR
	var used_a: bool = PowerUpResolver.activate_item(attacker, states)
	_check(used_a, "Anchor was fired and consumed")
	_check(not target.anchored, "Submerged target dodged incoming Anchor cleanly")
	_check(target.dodge_popup_item == VesselState.ITEM_ANCHOR and target.dodge_popup_timer > 1.0, "Anchor Dive Dodge popup triggered")

	# Verify non-submerged target STILL gets hit normally
	target.submerged = false
	target.submerge_timer = 0.0
	target.peak_air_height = 0.0
	attacker.held_item = VesselState.ITEM_ANCHOR
	PowerUpResolver.activate_item(attacker, states)
	_check(target.anchored, "Surface target is still anchored normally")

func _test_both_courses_in_race_scene() -> void:
	for cid: String in [RaceLaunchConfig.COURSE_THAMES, RaceLaunchConfig.COURSE_ZAMBEZI]:
		RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
		RaceLaunchConfig.course_id = cid
		RaceLaunchConfig.p1_vessel_id = VesselRoster.KAYAK
		var scene: PackedScene = load("res://scenes/thames_race.tscn")
		var race: ThamesRace = scene.instantiate()
		race.autopilot_p1 = true
		root.add_child(race)
		await process_frame
		_check(race.course != null and race.course.course_id == cid, "Race scene loaded course '%s'" % cid)
		_check(race.minimap != null and race.minimap.get_sample_count() > 100, "CourseMinimap sampled course '%s'" % cid)
		for _i: int in range(30):
			race.step_simulation_tick()
		var st1: VesselState = race.states[1]
		_check(st1.progress_s > 10.0 and not is_nan(st1.position.x), "Course '%s' stepped 30 ticks cleanly (s=%.1f)" % [cid, st1.progress_s])
		race.queue_free()
		await process_frame
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES

# ------------------------------------------------------------------------------
# v0.3.0 Android / Web: on-screen multi-touch controls
# ------------------------------------------------------------------------------
func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = idx
	# parse_input_event takes window coordinates; convert from viewport/canvas space.
	ev.position = root.get_screen_transform() * pos
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _test_touch_controls_overlay() -> void:
	print("[Touch Controls Overlay — Android / Web]")
	TouchControlsOverlay.user_override = -1
	_check(not TouchControlsOverlay.should_show_by_default(), "Desktop (no touchscreen, not web): touch controls hidden by default")
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: ThamesRace = scene.instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	await process_frame
	var tc: TouchControlsOverlay = race.touch_controls
	_check(tc != null, "Race scene creates the TouchControlsOverlay")
	if tc == null:
		return
	_check(not tc.is_active(), "Overlay starts OFF on desktop")
	var kb0: VesselInput = race._sample_p1_input(0)
	_check(absf(kb0.throttle) < 0.01, "Keyboard idle throttle stays 0 while touch controls are OFF")

	# Desktop toggle ON
	tc.simulate_press(TouchControlsOverlay.Btn.TOGGLE, 9)
	tc.simulate_release(9)
	_check(tc.is_active() and TouchControlsOverlay.user_override == 1, "Touch: ON/OFF toggle switches the overlay on")
	_check(tc.auto_paddle, "Auto-paddle is ON when touch controls are enabled")
	var i1: VesselInput = race._sample_p1_input(1)
	_check(i1.throttle > 0.95, "Auto-paddle drives full throttle with no key held (thr=%.2f)" % i1.throttle)

	# Multi-touch: finger 0 = LEFT, finger 1 = BOOST, finger 2 = JUMP simultaneously
	var c_left: Vector2 = tc.button_rect(TouchControlsOverlay.Btn.LEFT).get_center()
	var c_boost: Vector2 = tc.button_rect(TouchControlsOverlay.Btn.BOOST).get_center()
	var c_jump: Vector2 = tc.button_rect(TouchControlsOverlay.Btn.JUMP).get_center()
	_touch(0, c_left, true)
	_touch(1, c_boost, true)
	_touch(2, c_jump, true)
	_check(tc.left_held and tc.boost_held and tc.jump_held, "Three simultaneous touches tracked by index (Left + Boost + Jump)")
	var i2: VesselInput = race._sample_p1_input(2)
	_check(i2.steer < -0.95, "Touch LEFT steers left (steer=%.2f)" % i2.steer)
	_check(i2.boost_pressed, "Touch BOOST holds boost")
	_check(i2.hop_pressed and i2.hop_held, "Touch JUMP tap gives hop edge and hop held (hold on landing = dive)")
	var i3: VesselInput = race._sample_p1_input(3)
	_check(not i3.hop_pressed and i3.hop_held, "Hop edge fires once; JUMP stays held for the underwater dive")
	_touch(2, c_jump, false)
	_touch(0, c_left, false)
	var i4: VesselInput = race._sample_p1_input(4)
	_check(not i4.hop_held and absf(i4.steer) < 0.01 and i4.boost_pressed, "Releasing fingers 0 and 2 frees steer/jump while finger 1 keeps BOOST")
	_touch(1, c_boost, false)

	# RIGHT via programmatic press + slide from LEFT to RIGHT
	tc.simulate_press(TouchControlsOverlay.Btn.RIGHT, 3)
	var i5: VesselInput = race._sample_p1_input(5)
	_check(i5.steer > 0.95, "Touch RIGHT steers right (steer=%.2f)" % i5.steer)
	tc.simulate_release(3)

	# TRICK = drift / spin, ITEM edge
	tc.simulate_press(TouchControlsOverlay.Btn.TRICK, 4)
	tc.simulate_press(TouchControlsOverlay.Btn.ITEM, 5)
	var i6: VesselInput = race._sample_p1_input(6)
	_check(i6.drift_held and i6.use_item_pressed, "TRICK holds drift/spin and ITEM fires use-item")
	var i7: VesselInput = race._sample_p1_input(7)
	_check(not i7.use_item_pressed, "ITEM edge fires only once per tap")
	tc.simulate_release(4)
	tc.simulate_release(5)

	# STOP / BRAKE
	tc.simulate_press(TouchControlsOverlay.Btn.STOP, 6)
	var i8: VesselInput = race._sample_p1_input(8)
	_check(i8.throttle < -0.95, "STOP / BRAKE overrides auto-paddle with full brake (thr=%.2f)" % i8.throttle)
	tc.simulate_release(6)

	# AUTO toggle off -> no auto throttle; toggle back on
	tc.simulate_press(TouchControlsOverlay.Btn.AUTO, 7)
	tc.simulate_release(7)
	var i9: VesselInput = race._sample_p1_input(9)
	_check(not tc.auto_paddle and absf(i9.throttle) < 0.01, "AUTO toggle OFF stops auto-paddle")
	tc.simulate_press(TouchControlsOverlay.Btn.AUTO, 7)
	tc.simulate_release(7)
	_check(tc.auto_paddle, "AUTO toggle ON restores auto-paddle")

	# UNHOOK: hold -> clear_held + paddling stopped
	tc.attachment_active = true
	tc.simulate_press(TouchControlsOverlay.Btn.UNHOOK, 8)
	var i10: VesselInput = race._sample_p1_input(10)
	_check(i10.clear_held and i10.throttle <= 0.05, "Holding UNHOOK sets clear_held and stops paddling (thr=%.2f)" % i10.throttle)
	tc.simulate_release(8)
	tc.attachment_active = false

	# CAM cycles the camera view
	var cam_before: int = race.cam_mode_p1
	tc.simulate_press(TouchControlsOverlay.Btn.CAM, 2)
	tc.simulate_release(2)
	race._poll_camera_toggles(1.0)
	_check(race.cam_mode_p1 == (cam_before + 1) % 3, "CAM button cycles Chase / Pilot POV / Wide")

	# Toggle OFF: keyboard unaffected again
	tc.simulate_press(TouchControlsOverlay.Btn.TOGGLE, 9)
	tc.simulate_release(9)
	var i11: VesselInput = race._sample_p1_input(11)
	_check(not tc.is_active() and absf(i11.throttle) < 0.01, "Touch: OFF returns to pure keyboard / gamepad input")
	TouchControlsOverlay.user_override = -1
	race.queue_free()
	await process_frame
