## Keersy River Race v0.5.1 Test Suite:
##   1. Keyboard steering is momentary (full while held, 0 on release) for P1 and split-screen P2
##   2. Keyboard throttle is discrete -3..+3 in steps of 1/3: press steps instantly, hold steps
##      every 1.0 s, three quick taps reach full, opposite key steps back through zero, clamps
##   3. Steering costs no energy and never reduces throttle (keyboard, stick, AI)
##   4. Touch / gamepad stick: circle-to-square decoupling, follows thumb, returns to centre
##   5. Exhaustion caps throttle at 1/3 until energy is back to 100%; steering stays full
##   6. AI behaves sensibly: cruises at 1/3 while exhausted, keeps steering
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

func _key(pk: Key, pressed: bool) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = pk
	ev.keycode = pk
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _make_race(mode: RaceLaunchConfig.PlayMode) -> ThamesRace:
	RaceLaunchConfig.play_mode = mode
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: ThamesRace = scene.instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	return race

func _initialize() -> void:
	await process_frame
	print("=== v0.5.1 Controls, Steering & Exhaustion Suite ===")
	_test_keyboard_throttle_levels()
	_test_keyboard_steering_momentary()
	_test_stick_decoupling()
	_test_steering_no_energy_and_no_throttle_loss()
	_test_exhaustion_until_full()
	await _test_race_keyboard_p1_p2()
	await _test_ai_under_new_rules()
	print("=== v0.5.1 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.002

func _test_keyboard_throttle_levels() -> void:
	print("[1] Keyboard discrete throttle levels")
	var cc: CircleControllerState = CircleControllerState.new()
	cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0 / 3.0), "press Up steps to 1/3 instantly (%.3f)" % cc.pointer.y)
	for _i: int in range(59):
		cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0 / 3.0), "held 59 ticks (< 1.0 s) still 1/3 (%.3f)" % cc.pointer.y)
	cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 2.0 / 3.0), "held 1.0 s steps to 2/3 (%.3f)" % cc.pointer.y)
	for _i: int in range(60):
		cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0), "held 2.0 s steps to full (%.3f)" % cc.pointer.y)
	for _i: int in range(180):
		cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0), "clamps at full forward (%.3f)" % cc.pointer.y)
	for _i: int in range(30):
		cc.step_keys(false, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0), "throttle stays where left after release (%.3f)" % cc.pointer.y)

	# Three quick taps from zero reach full with no delay
	cc.reset()
	for _t: int in range(3):
		cc.step_keys(true, false, false, false, DT)
		cc.step_keys(true, false, false, false, DT)
		cc.step_keys(false, false, false, false, DT)
	_check(_near(cc.pointer.y, 1.0), "three quick taps from zero reach full (%.3f)" % cc.pointer.y)

	# Opposite key steps back one level at a time through zero into reverse
	var expect: Array[float] = [2.0 / 3.0, 1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0, -1.0]
	var ok: bool = true
	for e: float in expect:
		cc.step_keys(false, true, false, false, DT)
		cc.step_keys(false, false, false, false, DT)
		if not _near(cc.pointer.y, e):
			ok = false
	_check(ok and cc.throttle_level == -3, "Down taps step 2/3, 1/3, 0, -1/3, -2/3, -1 and clamp (level %d)" % cc.throttle_level)

	# Held reverse repeats every 1.0 s
	cc.reset()
	cc.step_keys(false, true, false, false, DT)
	_check(_near(cc.pointer.y, -1.0 / 3.0), "press Down steps to -1/3 instantly (%.3f)" % cc.pointer.y)
	for _i: int in range(60):
		cc.step_keys(false, true, false, false, DT)
	_check(_near(cc.pointer.y, -2.0 / 3.0), "held Down 1.0 s steps to -2/3 (%.3f)" % cc.pointer.y)

	# Re-pressing before 1.0 s restarts the hold timer (tap then hold)
	cc.reset()
	cc.step_keys(true, false, false, false, DT)
	for _i: int in range(40):
		cc.step_keys(true, false, false, false, DT)
	cc.step_keys(false, false, false, false, DT)
	cc.step_keys(true, false, false, false, DT)
	_check(_near(cc.pointer.y, 2.0 / 3.0) and cc.throttle_level == 2, "tap then press again steps to 2/3 (%.3f)" % cc.pointer.y)

func _test_keyboard_steering_momentary() -> void:
	print("[2] Keyboard steering momentary")
	var cc: CircleControllerState = CircleControllerState.new()
	cc.step_keys(true, false, false, false, DT)
	cc.step_keys(true, false, false, false, DT)
	cc.step_keys(false, false, false, false, DT)
	var p: Vector2 = cc.step_keys(false, false, false, true, DT)
	_check(_near(p.x, 1.0) and _near(p.y, 1.0 / 3.0), "Right held: steer +1, pointer offset sideways at throttle 1/3 (%.2f, %.2f)" % [p.x, p.y])
	p = cc.step_keys(false, false, false, false, DT)
	_check(_near(p.x, 0.0) and _near(p.y, 1.0 / 3.0), "Right released: steer 0 immediately, throttle unchanged (%.2f, %.2f)" % [p.x, p.y])
	p = cc.step_keys(false, false, true, false, DT)
	_check(_near(p.x, -1.0), "Left held: steer -1 (%.2f)" % p.x)
	p = cc.step_keys(false, false, true, true, DT)
	_check(_near(p.x, 0.0), "Left+Right together: steer 0 (%.2f)" % p.x)
	p = cc.step_keys(false, false, false, false, DT)
	_check(_near(p.x, 0.0), "Left released: steer 0 (%.2f)" % p.x)
	# Full steer + full throttle is not pulled inside the circle
	cc.set_throttle_level(3)
	p = cc.step_keys(false, false, false, true, DT)
	_check(_near(p.x, 1.0) and _near(p.y, 1.0), "full steer + full throttle both 1 (%.2f, %.2f)" % [p.x, p.y])
	_check(cc.display_pointer == p, "keyboard display pointer equals selected (steer, throttle)")

func _test_stick_decoupling() -> void:
	print("[3] Touch / gamepad stick decoupling")
	var d: float = 0.70710678
	var v: Vector2 = CircleControllerState.decouple_stick(Vector2(d, d))
	_check(_near(v.x, 1.0) and _near(v.y, 1.0), "full diagonal stick -> full steer + full throttle (%.3f, %.3f)" % [v.x, v.y])
	v = CircleControllerState.decouple_stick(Vector2(0.0, 0.6))
	_check(_near(v.x, 0.0) and _near(v.y, 0.6), "axis-aligned forward unchanged (%.3f, %.3f)" % [v.x, v.y])
	v = CircleControllerState.decouple_stick(Vector2(-0.4, 0.0))
	_check(_near(v.x, -0.4) and _near(v.y, 0.0), "axis-aligned steer unchanged (%.3f, %.3f)" % [v.x, v.y])
	v = CircleControllerState.decouple_stick(Vector2(0.3, 0.3))
	_check(_near(v.x, 0.4243) and _near(v.y, 0.4243), "partial diagonal scaled by length/max (%.3f, %.3f)" % [v.x, v.y])
	v = CircleControllerState.decouple_stick(Vector2(d, -d))
	_check(_near(v.x, 1.0) and _near(v.y, -1.0), "full diagonal reverse -> full reverse + full steer (%.3f, %.3f)" % [v.x, v.y])
	v = CircleControllerState.decouple_stick(Vector2.ZERO)
	_check(v == Vector2.ZERO, "centre stays centre")
	var cc: CircleControllerState = CircleControllerState.new()
	cc.set_stick(Vector2(d, d))
	_check(_near(cc.pointer.x, 1.0) and _near(cc.pointer.y, 1.0), "set_stick simulation uses decoupled axes")
	_check(_near(cc.display_pointer.x, d) and _near(cc.display_pointer.y, d), "set_stick display follows the raw thumb")

func _speed_after(throttle: float, steer: float, ticks: int, exhausted: bool = false) -> VesselState:
	var river: FlatRiver = FlatRiver.new()
	river.flow = 0.0
	var course: CourseConfig = CourseConfig.thames_greybox()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var s: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	if exhausted:
		s.exhausted = true
		s.stamina = 10.0
	for t: int in range(ticks):
		s = VesselSimulation.step(s, VesselInput.create(t, throttle, steer, 0.0, false), stats, river, null, course, DT)
	return s

func _test_steering_no_energy_and_no_throttle_loss() -> void:
	print("[4] Steering costs no energy and never reduces throttle")
	var straight: VesselState = _speed_after(1.0, 0.0, 120)
	var turning: VesselState = _speed_after(1.0, 1.0, 120)
	_check(absf(straight.stamina - turning.stamina) < 0.01, "full throttle drains the same with or without full steer (%.2f vs %.2f)" % [straight.stamina, turning.stamina])
	_check(turning.stamina < 60.0, "full throttle + full steer still drains at full effort (%.1f)" % turning.stamina)
	var steer_only: VesselState = _speed_after(0.0, 1.0, 300)
	_check(is_equal_approx(steer_only.stamina, 100.0), "steering alone for 5 s costs no energy (%.1f)" % steer_only.stamina)
	var rev_turn: VesselState = _speed_after(-1.0, -1.0, 120)
	_check(absf(rev_turn.stamina - straight.stamina) < 0.01, "full reverse + full steer drains like full throttle (%.2f)" % rev_turn.stamina)

	# Speed: full throttle while steering hard should match straight full throttle forward speed
	# (compare forward component magnitude loosely via speed)
	_check(turning.speed > straight.speed * 0.55, "steering does not cut throttle drive (turn speed %.2f, straight %.2f)" % [turning.speed, straight.speed])

func _test_exhaustion_until_full() -> void:
	print("[5] Exhaustion caps throttle until energy is back to 100%")
	var river: FlatRiver = FlatRiver.new()
	river.flow = 0.0
	var course: CourseConfig = CourseConfig.thames_greybox()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	_check(is_equal_approx(VesselSimulation.STAMINA_RECOVER_THRESHOLD, VesselSimulation.ENERGY_MAX), "recovery threshold is full energy (%.1f)" % VesselSimulation.STAMINA_RECOVER_THRESHOLD)

	var s: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, 0.0, river)
	for t: int in range(245):
		s = VesselSimulation.step(s, VesselInput.create(t, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(s.exhausted, "full throttle empties energy and exhausts")

	# Recover to ~60% while requesting full throttle: still exhausted
	var t0: int = 245
	while s.stamina < 60.0 and t0 < 900:
		s = VesselSimulation.step(s, VesselInput.create(t0, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
		t0 += 1
	_check(s.exhausted and s.stamina >= 60.0, "still exhausted at %.1f%% energy" % s.stamina)
	var capped: VesselState = _speed_after(1.0 / 3.0, 0.0, 240)
	var cruise: VesselState = s
	# Compare speed after a short settle while capped
	for _i: int in range(60):
		cruise = VesselSimulation.step(cruise, VesselInput.create(t0, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
		t0 += 1
	_check(cruise.exhausted and cruise.speed <= capped.speed + 0.2, "capped speed stays at 1/3 cruise (%.2f vs %.2f)" % [cruise.speed, capped.speed])

	while cruise.stamina < 99.0 and t0 < 1200:
		cruise = VesselSimulation.step(cruise, VesselInput.create(t0, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
		t0 += 1
	_check(cruise.exhausted, "still exhausted just below full energy (%.2f%%)" % cruise.stamina)
	var guard: int = 0
	while cruise.exhausted and guard < 120:
		cruise = VesselSimulation.step(cruise, VesselInput.create(t0, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
		t0 += 1
		guard += 1
	_check(not cruise.exhausted and cruise.stamina >= 99.9, "cap lifts when energy reaches 100%% (%.2f%%)" % cruise.stamina)
	var before: float = cruise.stamina
	for _i: int in range(30):
		cruise = VesselSimulation.step(cruise, VesselInput.create(t0, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
		t0 += 1
	_check(cruise.stamina < before - 5.0, "after recovery, full throttle drains energy again (%.1f -> %.1f)" % [before, cruise.stamina])

	# Steering stays full while exhausted: yaw rate with full steer while capped
	var ex_turn: VesselState = _speed_after(1.0, 1.0, 90, true)
	var ok_turn: VesselState = _speed_after(1.0 / 3.0, 1.0, 90, false)
	_check(ex_turn.exhausted, "exhausted turning case remains exhausted")
	_check(absf(ex_turn.yaw - ok_turn.yaw) < 0.08, "exhausted steering keeps full strength (yaw %.3f vs %.3f)" % [ex_turn.yaw, ok_turn.yaw])

	var cc: CircleControllerState = CircleControllerState.new()
	cc.set_throttle_level(3)
	cc.step_keys(false, false, false, true, DT)
	var eff: Vector2 = cc.get_effective_pointer(true)
	_check(_near(cc.pointer.y, 1.0) and _near(eff.y, 1.0 / 3.0) and _near(eff.x, 1.0), "set throttle stays 100%%, effective 1/3, steer full (set %.2f eff %.2f steer %.2f)" % [cc.pointer.y, eff.y, eff.x])

func _test_race_keyboard_p1_p2() -> void:
	print("[6] Race keyboard P1 and split-screen P2")
	var race: ThamesRace = _make_race(RaceLaunchConfig.PlayMode.SPLIT_SCREEN)
	await process_frame
	race.autopilot_p1 = false
	race._p1_circle.reset()
	race._p2_circle.reset()
	_key(KEY_D, true)
	_key(KEY_LEFT, true)
	var p1: VesselInput = race._sample_p1_input(0)
	var p2: VesselInput = race._sample_p2_input(0)
	_check(_near(p1.steer, 1.0), "P1 D held gives full right steer (%.2f)" % p1.steer)
	_check(_near(p2.steer, -1.0), "P2 Left held gives full left steer (%.2f)" % p2.steer)
	_key(KEY_D, false)
	_key(KEY_LEFT, false)
	p1 = race._sample_p1_input(1)
	p2 = race._sample_p2_input(1)
	_check(_near(p1.steer, 0.0) and _near(p2.steer, 0.0), "released steer keys return both players to 0 (%.2f, %.2f)" % [p1.steer, p2.steer])

	_key(KEY_W, true)
	_key(KEY_UP, true)
	p1 = race._sample_p1_input(2)
	p2 = race._sample_p2_input(2)
	_check(_near(p1.throttle, 1.0 / 3.0) and _near(p2.throttle, 1.0 / 3.0), "first forward press gives 1/3 for P1 and P2 (%.2f, %.2f)" % [p1.throttle, p2.throttle])
	_key(KEY_W, false)
	_key(KEY_UP, false)
	race._sample_p1_input(3)
	race._sample_p2_input(3)
	_key(KEY_W, true)
	_key(KEY_A, true)
	_key(KEY_UP, true)
	_key(KEY_RIGHT, true)
	p1 = race._sample_p1_input(4)
	p2 = race._sample_p2_input(4)
	_check(_near(p1.throttle, 2.0 / 3.0) and _near(p1.steer, -1.0), "P1 second tap 2/3 with full left steer (%.2f, %.2f)" % [p1.throttle, p1.steer])
	_check(_near(p2.throttle, 2.0 / 3.0) and _near(p2.steer, 1.0), "P2 second tap 2/3 with full right steer (%.2f, %.2f)" % [p2.throttle, p2.steer])
	for k: Key in [KEY_W, KEY_A, KEY_UP, KEY_RIGHT]:
		_key(k, false)
	p1 = race._sample_p1_input(5)
	p2 = race._sample_p2_input(5)
	_check(_near(p1.throttle, 2.0 / 3.0) and _near(p1.steer, 0.0), "P1 release keeps throttle 2/3 and drops steer (%.2f, %.2f)" % [p1.throttle, p1.steer])
	_check(_near(p2.throttle, 2.0 / 3.0) and _near(p2.steer, 0.0), "P2 release keeps throttle 2/3 and drops steer (%.2f, %.2f)" % [p2.throttle, p2.steer])
	race.queue_free()
	await process_frame

func _test_ai_under_new_rules() -> void:
	print("[7] AI under decoupled steering and full-energy recovery")
	var race: ThamesRace = _make_race(RaceLaunchConfig.PlayMode.SOLO)
	await process_frame
	var river: RiverFlowField = race.river
	var st: VesselState = VesselSimulation.make_initial_state(2, river.point_at(120.0, 0.0), 0.0, river)
	st.progress_s = 120.0
	var ai: VesselInput = race._compute_ai_input(st, 10, 0.0, 0.9)
	_check(absf(ai.throttle) <= 1.001 and absf(ai.steer) <= 1.001, "AI outputs stay in range (thr %.2f steer %.2f)" % [ai.throttle, ai.steer])
	st.exhausted = true
	st.stamina = 70.0
	var ai_ex: VesselInput = race._compute_ai_input(st, 10, 0.0, 0.9)
	_check(ai_ex.throttle <= VesselSimulation.EFFORT_SUSTAIN + 0.001, "exhausted AI cruises at <= 1/3 even at 70%% energy (%.2f)" % ai_ex.throttle)
	# Force a heading error so AI steers, and check throttle is not reduced by steering
	var tng: Vector3 = river.tangent_at_s(120.0)
	st.yaw = atan2(-tng.x, -tng.z) + 0.6
	st.exhausted = false
	st.stamina = 100.0
	var ai_turn: VesselInput = race._compute_ai_input(st, 10, 0.0, 0.9)
	_check(absf(ai_turn.steer) > 0.05, "AI steers toward its line (%.2f)" % ai_turn.steer)
	_check(ai_turn.throttle >= VesselSimulation.EFFORT_SUSTAIN - 0.001, "AI throttle is not reduced by steering (thr %.2f steer %.2f)" % [ai_turn.throttle, ai_turn.steer])
	race.queue_free()
	await process_frame
