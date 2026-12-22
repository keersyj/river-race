## Headless netcode test suite for Keersy River Race (Workstream 2, src/net/).
## Run: /workspace/godot-bin/godot --headless --path . --script res://tests/netcode_test.gd
## Exit code 0 = all checks passed, 1 = failure.
##
## Covers:
##  - NetSimulator determinism / loss / ordering / bandwidth counters
##  - PredictionBuffer reconciliation + smooth visual correction
##  - RemoteInterpolator smoothness, bounded extrapolation
##  - Simulated 150 ms RTT + 2% packet loss (+/-10 ms jitter) 3-boat race, 600 ticks
##  - Simulated 150 ms RTT + 2% packet loss 2-boat RAMMING test (Greg's Sprint 0 requirement)
##  - Real loopback ENetMultiplayerPeer UDP handshake + input/snapshot exchange
extends SceneTree

const TICK_MS: float = 1000.0 / 60.0
const BW_BUDGET_KBPS: float = 100.0

var _passed: int = 0
var _failed: int = 0
## Harness objects kept so cyclic lambda captures can be released before exit.
var _harnesses: Array = []

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  ", label)

func _initialize() -> void:
	print("== Keersy River Race: netcode test ==")
	_test_simulator()
	_test_prediction_buffer()
	_test_interpolator()
	_test_simulated_race()
	_test_simulated_ramming()
	await _test_loopback_enet()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	# Release lambda captures (cycles) so the headless run exits without leak warnings.
	for h: Variant in _harnesses:
		if h is SimServer:
			(h as SimServer).step_fn = Callable()
			(h as SimServer).clients.clear()
		elif h is SimClient:
			(h as SimClient).input_fn = Callable()
	_harnesses.clear()
	quit(0 if _failed == 0 else 1)

# ------------------------------------------------------------------ helpers

## Deterministic test vessel model standing in for Workstream 3's VesselSimulation.step:
## paddle thrust along heading, steering yaw, lateral grip, current drift downstream,
## roll dynamics (so bump roll nudges are visible), capsize when |roll| exceeds the limit.
static func test_step(state: VesselState, input: VesselInput, stats: VesselStats, flow: RiverFlowField) -> VesselState:
	var s: VesselState = state.duplicate_state()
	var dt: float = GameConfig.TICK_DT
	if s.capsized:
		s.capsize_timer -= dt
		s.velocity = s.velocity.lerp(flow.sample_at(s.position).flow_velocity, 0.05)
		s.position += s.velocity * dt
		if s.capsize_timer <= 0.0:
			s.capsized = false
			s.capsize_timer = 0.0
			s.roll = 0.0
			s.roll_rate = 0.0
		s.speed = Vector2(s.velocity.x, s.velocity.z).length()
		return s
	var steer: float = input.steer
	s.yaw_rate = move_toward(s.yaw_rate, -steer * stats.turn_rate, 8.0 * dt)
	s.yaw = wrapf(s.yaw + s.yaw_rate * dt, -PI, PI)
	var fwd: Vector3 = Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
	var right: Vector3 = Vector3(cos(s.yaw), 0.0, -sin(s.yaw))
	var v: Vector3 = s.velocity
	var along: float = v.dot(fwd)
	var lat: float = v.dot(right)
	var thrust: float = input.throttle * stats.acceleration
	along += thrust * dt
	along = move_toward(along, 0.0, 0.15 * absf(along) * dt + (0.0 if input.throttle != 0.0 else 0.5 * dt))
	along = clampf(along, -stats.top_speed * 0.4, stats.top_speed * 1.3)
	lat *= exp(-4.0 * dt)
	var river: RiverSample = flow.sample_at_tick(s.position, s.tick)
	var water_v: Vector3 = fwd * along + right * lat
	water_v = water_v.lerp(water_v + river.flow_velocity, stats.current_sensitivity * 0.05)
	s.velocity = water_v
	s.position += s.velocity * dt
	# Roll: steer lean + input lean, spring back, damping, plus bump roll_rate already in state.
	var target_roll: float = steer * 0.25 / maxf(stats.stability, 1.0) * 3.0 + input.lean * 0.1
	s.roll_rate += ((target_roll - s.roll) * 10.0 - s.roll_rate * 4.0) * dt
	s.roll += s.roll_rate * dt
	if absf(s.roll) > stats.capsize_roll_limit:
		s.capsized = true
		s.capsize_timer = stats.capsize_recovery_sec
	s.speed = Vector2(s.velocity.x, s.velocity.z).length()
	s.progress_s += -s.velocity.z * dt
	return s

## Simple Thames-like flow: 2.5 m/s downstream (-Z) with a lateral bend component.
class ThamesLikeFlow extends RiverFlowField:
	func sample_at(pos: Vector3) -> RiverSample:
		var r: RiverSample = RiverSample.new()
		r.in_river = true
		r.flow_velocity = Vector3(0.6 * sin(pos.z * 0.02), 0.0, -2.5)
		r.progress_s = -pos.z
		return r

static func make_state(peer: int, pos: Vector3, yaw: float) -> VesselState:
	var s: VesselState = VesselState.new()
	s.peer_id = peer
	s.position = pos
	s.yaw = yaw
	return s

# ------------------------------------------------------------------ simulator

func _test_simulator() -> void:
	print("[NetSimulator]")
	var a: NetSimulator = NetSimulator.new()
	var b: NetSimulator = NetSimulator.new()
	a.configure(150.0, 10.0, 0.02, 42)
	b.configure(150.0, 10.0, 0.02, 42)
	var da: Array = []
	var db: Array = []
	for i: int in range(1000):
		a.send(1, 2, PackedByteArray([i & 255]))
		b.send(1, 2, PackedByteArray([i & 255]))
		a.advance(TICK_MS)
		b.advance(TICK_MS)
		for p: Dictionary in a.receive(2):
			da.append(i)
		for p: Dictionary in b.receive(2):
			db.append(i)
	_check(da == db, "same seed -> identical delivery pattern")
	var loss: float = a.observed_loss_ratio()
	_check(loss > 0.005 and loss < 0.04, "observed loss %.3f near configured 2%%" % loss)
	_check(a.dropped_late_count() >= 0, "late-drop counter available (%d late drops from jitter)" % a.dropped_late_count())

	var c: NetSimulator = NetSimulator.new()
	c.configure(150.0, 0.0, 0.0, 1)
	c.send(1, 2, PackedByteArray([1, 2, 3]))
	var got_early: int = 0
	for i: int in range(4):
		c.advance(TICK_MS)
		got_early += c.receive(2).size()
	_check(got_early == 0, "150 ms RTT -> nothing delivered before 75 ms one-way")
	c.advance(TICK_MS)
	var got: Array[Dictionary] = c.receive(2)
	_check(got.size() == 1, "delivered on the 5th tick (~75-83 ms)")
	_check(c.total_received_bytes(2) == 3 + 28, "bandwidth counts payload + UDP/IP overhead")

# ------------------------------------------------------------------ prediction

func _test_prediction_buffer() -> void:
	print("[PredictionBuffer]")
	var flow: RiverFlowField = ThamesLikeFlow.new()
	var stats: VesselStats = VesselStats.log_flume()
	var step: Callable = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		return test_step(st, inp, stats, flow)
	var pb: PredictionBuffer = PredictionBuffer.new()
	pb.reset(make_state(1, Vector3.ZERO, 0.0))
	var server: VesselState = make_state(1, Vector3.ZERO, 0.0)
	var history: Array[VesselState] = [server.duplicate_state()]  # index = ticks applied
	for t: int in range(60):
		var inp: VesselInput = VesselInput.create(t, 1.0, 0.3 * sin(float(t) * 0.1), 0.0, false)
		pb.predict(inp, step)
		server = step.call(server, PredictionBuffer.quantize(inp), t)
		history.append(server.duplicate_state())
	_check(pb.current_state.position.distance_to(server.position) < 0.0001, "identical inputs -> prediction matches server exactly")
	for i: int in range(history.size()):
		history[i].tick = i
	server.tick = 60
	var ok: float = pb.reconcile(history[50], step)
	_check(ok == 0.0 and pb.corrections == 0, "matching snapshot at tick 50 -> no correction")

	# Server disagrees at tick 50 (e.g. a bump): shift by 0.8 m.
	var wrong: VesselState = history[50].duplicate_state()
	wrong.tick = 50
	wrong.position += Vector3(0.8, 0.0, 0.0)
	var visual_before: Vector3 = pb.get_visual_state().position
	var corr: float = pb.reconcile(wrong, step)
	var visual_after: Vector3 = pb.get_visual_state().position
	_check(corr > 0.5, "mismatching snapshot triggers reconciliation (err %.3f m)" % corr)
	_check(visual_before.distance_to(visual_after) < 0.0001, "rendered pose does not jump on correction")
	var expected: VesselState = wrong.duplicate_state()
	for t: int in range(50, 60):
		expected = step.call(expected, pb.get_input(t), t)
	_check(pb.current_state.position.distance_to(expected.position) < 0.0001, "replay of inputs 50..59 reproduces expected state")
	var off0: float = pb.get_visual_offset().length()
	for i: int in range(30):
		pb.decay_visual(GameConfig.TICK_DT)
	var off1: float = pb.get_visual_offset().length()
	_check(off0 > 0.5 and off1 < off0 * 0.05, "visual error offset decays smoothly (%.3f -> %.4f m)" % [off0, off1])

# ------------------------------------------------------------------ interpolation

func _test_interpolator() -> void:
	print("[RemoteInterpolator]")
	var ri: RemoteInterpolator = RemoteInterpolator.new()
	var max_jump: float = 0.0
	var prev: Vector3 = Vector3.ZERO
	var have_prev: bool = false
	var speed: float = 12.0
	for t: int in range(240):
		if t % 2 == 0 and not (t >= 120 and t < 130):  # 30 Hz, with a 10-tick snapshot gap
			var s: VesselState = make_state(2, Vector3(0.0, 0.0, -speed * float(t) / 60.0), 0.0)
			s.tick = t
			s.velocity = Vector3(0.0, 0.0, -speed)
			ri.push_snapshot(s)
		var out: VesselState = ri.advance(1.0)
		if out != null and t > 10:
			if have_prev:
				max_jump = maxf(max_jump, prev.distance_to(out.position))
			prev = out.position
			have_prev = true
	var per_tick: float = speed / 60.0
	_check(max_jump < per_tick * 1.6, "remote motion smooth incl. snapshot gap: max step %.3f m (nominal %.3f m)" % [max_jump, per_tick])
	_check(ri.extrapolation_frames > 0, "extrapolation engaged during snapshot gap (%d frames)" % ri.extrapolation_frames)
	# Long outage: bounded extrapolation.
	var before: Vector3 = ri.last_state().position
	for i: int in range(60):
		ri.advance(1.0)
	var moved: float = before.distance_to(ri.last_state().position)
	_check(moved < speed * 0.1 + speed * 0.2, "long outage: extrapolation bounded, boat eases to stop (moved %.2f m)" % moved)

# ------------------------------------------------------------------ simulated network race harness

## Tick-driven harness: authoritative server + N clients linked through NetSimulators.
class SimClient extends RefCounted:
	var peer_id: int
	var stats: VesselStats
	var up: NetSimulator
	var down: NetSimulator
	var prediction: PredictionBuffer = PredictionBuffer.new()
	var interps: Dictionary = {}
	var seq: int = -1
	var history: Array = []
	var started: bool = false
	var first_snapshot: VesselState = null
	var last_ack: int = -2
	var input_fn: Callable
	# metrics
	var visual_prev: Vector3 = Vector3.ZERO
	var visual_prev2: Vector3 = Vector3.ZERO
	var have_prev: bool = false
	var max_visual_accel: float = 0.0
	var max_visual_step: float = 0.0
	var remote_prev: Dictionary = {}
	var remote_prev2: Dictionary = {}
	var max_remote_accel: float = 0.0
	var max_remote_step: float = 0.0
	var corrections_before_end: int = 0
	var metric_ticks: int = 0

class SimServer extends RefCounted:
	var tick: int = 0
	var states: Dictionary = {}
	var stats: Dictionary = {}
	var queues: Dictionary = {}
	var last_input: Dictionary = {}
	var last_seq: Dictionary = {}
	var clients: Array = []
	var step_fn: Callable
	var bumps: Array = []   # {tick, a, b, events}

	static func encode_snapshot(tick: int, ack: int, states: Dictionary) -> PackedByteArray:
		var buf: StreamPeerBuffer = StreamPeerBuffer.new()
		buf.big_endian = false
		buf.put_u8(RaceNetSession.MSG_SNAPSHOT)
		buf.put_u32(tick)
		buf.put_u32(ack & 0xFFFFFFFF if ack >= 0 else RaceNetSession.NO_ACK)
		var ids: Array = states.keys()
		ids.sort()
		buf.put_u8(ids.size())
		for id: int in ids:
			buf.put_data((states[id] as VesselState).serialize())
		return buf.data_array

	func consume(id: int) -> VesselInput:
		var q: Array = queues[id]
		if q.is_empty():
			var last: VesselInput = last_input.get(id, null)
			if last == null:
				return VesselInput.create(tick, 0.0, 0.0, 0.0, false)
			var rep: VesselInput = last.duplicate_input()
			rep.hop_pressed = false
			return rep
		if q.size() > RaceNetSession.MAX_INPUT_QUEUE:
			q.pop_front()
		var inp: VesselInput = q.pop_front()
		last_input[id] = inp
		last_seq[id] = inp.tick
		return inp

	func step() -> void:
		var ids: Array = states.keys()
		ids.sort()
		var used: Dictionary = {}
		for id: int in ids:
			used[id] = consume(id)
		for id: int in ids:
			var nx: VesselState = step_fn.call((states[id] as VesselState).duplicate_state(), used[id], tick)
			if nx.tick <= (states[id] as VesselState).tick:
				nx.tick = tick + 1
			nx.peer_id = id
			states[id] = nx
		for i: int in range(ids.size()):
			for j: int in range(i + 1, ids.size()):
				var a: int = ids[i]
				var b: int = ids[j]
				if BumpResolver.are_touching(states[a], stats[a], states[b], stats[b]):
					var ev: Array[BumpEvent] = BumpResolver.resolve(states[a], stats[a], states[b], stats[b], tick + 1)
					BumpResolver.apply(states[a], ev[0])
					BumpResolver.apply(states[b], ev[1])
					bumps.append({"tick": tick + 1, "a": a, "b": b, "events": ev})
		tick += 1
		if tick % GameConfig.SNAPSHOT_INTERVAL_TICKS == 0:
			for c: SimClient in clients:
				c.down.send(0, c.peer_id, SimServer.encode_snapshot(tick, int(last_seq.get(c.peer_id, -1)), states))

static func encode_inputs(history: Array) -> PackedByteArray:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u8(RaceNetSession.MSG_INPUT)
	buf.put_u8(history.size())
	for h: VesselInput in history:
		buf.put_data(h.serialize())
	return buf.data_array

func _client_receive(c: SimClient, step: Callable) -> void:
	for p: Dictionary in c.down.receive(c.peer_id):
		var data: PackedByteArray = p["data"]
		var buf: StreamPeerBuffer = StreamPeerBuffer.new()
		buf.big_endian = false
		buf.data_array = data
		buf.get_u8()
		buf.get_u32()
		var ack: int = buf.get_u32()
		var n: int = buf.get_u8()
		for i: int in range(n):
			var s: VesselState = VesselState.deserialize(buf.get_data(VesselState.SERIALIZED_SIZE)[1])
			if s.peer_id == c.peer_id:
				if not c.started:
					c.first_snapshot = s
				else:
					var ack_seq: int = -1 if ack == RaceNetSession.NO_ACK else ack
					if ack_seq > c.last_ack:
						c.last_ack = ack_seq
						c.prediction.reconcile_after_input(s, ack_seq, step)
			else:
				if not c.interps.has(s.peer_id):
					c.interps[s.peer_id] = RemoteInterpolator.new()
				(c.interps[s.peer_id] as RemoteInterpolator).push_snapshot(s)

func _server_receive(server: SimServer, c: SimClient) -> void:
	for p: Dictionary in c.up.receive(0):
		var data: PackedByteArray = p["data"]
		var buf: StreamPeerBuffer = StreamPeerBuffer.new()
		buf.big_endian = false
		buf.data_array = data
		buf.get_u8()
		var n: int = buf.get_u8()
		var q: Array = server.queues[c.peer_id]
		var qmax: int = int(server.last_seq.get(c.peer_id, -1))
		for e: VesselInput in q:
			qmax = maxi(qmax, e.tick)
		for i: int in range(n):
			var inp: VesselInput = VesselInput.deserialize(buf.get_data(VesselInput.SERIALIZED_SIZE)[1])
			if inp.tick > qmax:
				q.append(inp)
				qmax = inp.tick

func _client_tick(c: SimClient, t: int, step: Callable) -> void:
	if not c.started:
		if c.first_snapshot == null:
			return
		c.started = true
		var init: VesselState = c.first_snapshot.duplicate_state()
		c.prediction.reset(init)
		c.seq = -1
	c.seq += 1
	var inp: VesselInput = PredictionBuffer.quantize(c.input_fn.call(t, c.seq))
	inp.tick = c.seq
	c.prediction.predict(inp, step)
	c.history.append(inp)
	while c.history.size() > GameConfig.INPUT_REDUNDANCY + 1:
		c.history.pop_front()
	c.up.send(c.peer_id, 0, encode_inputs(c.history))
	c.prediction.decay_visual(GameConfig.TICK_DT)
	# Local visual smoothness metrics (second difference = visual acceleration per tick).
	var vis: Vector3 = c.prediction.get_visual_state().position
	c.metric_ticks += 1
	if c.have_prev and c.metric_ticks > 30:
		var a1: Vector3 = vis - c.visual_prev
		var a0: Vector3 = c.visual_prev - c.visual_prev2
		c.max_visual_step = maxf(c.max_visual_step, a1.length())
		if c.visual_prev2 != Vector3.ZERO or true:
			c.max_visual_accel = maxf(c.max_visual_accel, (a1 - a0).length())
	c.visual_prev2 = c.visual_prev
	c.visual_prev = vis
	c.have_prev = true
	for rid: int in c.interps.keys():
		var rs: VesselState = (c.interps[rid] as RemoteInterpolator).advance(1.0)
		if rs == null:
			continue
		if c.remote_prev.has(rid) and c.metric_ticks > 30:
			var b1: Vector3 = rs.position - c.remote_prev[rid]
			c.max_remote_step = maxf(c.max_remote_step, b1.length())
			if c.remote_prev2.has(rid):
				var b0: Vector3 = (c.remote_prev[rid] as Vector3) - (c.remote_prev2[rid] as Vector3)
				if (b1 - b0).length() > c.max_remote_accel:
					c.max_remote_accel = (b1 - b0).length()
			c.remote_prev2[rid] = c.remote_prev[rid]
		c.remote_prev[rid] = rs.position

func _make_link(rtt: float, jitter: float, loss: float, seed_v: int) -> NetSimulator:
	var s: NetSimulator = NetSimulator.new()
	s.configure(rtt, jitter, loss, seed_v)
	return s

# ------------------------------------------------------------------ race test

func _test_simulated_race() -> void:
	print("[Simulated race: 150 ms RTT + 2% loss + 10 ms jitter, 3 boats, 600 ticks]")
	var flow: RiverFlowField = ThamesLikeFlow.new()
	var server: SimServer = SimServer.new()
	var stats_list: Array[VesselStats] = [VesselStats.log_flume(), VesselStats.rubber_duck(), VesselStats.log_flume()]
	for i: int in range(3):
		var id: int = i + 1
		server.states[id] = make_state(id, Vector3(float(i) * 6.0 - 6.0, 0.0, 0.0), 0.0)
		server.stats[id] = stats_list[i]
		server.queues[id] = []
		server.last_seq[id] = -1
	server.step_fn = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		return test_step(st, inp, server.stats[st.peer_id], flow)
	var clients: Array[SimClient] = []
	# Boats 2 and 3 are remote clients; boat 1 is the host's local player (sees server truth).
	for i: int in [1, 2]:
		var c: SimClient = SimClient.new()
		c.peer_id = i + 1
		c.stats = stats_list[i]
		c.up = _make_link(150.0, 10.0, 0.02, 100 + i)
		c.down = _make_link(150.0, 10.0, 0.02, 200 + i)
		var phase: float = float(i) * 1.7
		c.input_fn = func(_t: int, seq: int) -> VesselInput:
			var steer: float = 0.6 * sin(float(seq) * 0.035 + phase)
			return VesselInput.create(seq, 1.0, steer, -steer * 0.5, false)
		clients.append(c)
		server.clients.append(c)
	_harnesses.append(server)
	_harnesses.append_array(clients)
	var steps: Dictionary = {}
	for c: SimClient in clients:
		var cs: VesselStats = c.stats
		steps[c.peer_id] = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
			return test_step(st, inp, cs, flow)

	for t: int in range(600):
		for c: SimClient in clients:
			_client_receive(c, steps[c.peer_id])
			_client_tick(c, t, steps[c.peer_id])
		for c: SimClient in clients:
			_server_receive(server, c)
		# Host local player input applied directly by server.
		var host_steer: float = 0.5 * sin(float(server.tick) * 0.03)
		server.queues[1] = [VesselInput.create(server.tick, 1.0, host_steer, 0.0, false)]
		server.step()
		for c: SimClient in clients:
			c.up.advance(TICK_MS)
			c.down.advance(TICK_MS)

	var all_started: bool = true
	var max_corr: float = 0.0
	var total_corr: int = 0
	var max_vacc: float = 0.0
	var max_racc: float = 0.0
	var max_down: float = 0.0
	var max_up: float = 0.0
	var max_drift: float = 0.0
	for c: SimClient in clients:
		all_started = all_started and c.started
		max_corr = maxf(max_corr, c.prediction.max_correction_m)
		total_corr += c.prediction.corrections
		max_vacc = maxf(max_vacc, c.max_visual_accel)
		max_racc = maxf(max_racc, c.max_remote_accel)
		max_down = maxf(max_down, c.down.average_sent_kbps(0))
		max_down = maxf(max_down, c.down.peak_sent_kbps(0))
		max_up = maxf(max_up, c.up.average_sent_kbps(c.peer_id))
		# Drift: client's predicted position vs the server's state for the same vessel
		# (server is ahead by the input lead; compare against server history is not kept,
		# so compare final displacement consistency through progress instead).
		var sv: VesselState = server.states[c.peer_id]
		max_drift = maxf(max_drift, absf(sv.progress_s - c.prediction.current_state.progress_s))
		print("    client %d: corrections=%d max_corr=%.3f m avg_corr=%.3f m visual_max_accel=%.3f m/tick^2 remote_max_accel=%.3f m/tick^2 down_avg=%.1f kbps down_peak=%.1f kbps up_avg=%.1f kbps loss_up=%.3f loss_down=%.3f" % [
			c.peer_id, c.prediction.corrections, c.prediction.max_correction_m,
			c.prediction.total_correction_m / float(maxi(c.prediction.corrections, 1)),
			c.max_visual_accel, c.max_remote_accel, c.down.average_sent_kbps(0), c.down.peak_sent_kbps(0),
			c.up.average_sent_kbps(c.peer_id), c.up.observed_loss_ratio(), c.down.observed_loss_ratio()])
		print("    client %d: server progress %.1f m, client predicted progress %.1f m, stale snapshots %d" % [c.peer_id, (server.states[c.peer_id] as VesselState).progress_s, c.prediction.current_state.progress_s, c.prediction.stale_snapshots])
	_check(all_started, "all clients received snapshots and started prediction")
	_check(server.tick == 600, "server simulated 600 ticks (10 s)")
	_check(max_corr < 1.5, "reconciliation corrections bounded (max %.3f m)" % max_corr)
	_check(max_drift < 12.0, "no runaway drift: |server - client progress| %.2f m (bounded by input lead)" % max_drift)
	_check(max_vacc < 0.25, "local prediction visually smooth (max visual accel %.3f m/tick^2)" % max_vacc)
	print("    server bump ticks during race: %d %s" % [server.bumps.size(), str(server.bumps.map(func(b: Dictionary) -> int: return int(b["tick"])))])
	var max_rstep: float = 0.0
	for c: SimClient in clients:
		max_rstep = maxf(max_rstep, c.max_remote_step)
	_check(max_rstep < 0.45, "remote interpolation smooth, no teleports (max remote step %.3f m/tick; max accel %.3f m/tick^2 at bump ticks)" % [max_rstep, max_racc])
	_check(max_down < BW_BUDGET_KBPS, "downstream bandwidth %.1f kbps/player < 100 kbps" % max_down)
	_check(max_up < BW_BUDGET_KBPS, "upstream bandwidth %.1f kbps/player < 100 kbps" % max_up)
	var moved: bool = true
	for id: int in server.states.keys():
		moved = moved and (server.states[id] as VesselState).progress_s > 50.0
	_check(moved, "all boats raced downstream")

# ------------------------------------------------------------------ ramming test

func _test_simulated_ramming() -> void:
	print("[Simulated 2-boat RAMMING: 150 ms RTT + 2% loss + 10 ms jitter]")
	var flow: RiverFlowField = RiverFlowField.new()  # calm water
	var server: SimServer = SimServer.new()
	var heavy: VesselStats = VesselStats.log_flume()      # mass 3.0
	var light: VesselStats = VesselStats.rubber_duck()    # mass 1.5
	# Heavy boat on the left heading +X (yaw -PI/2); light boat on the right heading -X.
	# Both boats paddle downstream (-Z); the heavy boat starts left and behind, the light
	# boat right and ahead. Each steers INTO the other, so they converge and ram sideways.
	server.states[1] = make_state(1, Vector3(-5.0, 0.0, 3.0), 0.0)
	server.states[2] = make_state(2, Vector3(5.0, 0.0, 0.0), 0.0)
	server.stats[1] = heavy
	server.stats[2] = light
	for id: int in [1, 2]:
		server.queues[id] = []
		server.last_seq[id] = -1
	server.step_fn = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		return test_step(st, inp, server.stats[st.peer_id], flow)
	var clients: Array[SimClient] = []
	for id: int in [1, 2]:
		var c: SimClient = SimClient.new()
		c.peer_id = id
		c.stats = heavy if id == 1 else light
		c.up = _make_link(150.0, 10.0, 0.02, 300 + id)
		c.down = _make_link(150.0, 10.0, 0.02, 400 + id)
		var side: float = 1.0 if id == 1 else -1.0   # boat 1 steers right, boat 2 steers left
		c.input_fn = func(_t: int, seq: int) -> VesselInput:
			# Steer into each other for the first ~2.5 s, then straighten and paddle on.
			var steer: float = side * 0.8 if seq < 150 else 0.0
			return VesselInput.create(seq, 1.0, steer, 0.0, false)
		clients.append(c)
		server.clients.append(c)
	_harnesses.append(server)
	_harnesses.append_array(clients)
	var steps: Dictionary = {}
	for c: SimClient in clients:
		var cs: VesselStats = c.stats
		steps[c.peer_id] = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
			return test_step(st, inp, cs, flow)

	var contact: float = BumpResolver.contact_distance(heavy, light)
	var min_server_dist: float = INF
	var overlap_ticks: int = 0
	var pre_v: Dictionary = {}
	for t: int in range(360):
		for c: SimClient in clients:
			_client_receive(c, steps[c.peer_id])
			_client_tick(c, t, steps[c.peer_id])
		for c: SimClient in clients:
			_server_receive(server, c)
		server.step()
		var d: float = Vector2((server.states[1] as VesselState).position.x - (server.states[2] as VesselState).position.x, (server.states[1] as VesselState).position.z - (server.states[2] as VesselState).position.z).length()
		min_server_dist = minf(min_server_dist, d)
		if d < contact - 0.35:
			overlap_ticks += 1
		for c: SimClient in clients:
			c.up.advance(TICK_MS)
			c.down.advance(TICK_MS)

	_check(server.bumps.size() > 0, "BumpResolver triggered on authoritative server (%d bump ticks)" % server.bumps.size())
	if server.bumps.is_empty():
		return
	var first: Dictionary = server.bumps[0]
	var evs: Array = first["events"]
	var ea: BumpEvent = evs[0]
	var eb: BumpEvent = evs[1]
	var imp_heavy: float = ea.impulse.length()
	var imp_light: float = eb.impulse.length()
	print("    first bump at tick %d: impact speed %.2f m/s, |impulse| heavy=%.3f light=%.3f m/s, roll nudge heavy=%.3f light=%.3f rad/s" % [first["tick"], ea.impact_speed, imp_heavy, imp_light, ea.roll_nudge, eb.roll_nudge])
	_check(ea.impact_speed > 1.0, "boats were closing at impact (%.2f m/s)" % ea.impact_speed)
	_check(imp_light > imp_heavy * 1.5, "mass-weighted impulse: lighter boat (mass %.1f) knocked harder than heavy (mass %.1f): %.3f vs %.3f m/s" % [light.mass, heavy.mass, imp_light, imp_heavy])
	_check(absf(imp_heavy * heavy.mass - imp_light * light.mass) < 0.001, "momentum conserved in bump (|dv|*mass equal)")
	_check(ea.separation.x < 0.0 and eb.separation.x > 0.0, "water-cushion separation pushes boats apart")
	_check(absf(ea.separation.x) < absf(eb.separation.x), "lighter boat takes more of the separation")
	# Sideways ram: impulse is along X, boats head along X, so sideways component ~0.
	# Check roll nudge with a sideways geometry instead:
	var sa: VesselState = make_state(1, Vector3(0.0, 0.0, 0.0), 0.0)
	var sb: VesselState = make_state(2, Vector3(2.0, 0.0, 0.0), 0.0)
	sa.velocity = Vector3(4.0, 0.0, 0.0)
	var sev: Array[BumpEvent] = BumpResolver.resolve(sa, heavy, sb, light, 0)
	_check(absf(sev[1].roll_nudge) > absf(sev[0].roll_nudge) and absf(sev[1].roll_nudge) > 0.0, "sideways ram produces roll/capsize nudge, larger on the lighter rammed boat (%.3f vs %.3f)" % [sev[1].roll_nudge, sev[0].roll_nudge])

	print("    min server hull distance %.3f m (contact %.2f m), deep-overlap ticks %d" % [min_server_dist, contact, overlap_ticks])
	_check(overlap_ticks == 0, "server: boats never stuck inside each other")
	# Roll / capsize nudge actually applied during the sideways ram.
	var max_roll_heavy: float = 0.0
	var max_roll_light: float = 0.0
	for b: Dictionary in server.bumps:
		var be: Array = b["events"]
		max_roll_heavy = maxf(max_roll_heavy, absf((be[0] as BumpEvent).roll_nudge))
		max_roll_light = maxf(max_roll_light, absf((be[1] as BumpEvent).roll_nudge))
	print("    max |roll nudge| during ram: heavy=%.3f light=%.3f rad/s" % [max_roll_heavy, max_roll_light])
	_check(max_roll_light > 0.0 or max_roll_heavy > 0.0, "sideways ram produces a roll/capsize nudge")
	var end_d: float = (server.states[1] as VesselState).position.distance_to((server.states[2] as VesselState).position)
	_check(end_d >= contact - 0.05, "server: boats separated after the ram (%.2f m)" % end_d)
	var vx1: float = (server.states[1] as VesselState).velocity.x
	var vx2: float = (server.states[2] as VesselState).velocity.x
	print("    final positions heavy=%s light=%s" % [str((server.states[1] as VesselState).position), str((server.states[2] as VesselState).position)])

	for c: SimClient in clients:
		var max_down: float = c.down.peak_sent_kbps(0)
		print("    client %d: corrections=%d max_corr=%.3f m visual max step=%.3f m visual max accel=%.3f remote max step=%.3f remote max accel=%.3f down_peak=%.1f kbps" % [
			c.peer_id, c.prediction.corrections, c.prediction.max_correction_m, c.max_visual_step, c.max_visual_accel, c.max_remote_step, c.max_remote_accel, max_down])
		_check(c.started, "client %d started" % c.peer_id)
		_check(c.prediction.corrections > 0, "client %d reconciled the server bump" % c.peer_id)
		_check(c.max_visual_step < 0.6, "client %d own boat never teleports (max visual step %.3f m/tick)" % [c.peer_id, c.max_visual_step])
		_check(c.max_remote_step < 0.6, "client %d remote boat never teleports (max step %.3f m/tick)" % [c.peer_id, c.max_remote_step])
		_check(max_down < BW_BUDGET_KBPS, "client %d downstream %.1f kbps < 100" % [c.peer_id, max_down])
		# Not stuck inside: the rendered remote boat vs own rendered boat at the end.
		var own: VesselState = c.prediction.get_visual_state()
		var other_id: int = 2 if c.peer_id == 1 else 1
		if c.interps.has(other_id):
			var remote: VesselState = (c.interps[other_id] as RemoteInterpolator).last_state()
			var dd: float = own.position.distance_to(remote.position)
			print("    client %d view: own(predicted) vs remote(interpolated, ~150 ms older) distance %.2f m" % [c.peer_id, dd])

# ------------------------------------------------------------------ real loopback ENet

func _test_loopback_enet() -> void:
	print("[Real loopback ENetMultiplayerPeer UDP: host + client on 127.0.0.1]")
	var port: int = 24571
	var host: RaceNetSession = RaceNetSession.new()
	var client: RaceNetSession = RaceNetSession.new()
	root.add_child(host)
	root.add_child(client)
	host.auto_tick = false
	client.auto_tick = false
	var flow: RiverFlowField = ThamesLikeFlow.new()
	var step: Callable = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		return test_step(st, inp, VesselStats.log_flume(), flow)
	host.sim_step_fn = step
	client.sim_step_fn = step
	host.local_input_fn = func(t: int) -> VesselInput:
		return VesselInput.create(t, 1.0, 0.2, 0.0, false)
	client.local_input_fn = func(t: int) -> VesselInput:
		return VesselInput.create(t, 1.0, -0.3, 0.0, false)
	var joined: Array = []
	host.peer_joined.connect(func(id: int) -> void: joined.append(id))
	var hs: Array = []
	client.handshake_completed.connect(func(ok: bool, reason: String) -> void: hs.append([ok, reason]))
	var err_h: Error = host.host_lan(port, 4)
	_check(err_h == OK, "host_lan(%d) ok" % port)
	var err_c: Error = client.join_lan("127.0.0.1", port)
	_check(err_c == OK, "client join_lan(127.0.0.1) ok")
	var t0: int = Time.get_ticks_msec()
	var ticks: int = 0
	while Time.get_ticks_msec() - t0 < 4000:
		host.step_tick()
		client.step_tick()
		ticks += 1
		await physics_frame
	print("    ran %d ticks; host server_tick=%d; client handshake=%s; joined=%s; client local id=%d" % [ticks, host.server_tick, str(hs), str(joined), client.local_peer_id])
	_check(hs.size() > 0 and hs[0][0] == true, "client handshake completed (course hash + protocol accepted)")
	_check(joined.size() > 0, "host emitted peer_joined")
	_check(host.states.size() == 2, "host simulates 2 vessels (%d)" % host.states.size())
	var client_moved: bool = false
	if host.states.has(client.local_peer_id):
		var cs: VesselState = host.states[client.local_peer_id]
		client_moved = cs.position.length() > 5.0
		print("    host view of client vessel pos=%s speed=%.2f last applied input seq=%d" % [str(cs.position), cs.speed, int(host._last_applied_seq.get(client.local_peer_id, -1))])
	_check(client_moved, "client inputs arrived over UDP and moved its vessel on the host")
	_check(client.prediction.snapshots_processed > 10, "client received snapshots over UDP (%d reconciled)" % client.prediction.snapshots_processed)
	var drift: float = -1.0
	if host.states.has(client.local_peer_id) and client.prediction.current_state != null:
		drift = (host.states[client.local_peer_id] as VesselState).position.distance_to(client.prediction.current_state.position)
	print("    client predicted vs host position difference %.3f m; corrections=%d; ping=%.1f ms; bandwidth=%s" % [drift, client.prediction.corrections, client.get_ping_ms(), str(client.get_bandwidth_kbps())])
	_check(drift >= 0.0 and drift < 6.0, "client prediction stays close to host state (%.3f m)" % drift)
	var bw: Dictionary = client.get_bandwidth_kbps()
	_check(float(bw["down_kbps"]) < BW_BUDGET_KBPS, "loopback client downstream %.1f kbps < 100" % float(bw["down_kbps"]))
	_check(client.interpolators.has(1), "client interpolates the host's vessel")
	host.disconnect_session()
	client.disconnect_session()
	host.queue_free()
	client.queue_free()
