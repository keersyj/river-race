## Headless unit check for the shared Sprint 0 contracts in src/core/.
## Run: /workspace/godot-bin/godot --headless --path . --script res://tests/core_contracts_test.gd
## Exit code 0 = all checks passed, 1 = failure.
extends SceneTree

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  ", label)

func _initialize() -> void:
	print("== Keersy River Race: core contracts test ==")
	_test_config()
	_test_input_map()
	_test_vessel_input()
	_test_vessel_state()
	_test_vessel_stats()
	_test_course_config()
	_test_river_contracts()
	_test_bump()
	_test_wake()
	_test_quality()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_config() -> void:
	print("[GameConfig]")
	_check(GameConfig.TICK_RATE == 60 and is_equal_approx(GameConfig.TICK_DT, 1.0 / 60.0), "60 Hz tick")
	_check(Engine.physics_ticks_per_second == 60, "project physics tick = 60")
	_check(GameConfig.DEFAULT_PORT == 24567 and GameConfig.SNAPSHOT_RATE_HZ == 30, "port / snapshot rate")
	_check(GameConfig.MAX_LAG_COMP_MS == 200, "max lag compensation 200 ms")
	_check(GameConfig.PASS_MARK_RTT_MS == 150, "pass mark RTT 150 ms")
	_check(is_equal_approx(GameConfig.PASS_MARK_PACKET_LOSS, 0.02), "pass mark packet loss 2%")
	_check(GameConfig.DEFAULT_SECTION_COUNT == 3, "3 timed sections by default")
	_check(GameConfig.APP_VERSION == "v0.1.0-sprint0", "app version")
	_check(str(ProjectSettings.get_setting("application/config/name")) == "Keersy River Race", "project name")

func _test_input_map() -> void:
	print("[Input map]")
	for a: String in ["steer_left", "steer_right", "throttle", "brake", "lean_left", "lean_right", "drift", "hop", "boost", "pause"]:
		_check(InputMap.has_action(a), "action '%s' exists" % a)
	var drift_keys: Array = _keys_for("drift")
	var hop_keys: Array = _keys_for("hop")
	var boost_keys: Array = _keys_for("boost")
	_check(drift_keys.has(KEY_SHIFT), "drift bound to Shift")
	_check(hop_keys == [KEY_SPACE], "hop bound to Space")
	_check(not drift_keys.has(KEY_SPACE), "drift does not use Space")
	_check(boost_keys.has(KEY_F) and not boost_keys.has(KEY_SPACE), "boost bound to F, not Space")
	_check(_mouse_for("boost").has(MOUSE_BUTTON_RIGHT), "boost bound to Right-Click")

func _keys_for(action: String) -> Array:
	var out: Array = []
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append((e as InputEventKey).physical_keycode)
	return out

func _mouse_for(action: String) -> Array:
	var out: Array = []
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventMouseButton:
			out.append((e as InputEventMouseButton).button_index)
	return out

func _test_vessel_input() -> void:
	print("[VesselInput]")
	var i: VesselInput = VesselInput.create(123456, 0.75, -0.5, 1.0, true, true, false)
	var bytes: PackedByteArray = i.serialize()
	_check(bytes.size() == VesselInput.SERIALIZED_SIZE and bytes.size() == 8, "input packet is 8 bytes")
	var j: VesselInput = VesselInput.deserialize(bytes)
	_check(j.tick == 123456, "input tick round-trip")
	_check(j.equals_approx(i), "input axes/flags round-trip within quantisation")
	_check(j.boost_pressed and j.drift_held and not j.hop_pressed, "boost/drift/hop flags round-trip")
	var k: VesselInput = VesselInput.create(7, -1.0, 1.0, -1.0, false, false, true)
	var l: VesselInput = VesselInput.deserialize(k.serialize())
	_check(is_equal_approx(l.throttle, -1.0) and is_equal_approx(l.steer, 1.0) and is_equal_approx(l.lean, -1.0), "full-scale negative/positive axes exact")
	_check(l.hop_pressed and not l.drift_held, "hop flag round-trip")
	var m: VesselInput = VesselInput.create(1, 3.0, -4.0, 0.0, false)
	_check(m.throttle == 1.0 and m.steer == -1.0, "create clamps axes to -1..1")

func _make_state() -> VesselState:
	var s: VesselState = VesselState.new()
	s.tick = 98765
	s.peer_id = 42
	s.position = Vector3(12.5, -0.3, -88.25)
	s.velocity = Vector3(1.5, 0.0, -9.75)
	s.yaw = 2.9
	s.yaw_rate = -0.4
	s.roll = -0.25
	s.roll_rate = 0.6
	s.capsized = true
	s.capsize_timer = 1.75
	s.invuln_timer = 0.5
	s.progress_s = 432.125
	s.section = 2
	s.finished = true
	s.finish_time = 181.333
	s.speed = 9.86
	return s

func _test_vessel_state() -> void:
	print("[VesselState]")
	var s: VesselState = _make_state()
	var bytes: PackedByteArray = s.serialize()
	_check(bytes.size() == VesselState.SERIALIZED_SIZE, "state packet is %d bytes" % bytes.size())
	var d: VesselState = VesselState.deserialize(bytes)
	_check(d.equals_approx(s), "state round-trip exact")
	_check(d.section == 2 and d.finished and is_equal_approx(d.finish_time, 181.333), "section / finished / finish_time round-trip")
	_check(d.capsized, "capsized flag round-trip")
	var fresh: VesselState = VesselState.new()
	_check(fresh.section == 1 and not fresh.finished, "new state starts in Section 1, not finished")
	var c: VesselState = s.duplicate_state()
	c.position = Vector3.ZERO
	_check(s.position != Vector3.ZERO and c.equals_approx(s) == false, "duplicate_state is independent")
	var a: VesselState = VesselState.new()
	a.position = Vector3.ZERO
	a.yaw = 3.0
	a.section = 1
	var b: VesselState = VesselState.new()
	b.position = Vector3(10, 0, 0)
	b.yaw = -3.0
	b.section = 2
	b.tick = 10
	var mid: VesselState = VesselState.lerp_state(a, b, 0.5)
	_check(mid.position.is_equal_approx(Vector3(5, 0, 0)), "lerp_state interpolates position")
	_check(absf(absf(mid.yaw) - PI) < 0.01, "lerp_state yaw takes shortest arc")
	_check(mid.section == 2, "lerp_state discrete section switches at t>=0.5")
	_check(VesselState.lerp_state(a, b, 0.0).equals_approx(a), "lerp_state t=0 equals a")

func _test_vessel_stats() -> void:
	print("[VesselStats]")
	var lf: VesselStats = VesselStats.log_flume()
	_check(lf != null and lf.vessel_id == "log_flume" and lf.display_name == "Log Flume", "log_flume() loads")
	_check(lf.stability == 5.0 and lf.capsize_roll_limit > VesselStats.rubber_duck().capsize_roll_limit, "Log Flume more stable than Rubber Duck")
	_check(lf.mass > 0.0 and lf.collision_radius > 0.0, "mass / collision radius set")
	var err: Error = ResourceSaver.save(lf, "user://log_flume_test.tres")
	var loaded: VesselStats = ResourceLoader.load("user://log_flume_test.tres", "", ResourceLoader.CACHE_MODE_IGNORE) as VesselStats
	_check(err == OK and loaded != null and loaded.top_speed == lf.top_speed, "VesselStats saves/loads as .tres")

func _test_course_config() -> void:
	print("[CourseConfig]")
	var c: CourseConfig = CourseConfig.thames_greybox()
	_check(not c.is_loop and c.section_count == 3, "Thames is point-to-point with 3 sections")
	c.course_length_m = 900.0
	_check(c.section_for_progress(10.0) == 1 and c.section_for_progress(450.0) == 2 and c.section_for_progress(899.0) == 3, "equal sections map progress to 1/2/3")
	_check(c.is_past_finish(901.0) and not c.is_past_finish(100.0), "finish detection")
	c.section_boundaries_s = PackedFloat32Array([200.0, 700.0])
	_check(c.section_for_progress(250.0) == 2 and c.section_for_progress(750.0) == 3, "custom section boundaries")

func _test_river_contracts() -> void:
	print("[RiverSample / RiverFlowField]")
	var rs: RiverSample = RiverSample.new()
	rs.signed_lateral = -0.5
	_check(rs.duplicate_sample().signed_lateral == -0.5, "RiverSample duplicate")
	var ff: RiverFlowField = RiverFlowField.new()
	_check(ff.course_hash() == GameConfig.COURSE_HASH_SEED, "flow field default course hash uses seed")
	_check(ff.sample_at_tick(Vector3.ZERO, 5) is RiverSample, "sample_at_tick returns RiverSample")

func _mk(peer: int, pos: Vector3, vel: Vector3) -> VesselState:
	var s: VesselState = VesselState.new()
	s.peer_id = peer
	s.position = pos
	s.velocity = vel
	return s

func _test_bump() -> void:
	print("[BumpResolver / BumpEvent]")
	var st: VesselStats = VesselStats.log_flume()
	var far_a: VesselState = _mk(1, Vector3.ZERO, Vector3.ZERO)
	var far_b: VesselState = _mk(2, Vector3(20, 0, 0), Vector3.ZERO)
	var none: Array[BumpEvent] = BumpResolver.resolve(far_a, st, far_b, st, 1)
	_check(none.size() == 2 and none[0].impulse == Vector3.ZERO and none[0].separation == Vector3.ZERO, "no bump when apart")
	# A rams B from the side: A moving +X, B stationary slightly ahead and to the side.
	var a: VesselState = _mk(1, Vector3.ZERO, Vector3(8, 0, 0))
	var b: VesselState = _mk(2, Vector3(2.5, 0, 1.0), Vector3.ZERO)
	_check(BumpResolver.are_touching(a, st, b, st), "overlapping hulls detected")
	var ev: Array[BumpEvent] = BumpResolver.resolve(a, st, b, st, 77)
	_check(ev[0].tick == 77 and ev[0].peer_id == 1 and ev[0].other_peer_id == 2, "event ids/tick")
	_check(ev[0].impact_speed > 0.0, "closing impact detected")
	_check(ev[0].is_rammer and not ev[1].is_rammer, "A identified as rammer")
	_check(ev[1].impulse.length() > 0.1 and ev[0].impulse.dot(ev[1].impulse) < 0.0, "impulses push vessels apart")
	_check(absf(ev[0].roll_nudge) > 0.0 or absf(ev[1].roll_nudge) > 0.0, "side bump gives roll nudge")
	var a2: VesselState = a.duplicate_state()
	var b2: VesselState = b.duplicate_state()
	BumpResolver.apply(a2, ev[0])
	BumpResolver.apply(b2, ev[1])
	var before: float = Vector2(b.position.x - a.position.x, b.position.z - a.position.z).length()
	var after: float = Vector2(b2.position.x - a2.position.x, b2.position.z - a2.position.z).length()
	_check(after > before, "water-cushion separation increases gap")
	var ev2: Array[BumpEvent] = BumpResolver.resolve(a, st, b, st, 77)
	_check(ev2[0].impulse == ev[0].impulse and ev2[1].roll_nudge == ev[1].roll_nudge, "bump resolution deterministic")
	# Tippy vessel gets a bigger roll nudge than a stable one for the same hit.
	var duck: VesselStats = VesselStats.rubber_duck()
	var evd: Array[BumpEvent] = BumpResolver.resolve(a, st, b, duck, 77)
	_check(absf(evd[1].roll_nudge) > absf(ev[1].roll_nudge), "lower Stability -> larger roll nudge")
	# Separating vessels: no impulse.
	var s1: VesselState = _mk(1, Vector3.ZERO, Vector3(-3, 0, 0))
	var s2: VesselState = _mk(2, Vector3(2.0, 0, 0), Vector3(3, 0, 0))
	var evs: Array[BumpEvent] = BumpResolver.resolve(s1, st, s2, st, 5)
	_check(evs[0].impulse == Vector3.ZERO and evs[0].separation.length() > 0.0, "separating overlap only separates")

func _test_wake() -> void:
	print("[WakeField / WakeSample]")
	var wf: WakeField = WakeField.new()
	var ws: WakeSample = wf.sample_wake(Vector3.ZERO, 0.0, 1, VesselStats.log_flume(), 0)
	_check(ws != null and not ws.in_wake, "default wake sample is empty")
	_check(is_equal_approx(WakeField.alignment_factor(0.0), 1.0), "in-line wake riding surfs fully")
	_check(is_equal_approx(WakeField.alignment_factor(PI / 2.0), 0.0), "sideways crossing gets no surf boost")
	_check(is_equal_approx(WakeField.sideways_factor(PI / 2.0), 1.0), "right-angle crossing gets full roll nudge")
	_check(is_equal_approx(WakeField.sideways_factor(0.0), 0.0), "in-line riding gets no roll nudge")
	_check(is_equal_approx(WakeField.crossing_angle_between(0.0, PI), 0.0), "wake direction has no front/back")

func _test_quality() -> void:
	print("[QualitySettings]")
	QualitySettings.apply_preset(root, QualitySettings.Preset.MEDIUM)
	_check(QualitySettings.current_preset == QualitySettings.Preset.MEDIUM, "apply MEDIUM")
	QualitySettings.apply_preset(root, QualitySettings.Preset.HIGH)
	_check(root.msaa_3d == Viewport.MSAA_4X, "HIGH uses 4x MSAA")
	QualitySettings.apply_preset(root, QualitySettings.Preset.LOW)
	_check(root.msaa_3d == Viewport.MSAA_DISABLED, "LOW disables MSAA")
	_check(QualitySettings.preset_name(QualitySettings.Preset.HIGH) == "High", "preset names")
