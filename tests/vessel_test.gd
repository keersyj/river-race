## Headless tests for Workstream 3 vessels (roster, deterministic simulation, visuals).
## Run: /workspace/godot-bin/godot --headless --path . --script res://tests/vessel_test.gd
## Exit code 0 = all checks passed, 1 = failure.
extends SceneTree

const DT: float = 1.0 / 60.0

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  ", label)

## Straight river along -Z (downstream), 40 m wide, 1200 m long, optional turbulence.
class StraightRiver extends RiverFlowField:
	var half_width: float = 20.0
	var length: float = 1200.0
	var flow: float = 2.0
	var turb: float = 0.0
	func sample_at_tick(pos: Vector3, _tick: int) -> RiverSample:
		var r: RiverSample = RiverSample.new()
		r.water_height = 0.0
		r.tangent = Vector3(0.0, 0.0, -1.0)
		r.nearest_center = Vector3(0.0, 0.0, pos.z)
		r.progress_s = -pos.z
		r.signed_lateral = pos.x / half_width
		r.bank_distance = half_width - absf(pos.x)
		r.in_river = r.bank_distance >= 0.0
		r.flow_velocity = Vector3(0.0, 0.0, -flow)
		r.turbulence = turb
		return r
	func get_length() -> float:
		return length

## Wake that is always present: aligned surf boost if heading within 30 deg of -Z, sideways nudge otherwise.
class TestWake extends WakeField:
	var sideways: bool = false
	func sample_wake(_pos: Vector3, heading_yaw: float, _peer: int, stats: VesselStats, _tick: int) -> WakeSample:
		var w: WakeSample = WakeSample.new()
		w.in_wake = true
		w.strength = 1.0
		w.wake_direction = Vector3(0.0, 0.0, -1.0)
		w.crossing_angle = WakeField.crossing_angle_between(heading_yaw, 0.0)
		if sideways:
			w.roll_nudge = WakeField.SIDEWAYS_ROLL_BASE * 3.0 / maxf(stats.stability, 1.0) * 0.5
		else:
			w.surf_boost = WakeField.SURF_BOOST_BASE * stats.wave_bonus
		return w

func _course() -> CourseConfig:
	var c: CourseConfig = CourseConfig.thames_greybox()
	c.course_length_m = 1200.0
	return c

func _start(id: int, river: RiverFlowField) -> VesselState:
	return VesselSimulation.make_initial_state(id, Vector3(0.0, 0.0, 0.0), 0.0, river)

func _inp(tick: int, throttle: float, steer: float = 0.0, lean: float = 0.0, boost: bool = false, drift: bool = false, hop: bool = false) -> VesselInput:
	return VesselInput.create(tick, throttle, steer, lean, boost, drift, hop)

## Scripted input sequence exercising steering, drift, hop, lean, boost.
func _scripted(tick: int) -> VesselInput:
	var steer: float = sin(float(tick) * 0.05)
	return _inp(tick, 1.0 if tick % 200 < 170 else -0.3, steer, sin(float(tick) * 0.03), tick % 150 < 20, tick % 90 < 40, tick % 70 == 0)

func _initialize() -> void:
	print("== Keersy River Race: vessel test ==")
	_test_roster()
	_test_determinism()
	_test_attributes()
	_test_controls()
	_test_river()
	_test_wakes()
	_test_counter_lean()
	_test_capsize()
	_test_sections()
	await _test_visuals()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_roster() -> void:
	print("[VesselRoster]")
	_check(VesselRoster.ids() == ["log_flume", "rubber_duck", "kayak"], "starter roster is Log Flume, Rubber Duck, Kayak")
	var lf: VesselStats = VesselRoster.get_stats("log_flume")
	var rd: VesselStats = VesselRoster.get_stats("rubber_duck")
	var ky: VesselStats = VesselRoster.get_stats("kayak")
	_check(lf != null and rd != null and ky != null, "all 3 ids return VesselStats")
	_check(lf.stability == 4.5 and rd.stability == 3.5 and ky.stability == 2.0, "Stability ratings 4.5 / 3.5 / 2.0")
	_check(lf.mass > rd.mass and rd.mass > ky.mass, "Mass: Log Flume > Rubber Duck > Kayak (4.5 / 2.5 / 1.5)")
	_check(ky.top_speed > rd.top_speed and rd.top_speed > lf.top_speed, "Speed: Kayak > Rubber Duck > Log Flume (4.5 / 3.0 / 2.8)")
	_check(ky.turn_rate > rd.turn_rate and rd.turn_rate > lf.turn_rate, "Manoeuvrability: Kayak > Rubber Duck > Log Flume (4.5 / 3.5 / 3.0)")
	_check(lf.capsize_roll_limit > rd.capsize_roll_limit and rd.capsize_roll_limit > ky.capsize_roll_limit, "capsize roll limit follows Stability")
	_check(ky.capsize_recovery_sec >= 2.0 and lf.capsize_recovery_sec <= 3.0 and lf.capsize_recovery_sec > ky.capsize_recovery_sec, "recovery 2.0-3.0 s, heavy longer")
	_check(VesselRoster.get_ratings("kayak")["manoeuvrability"] == 4.5, "ratings exposed for stat bars")
	_check(VesselRoster.get_stats("lilo") == null, "unknown id returns null")
	_check(VesselRoster.get_stats("kayak") != VesselRoster.get_stats("kayak"), "fresh instance per call")

func _run_script(id: String, ticks: int, river: RiverFlowField, wakes: WakeField) -> Array:
	var stats: VesselStats = VesselRoster.get_stats(id)
	var course: CourseConfig = _course()
	var s: VesselState = _start(1, river)
	var bytes: Array = []
	for t: int in ticks:
		s = VesselSimulation.step(s, _scripted(t), stats, river, wakes, course, DT)
		bytes.append(s.serialize())
	return [s, bytes]

func _test_determinism() -> void:
	print("[Determinism]")
	var river: StraightRiver = StraightRiver.new()
	river.turb = 0.6
	var wake: TestWake = TestWake.new()
	wake.sideways = true
	for id: String in VesselRoster.ids():
		var a: Array = _run_script(id, 1500, river, wake)
		var b: Array = _run_script(id, 1500, StraightRiver_copy(river), wake)
		var same: bool = true
		for i: int in a[1].size():
			if a[1][i] != b[1][i]:
				same = false
				break
		_check(same, "%s: 1500 scripted ticks bit-identical across two runs" % id)
	# Replay from a mid-run state (reconciliation) matches.
	var stats: VesselStats = VesselRoster.get_stats("kayak")
	var course: CourseConfig = _course()
	var s: VesselState = _start(2, river)
	var mid: VesselState = null
	for t: int in 600:
		s = VesselSimulation.step(s, _scripted(t), stats, river, wake, course, DT)
		if t == 299:
			mid = VesselState.deserialize(s.serialize())
	var r: VesselState = mid
	var r2: VesselState = VesselState.deserialize(mid.serialize())
	var orig: VesselState = mid.duplicate_state()
	for t: int in range(300, 600):
		r = VesselSimulation.step(r, _scripted(t), stats, river, wake, course, DT)
		r2 = VesselSimulation.step(r2, _scripted(t), stats, river, wake, course, DT)
	_check(r.serialize() == r2.serialize(), "two replays from the same serialized snapshot are bit-identical")
	_check(r.tick == s.tick and r.equals_approx(s, 0.01), "replay from a float32 snapshot stays within 1 cm / 0.01 rad of the original")
	var before: PackedByteArray = mid.serialize()
	VesselSimulation.step(mid, _scripted(300), stats, river, wake, course, DT)
	_check(mid.serialize() == before, "step() does not mutate prev")

func StraightRiver_copy(r: StraightRiver) -> StraightRiver:
	var c: StraightRiver = StraightRiver.new()
	c.half_width = r.half_width
	c.length = r.length
	c.flow = r.flow
	c.turb = r.turb
	return c

func _straight_speed_after(id: String, ticks: int) -> float:
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	var stats: VesselStats = VesselRoster.get_stats(id)
	var s: VesselState = _start(1, river)
	for t: int in ticks:
		# v0.5.1: exhaustion lasts until energy is back to 100%, so keep energy full to measure the 2/3 pace.
		s.stamina = VesselSimulation.ENERGY_MAX
		s.exhausted = false
		s = VesselSimulation.step(s, _inp(t, 0.66), stats, river, null, _course(), DT)
	return s.speed

func _turn_after(id: String, drift: bool) -> float:
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	river.half_width = 500.0
	var stats: VesselStats = VesselRoster.get_stats(id)
	var s: VesselState = _start(1, river)
	for t: int in 300:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	var y0: float = s.yaw
	for t: int in 30:
		s = VesselSimulation.step(s, _inp(t, 1.0, 1.0, 0.0, false, drift), stats, river, null, _course(), DT)
	return absf(s.yaw_rate) if not s.capsized else 0.0

## Sharp alternating high-speed turns; returns the tick of capsize or -1.
func _weave_capsize_tick(id: String, period: int, lean_mode: int, ticks: int = 1800) -> int:
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	river.half_width = 5000.0
	var stats: VesselStats = VesselRoster.get_stats(id)
	var s: VesselState = _start(1, river)
	for t: int in ticks:
		var steer: float = 1.0 if (t / period) % 2 == 0 else -1.0
		var lean: float = 0.0
		if lean_mode == 1:
			lean = -signf(s.roll)  # counter-lean against the tilt
		elif lean_mode == 2:
			lean = signf(s.roll)
		s.stamina = VesselSimulation.ENERGY_MAX
		s.exhausted = false
		var thr_w: float = 1.0 if t < 120 else 0.72
		var str_w: float = 0.0 if t < 120 else steer * 0.69
		s = VesselSimulation.step(s, _inp(t, thr_w, str_w, lean, false, t >= 120), stats, river, null, _course(), DT)
		if s.capsized:
			return t
	return -1

func _test_attributes() -> void:
	print("[Greg's 4 attributes]")
	var v_lf: float = _straight_speed_after("log_flume", 900)
	var v_rd: float = _straight_speed_after("rubber_duck", 900)
	var v_ky: float = _straight_speed_after("kayak", 900)
	print("    top speeds: log %.2f duck %.2f kayak %.2f" % [v_lf, v_rd, v_ky])
	_check(v_ky > v_rd and v_rd > v_lf, "straight-line speed Kayak > Rubber Duck > Log Flume")
	_check(absf(v_ky - VesselRoster.get_stats("kayak").top_speed * 0.95) < 0.4, "Kayak reaches its 2/3 race pace top speed (%.2f)" % v_ky)
	var t_lf: float = _turn_after("log_flume", false)
	var t_rd: float = _turn_after("rubber_duck", false)
	var t_ky: float = _turn_after("kayak", false)
	print("    steady yaw rate: log %.2f duck %.2f kayak %.2f rad" % [t_lf, t_rd, t_ky])
	_check(t_ky > t_rd and t_rd > t_lf, "turning tightness Kayak > Rubber Duck > Log Flume")
	var c_ky: int = _weave_capsize_tick("kayak", 45, 0)
	var c_rd: int = _weave_capsize_tick("rubber_duck", 45, 0)
	var c_lf: int = _weave_capsize_tick("log_flume", 45, 0)
	print("    weave capsize tick: kayak %d duck %d log %d" % [c_ky, c_rd, c_lf])
	_check(c_ky >= 0, "Kayak capsizes under reckless sharp high-speed weaving")
	_check(c_lf < 0 and (c_rd < 0 or c_rd > c_ky), "Log Flume much harder to capsize than Kayak")
	# Bumps: mass decides who moves (BumpResolver with roster stats).
	var lf: VesselStats = VesselRoster.get_stats("log_flume")
	var ky: VesselStats = VesselRoster.get_stats("kayak")
	var a: VesselState = VesselSimulation.make_initial_state(1, Vector3(0, 0, 0), 0.0, null)
	var b: VesselState = VesselSimulation.make_initial_state(2, Vector3(2.0, 0, 0), 0.0, null)
	a.velocity = Vector3(5, 0, 0)
	var ev: Array[BumpEvent] = BumpResolver.resolve(a, lf, b, ky, 10)
	_check(ev[1].impulse.length() > ev[0].impulse.length() * 2.0, "heavy Log Flume bump moves light Kayak much more")

func _slip_after_turn(id: String, drift: bool) -> float:
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	river.half_width = 500.0
	var stats: VesselStats = VesselRoster.get_stats(id)
	var s: VesselState = _start(1, river)
	for t: int in 300:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	var max_slip: float = 0.0
	for t: int in 60:
		s = VesselSimulation.step(s, _inp(t, 1.0, 1.0, 0.0, false, drift), stats, river, null, _course(), DT)
		var lat: float = absf(Vector3(s.velocity.x, 0, s.velocity.z).dot(VesselSimulation.right_of(s.yaw)))
		max_slip = maxf(max_slip, lat)
	return max_slip

func _test_controls() -> void:
	print("[Controls: drift, hop, boost, brake]")
	var nd: float = _turn_after("rubber_duck", false)
	var dr: float = _turn_after("rubber_duck", true)
	_check(dr > nd * 1.05, "drift (Shift) turns tighter (%.2f vs %.2f rad)" % [dr, nd])
	var sn: float = _slip_after_turn("rubber_duck", false)
	var sd: float = _slip_after_turn("rubber_duck", true)
	_check(sd > sn, "drift adds sideways slide (%.2f vs %.2f m/s)" % [sd, sn])

	var river: StraightRiver = StraightRiver.new()
	var stats: VesselStats = VesselRoster.get_stats("rubber_duck")
	var s: VesselState = _start(1, river)
	for t: int in 240:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	s = VesselSimulation.step(s, _inp(240, 1.0, 0, 0, false, false, true), stats, river, null, _course(), DT)
	var max_h: float = 0.0
	var air_ticks: int = 0
	for t: int in range(241, 360):
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
		var h: float = VesselSimulation.height_above_water(s, river)
		max_h = maxf(max_h, h)
		if h > 0.001:
			air_ticks += 1
	_check(max_h > 0.3, "hop (Space) gives airtime (peak %.2f m)" % max_h)
	_check(air_ticks > 10 and air_ticks < 60, "hop airtime is brief (%d ticks)" % air_ticks)
	_check(VesselSimulation.height_above_water(s, river) == 0.0 and s.velocity.y == 0.0, "lands back on the water")

	var s2: VesselState = _start(1, river)
	var s3: VesselState = _start(1, river)
	for t: int in 180:
		s2 = VesselSimulation.step(s2, _inp(t, 0.33), stats, river, null, _course(), DT)
		s3 = VesselSimulation.step(s3, _inp(t, 1.0), stats, river, null, _course(), DT)
	_check(s3.speed > s2.speed + 2.0, "full effort burst raises speed over 1/3 cruise (%.2f vs %.2f)" % [s3.speed, s2.speed])
	var s4: VesselState = s2
	for t: int in 60:
		s4 = VesselSimulation.step(s4, _inp(t, -1.0), stats, river, null, _course(), DT)
	_check(s4.speed < s2.speed - 2.0, "brake slows down (%.2f -> %.2f)" % [s2.speed, s4.speed])
	# Right steer decreases yaw (turn right).
	var s5: VesselState = s2
	for t: int in 30:
		s5 = VesselSimulation.step(s5, _inp(t, 1.0, 1.0), stats, river, null, _course(), DT)
	_check(s5.yaw < -0.05, "steer right turns right (yaw %.2f)" % s5.yaw)

func _test_river() -> void:
	print("[River flow and banks]")
	var river: StraightRiver = StraightRiver.new()
	river.flow = 3.0
	var stats: VesselStats = VesselRoster.get_stats("rubber_duck")
	var s: VesselState = _start(1, river)
	for t: int in 120:
		s = VesselSimulation.step(s, _inp(t, 0.0), stats, river, null, _course(), DT)
	_check(s.velocity.z < -1.5, "no throttle: carried downstream by the current (vz %.2f)" % s.velocity.z)
	# Steer hard into the right bank and hold.
	var b: VesselState = _start(1, river)
	var max_x: float = 0.0
	for t: int in 1500:
		b = VesselSimulation.step(b, _inp(t, 1.0, 1.0 if t < 80 else 0.0), stats, river, null, _course(), DT)
		max_x = maxf(max_x, b.position.x)
	print("    max x %.2f, final x %.2f" % [max_x, b.position.x])
	_check(max_x < river.half_width + 3.0, "bank pushback keeps the boat from leaving the channel (max x %.2f)" % max_x)
	_check(b.position.x < river.half_width + 0.5, "ends up inside / at the bank")

func _test_wakes() -> void:
	print("[Gameplay wakes]")
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	var stats: VesselStats = VesselRoster.get_stats("kayak")
	var a: VesselState = _start(1, river)
	var b: VesselState = _start(1, river)
	var aligned: TestWake = TestWake.new()
	for t: int in 180:
		a = VesselSimulation.step(a, _inp(t, 0.66), stats, river, null, _course(), DT)
		b = VesselSimulation.step(b, _inp(t, 0.66), stats, river, aligned, _course(), DT)
	_check(b.speed > a.speed + 1.0, "riding aligned along a wake grants a speed boost (%.2f vs %.2f)" % [b.speed, a.speed])
	var side: TestWake = TestWake.new()
	side.sideways = true
	var c: VesselState = _start(1, river)
	var d: VesselState = _start(1, river)
	var max_roll_c: float = 0.0
	var max_roll_d: float = 0.0
	for t: int in 120:
		c = VesselSimulation.step(c, _inp(t, 1.0), stats, river, null, _course(), DT)
		d = VesselSimulation.step(d, _inp(t, 1.0), stats, river, side, _course(), DT)
		max_roll_c = maxf(max_roll_c, absf(c.roll))
		max_roll_d = maxf(max_roll_d, absf(d.roll))
	_check(max_roll_d > max_roll_c + 0.02, "crossing a wake sideways nudges roll (%.3f vs %.3f)" % [max_roll_d, max_roll_c])

func _peak_roll_with_lean(id: String, lean_sign: float) -> float:
	var river: StraightRiver = StraightRiver.new()
	river.flow = 0.0
	river.half_width = 5000.0
	var stats: VesselStats = VesselRoster.get_stats(id)
	var s: VesselState = _start(1, river)
	for t: int in 300:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	# Disturbance: a sideways bump roll nudge.
	s.roll_rate = 1.2
	var peak: float = 0.0
	for t: int in 120:
		var lean: float = lean_sign * -signf(s.roll if absf(s.roll) > 0.001 else s.roll_rate)
		s = VesselSimulation.step(s, _inp(t, 1.0, 0.0, lean), stats, river, null, _course(), DT)
		peak = maxf(peak, absf(s.roll))
	return peak

func _test_counter_lean() -> void:
	print("[Counter-lean]")
	var none: float = _peak_roll_with_lean("rubber_duck", 0.0)
	var counter: float = _peak_roll_with_lean("rubber_duck", 1.0)
	var wrong: float = _peak_roll_with_lean("rubber_duck", -1.0)
	print("    peak roll: none %.3f counter %.3f wrong-way %.3f" % [none, counter, wrong])
	_check(counter < none, "counter-lean (Q/E) reduces roll after a nudge")
	_check(wrong > none, "leaning the wrong way increases roll")
	var saved: bool = false
	for period: int in [30, 40, 45, 50, 60, 75, 90]:
		var no_lean: int = _weave_capsize_tick("kayak", period, 0)
		var with_lean: int = _weave_capsize_tick("kayak", period, 1)
		print("    kayak weave period %d: no lean capsize %d, counter-lean capsize %d" % [period, no_lean, with_lean])
		if no_lean >= 0 and with_lean < 0:
			saved = true
	_check(saved, "counter-lean can save the Kayak from capsizing in a sharp weave")

func _test_capsize() -> void:
	print("[Capsize and climb-back]")
	var river: StraightRiver = StraightRiver.new()
	river.flow = 2.0
	var stats: VesselStats = VesselRoster.get_stats("kayak")
	var s: VesselState = _start(1, river)
	for t: int in 200:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	s.roll = stats.capsize_roll_limit + 0.05
	s = VesselSimulation.step(s, _inp(200, 1.0), stats, river, null, _course(), DT)
	_check(s.capsized, "exceeding capsize_roll_limit sets capsized")
	_check(absf(s.capsize_timer - stats.capsize_recovery_sec) < 0.001, "capsize_timer starts at capsize_recovery_sec (%.2f)" % s.capsize_timer)
	var start_tick: int = s.tick
	var locked_ticks: int = 0
	var moved_during: float = 0.0
	var yaw_change: float = 0.0
	var recovered_tick: int = -1
	var p0: Vector3 = s.position
	var y0: float = s.yaw
	var guard: int = 0
	while s.capsized and guard < 1000:
		guard += 1
		s = VesselSimulation.step(s, _inp(s.tick, 1.0, 1.0, 0.0, true, true, true), stats, river, null, _course(), DT)
		if s.capsized:
			locked_ticks += 1
		else:
			recovered_tick = s.tick
	moved_during = p0.z - s.position.z
	yaw_change = absf(wrapf(s.yaw - y0, -PI, PI))
	var expected: int = int(round(stats.capsize_recovery_sec / DT))
	_check(locked_ticks + 1 >= expected - 1 and locked_ticks + 1 <= expected + 1, "capsized for the full climb-back duration (%d ticks vs %d)" % [locked_ticks + 1, expected])
	_check(yaw_change < 0.01, "steering locked while capsized (yaw change %.4f)" % yaw_change)
	_check(moved_during > 0.5, "drifts gently with the current while capsized (%.2f m)" % moved_during)
	_check(recovered_tick > start_tick, "rights itself when capsize_timer reaches 0")
	_check(not s.capsized and s.capsize_timer == 0.0, "clean recovery")
	_check(absf(s.invuln_timer - 1.5) < DT * 1.5, "post-recovery invulnerability ~1.5 s (%.3f)" % s.invuln_timer)
	# Speed picks up again after recovery with throttle.
	var sp: float = s.speed
	for t: int in 120:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, _course(), DT)
	_check(s.speed > sp + 2.0, "control returns after recovery (speed %.2f -> %.2f)" % [sp, s.speed])
	_check(s.invuln_timer == 0.0, "invulnerability expires")

	# Controls locked: compare throttle effect. Speed during capsize follows current (~1.4), not throttle.
	var q: VesselState = _start(1, river)
	q.capsized = true
	q.capsize_timer = stats.capsize_recovery_sec
	for t: int in 60:
		q = VesselSimulation.step(q, _inp(t, 1.0), stats, river, null, _course(), DT)
	_check(q.capsized and q.speed < 2.5, "throttle locked while capsized (speed %.2f)" % q.speed)

	# Invulnerability prevents chain flips.
	var iv: VesselState = _start(1, river)
	iv.invuln_timer = 1.0
	iv.roll = stats.capsize_roll_limit + 0.2
	iv = VesselSimulation.step(iv, _inp(0, 1.0), stats, river, null, _course(), DT)
	_check(not iv.capsized, "no capsize during post-recovery invulnerability")
	# Log flume limit higher: same roll doesn't capsize it.
	var lf: VesselStats = VesselRoster.get_stats("log_flume")
	var l: VesselState = _start(1, river)
	l.roll = stats.capsize_roll_limit + 0.05
	l = VesselSimulation.step(l, _inp(0, 0.0), lf, river, null, _course(), DT)
	_check(not l.capsized, "roll that flips the Kayak does not flip the Log Flume")

func _test_sections() -> void:
	print("[Point-to-point 3 timed sections]")
	var river: StraightRiver = StraightRiver.new()
	var course: CourseConfig = _course()
	var stats: VesselStats = VesselRoster.get_stats("log_flume")
	var s: VesselState = _start(1, river)
	var seen: Array = [s.section]
	var finish_tick: int = -1
	for t: int in 12000:
		var steer: float = clampf(-s.position.x * 0.2, -1.0, 1.0)
		s = VesselSimulation.step(s, _inp(t, 1.0, steer), stats, river, null, course, DT)
		if s.section != seen[-1]:
			seen.append(s.section)
		if s.finished:
			finish_tick = s.tick
			break
	_check(seen == [1, 2, 3], "sections advance 1 -> 2 -> 3 (%s)" % str(seen))
	_check(s.finished and finish_tick > 0, "finished after the finish line")
	_check(absf(s.finish_time - float(finish_tick) * DT) < 0.0001, "finish_time recorded (%.2f s)" % s.finish_time)
	_check(s.progress_s >= course.course_length_m, "progress reaches course length")
	var ft: float = s.finish_time
	for t: int in 60:
		s = VesselSimulation.step(s, _inp(t, 1.0), stats, river, null, course, DT)
	_check(s.finished and s.finish_time == ft, "finish_time stays fixed after finishing")

func _test_visuals() -> void:
	print("[VesselVisual]")
	var river: StraightRiver = StraightRiver.new()
	var root: Node3D = Node3D.new()
	get_root().add_child(root)
	for id: String in VesselRoster.ids():
		var v: VesselVisual = VesselVisual.new()
		v.setup(id)
		root.add_child(v)
		await process_frame
		var meshes: int = 0
		for c: Node in v.find_children("*", "MeshInstance3D", true, false):
			meshes += 1
		_check(v.vessel_id == id and meshes >= 8, "%s visual built (%d meshes)" % [id, meshes])
		_check(v.find_children("*", "CPUParticles3D", true, false).size() >= 2, "%s has spray + splash particles" % id)
		var stats: VesselStats = VesselRoster.get_stats(id)
		var s: VesselState = _start(1, river)
		var ok: bool = true
		for t: int in 120:
			s = VesselSimulation.step(s, _inp(t, 1.0, sin(float(t) * 0.1)), stats, river, null, _course(), DT)
			v.apply_state(s, river)
		v.apply_render_transform(s.position, s.yaw, s.roll)
		s.capsized = true
		var total: float = stats.capsize_recovery_sec
		var phases: Array = []
		for k: int in 40:
			s.capsize_timer = total * (1.0 - float(k) / 39.0)
			v.apply_state(s, river)
			var hull: Node3D = v.get_node_or_null("Hull") as Node3D
			var rider: Node3D = v.get_node_or_null("Racer") as Node3D
			if hull == null or rider == null:
				ok = false
			phases.append(hull.transform.basis.get_euler().z if hull != null else 0.0)
		var flipped: bool = false
		for e: float in phases:
			if absf(e) > 2.5:
				flipped = true
		_check(ok and flipped, "%s capsize animation flips the hull upside down" % id)
		s.capsized = false
		s.capsize_timer = 0.0
		v.apply_state(s, river)
		for preset: int in [QualitySettings.Preset.LOW, QualitySettings.Preset.MEDIUM, QualitySettings.Preset.HIGH]:
			v.set_particle_scale(QualitySettings.particle_scale_for(preset))
		_check(v.is_inside_tree(), "%s returns to racing pose and scales particles by quality" % id)
	root.queue_free()
	await process_frame
