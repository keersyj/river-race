## Keersy River Race — Sprint 0 Full-Stack Integration Test.
## Exercises: ThamesRiverFlowField + RiverWakeField + VesselRoster + VesselSimulation
## + BumpResolver + RaceNetSession (loopback + 150 ms RTT / 2% packet loss)
## + Main Menu scene + Thames Race scene (Solo & 2P Split-Screen).
## Run: godot --headless --path . --script res://tests/integration_test.gd
extends SceneTree

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % label)
	else:
		_failed += 1
		printerr("  FAIL  %s" % label)

var _ran: bool = false

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("== Keersy River Race: full-stack integration test ==")
	_test_merged_physics_and_bumps()
	_test_netcode_150ms_real_sim()
	_test_lan_loopback_real_sim()
	_test_scenes_load_and_step()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true

func _start_yaw(river: ThamesRiverFlowField, s: float) -> float:
	var t: Vector3 = river.tangent_at_s(s)
	return atan2(-t.x, -t.z)

# 1. Real Thames + RiverWakeField + all 3 vessels + BumpResolver
func _test_merged_physics_and_bumps() -> void:
	print("[Merged physics: Thames + Wakes + 3 Vessels + Bumps]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var wakes: RiverWakeField = RiverWakeField.new()

	var yaw0: float = _start_yaw(river, 15.0)
	var ids: Array[String] = VesselRoster.STARTER_IDS
	var states: Dictionary = {}
	var stats: Dictionary = {}
	var lats: Array[float] = [-0.25, 0.0, 0.25]
	for i: int in range(ids.size()):
		var pid: int = i + 1
		var vid: String = ids[i]
		stats[pid] = VesselRoster.get_stats(vid)
		states[pid] = VesselSimulation.make_initial_state(pid, river.point_at(15.0, lats[i]), yaw0, river)

	# Run 3 seconds (180 ticks) downstream
	for tick: int in range(180):
		for pid: int in [1, 2, 3]:
			var st: VesselState = states[pid]
			var v_stats: VesselStats = stats[pid]
			var inp: VesselInput = VesselInput.create(tick, 1.0, 0.0, 0.0, false)
			var nxt: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes, course, GameConfig.TICK_DT)
			states[pid] = nxt
			wakes.record(nxt, v_stats)
		wakes.prune(tick + 1)

	var s_log: VesselState = states[1]
	var s_duck: VesselState = states[2]
	var s_kayak: VesselState = states[3]
	_check(s_log.progress_s > 35.0, "Log Flume advances downstream on Thames (%.1f m)" % s_log.progress_s)
	_check(s_duck.progress_s > 35.0, "Rubber Duck advances downstream on Thames (%.1f m)" % s_duck.progress_s)
	_check(s_kayak.progress_s > s_duck.progress_s, "Kayak outpaces Rubber Duck in straight-line speed (%.1f vs %.1f m)" % [s_kayak.progress_s, s_duck.progress_s])
	_check(wakes.get_node_count() > 0, "RiverWakeField populated with live boat wakes (%d nodes)" % wakes.get_node_count())

	# Side-by-side bump between heavy Log Flume (mass 450) and light Kayak (mass 150)
	var pos_a: Vector3 = river.point_at(100.0, -0.05)
	var pos_b: Vector3 = pos_a + VesselSimulation.right_of(yaw0) * 2.2
	var a: VesselState = VesselSimulation.make_initial_state(1, pos_a, yaw0, river)
	var b: VesselState = VesselSimulation.make_initial_state(3, pos_b, yaw0, river)
	a.velocity = VesselSimulation.right_of(yaw0) * 6.0
	b.velocity = Vector3.ZERO
	var evs: Array[BumpEvent] = BumpResolver.resolve(a, stats[1], b, stats[3], 200)
	_check(evs.size() == 2, "BumpResolver emits 2 events for Log Flume vs Kayak bump")
	for ev: BumpEvent in evs:
		if ev.peer_id == 1:
			BumpResolver.apply(a, ev)
		else:
			BumpResolver.apply(b, ev)
	_check(b.velocity.length() > a.velocity.length() * 0.5, "Lighter Kayak takes stronger knockback from heavier Log Flume")
	_check(absf(b.roll_rate) > absf(a.roll_rate), "Lower-stability Kayak takes stronger roll nudge than Log Flume")

# 2. Full-stack 150 ms RTT + 2% packet loss with REAL Thames + VesselSimulation
func _test_netcode_150ms_real_sim() -> void:
	print("[Netcode 150 ms RTT + 2% loss with real Thames + VesselSimulation]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var wakes_srv: RiverWakeField = RiverWakeField.new()
	var wakes_cli: RiverWakeField = RiverWakeField.new()
	var v_stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)

	var srv_step: Callable = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		var nx: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes_srv, course, GameConfig.TICK_DT)
		wakes_srv.record(nx, v_stats)
		return nx
	var cli_step: Callable = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		var nx: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes_cli, course, GameConfig.TICK_DT)
		wakes_cli.record(nx, v_stats)
		return nx

	var sim: NetSimulator = NetSimulator.new()
	sim.configure(float(GameConfig.PASS_MARK_RTT_MS), 8.0, GameConfig.PASS_MARK_PACKET_LOSS, 4242)

	var yaw0: float = _start_yaw(river, 20.0)
	var srv_state: VesselState = VesselSimulation.make_initial_state(2, river.point_at(20.0, 0.0), yaw0, river)
	var pred: PredictionBuffer = PredictionBuffer.new()
	pred.reset(srv_state)

	var cli_hist: Array[VesselInput] = []
	var srv_queue: Array[VesselInput] = []
	var last_srv_seq: int = -1
	var last_cli_ack: int = -1
	var max_err: float = 0.0

	const TICKS: int = 300 # 5 seconds at 60 Hz
	for tick: int in range(TICKS):
		# Client generates input with steering weaves
		var steer: float = 0.35 * sin(float(tick) * 0.08)
		var inp: VesselInput = VesselInput.create(tick, 0.95, steer, 0.0, (tick % 90) < 15)
		var q_inp: VesselInput = PredictionBuffer.quantize(inp)
		pred.predict(q_inp, cli_step)
		cli_hist.append(q_inp)
		if cli_hist.size() > GameConfig.INPUT_REDUNDANCY:
			cli_hist.pop_front()

		# Send redundant input packet to server
		var ib: StreamPeerBuffer = StreamPeerBuffer.new()
		ib.big_endian = false
		ib.put_u8(cli_hist.size())
		for hi: VesselInput in cli_hist:
			ib.put_data(hi.serialize())
		sim.send(2, 1, ib.data_array)

		# Advance network 1 tick
		sim.advance(GameConfig.TICK_DT * 1000.0)

		# Server receives inputs
		for pkt: Dictionary in sim.receive(1):
			var rb: StreamPeerBuffer = StreamPeerBuffer.new()
			rb.big_endian = false
			rb.data_array = pkt["data"]
			var cnt: int = rb.get_u8()
			var max_q: int = last_srv_seq
			for qe: VesselInput in srv_queue:
				max_q = maxi(max_q, qe.tick)
			for _k: int in range(cnt):
				var bytes: PackedByteArray = rb.get_data(VesselInput.SERIALIZED_SIZE)[1]
				var di: VesselInput = VesselInput.deserialize(bytes)
				if di.tick > max_q:
					srv_queue.append(di)
					max_q = di.tick

		# Server steps 1 tick
		var use_inp: VesselInput = VesselInput.create(tick, 0.0, 0.0, 0.0, false)
		if not srv_queue.is_empty():
			use_inp = srv_queue.pop_front()
			last_srv_seq = use_inp.tick
		srv_state = srv_step.call(srv_state.duplicate_state(), use_inp, tick)
		wakes_srv.prune(tick + 1)

		# Server broadcasts 30 Hz snapshot
		if tick % GameConfig.SNAPSHOT_INTERVAL_TICKS == 0:
			var sb: StreamPeerBuffer = StreamPeerBuffer.new()
			sb.big_endian = false
			sb.put_u32(last_srv_seq if last_srv_seq >= 0 else RaceNetSession.NO_ACK)
			sb.put_data(srv_state.serialize())
			sim.send(1, 2, sb.data_array)

		# Client receives snapshots and reconciles
		for pkt2: Dictionary in sim.receive(2):
			var rb2: StreamPeerBuffer = StreamPeerBuffer.new()
			rb2.big_endian = false
			rb2.data_array = pkt2["data"]
			var ack_u32: int = rb2.get_u32()
			var s_bytes: PackedByteArray = rb2.get_data(VesselState.SERIALIZED_SIZE)[1]
			var auth: VesselState = VesselState.deserialize(s_bytes)
			if ack_u32 != RaceNetSession.NO_ACK and int(ack_u32) > last_cli_ack:
				last_cli_ack = int(ack_u32)
				var err_m: float = pred.reconcile_after_input(auth, last_cli_ack, cli_step)
				max_err = maxf(max_err, err_m)

	_check(srv_state.progress_s > 60.0, "Server vessel raced downstream on real Thames (%.1f m)" % srv_state.progress_s)
	_check(max_err < 0.75, "Reconciliation max correction < 0.75 m at 150 ms RTT + 2%% loss (%.3f m)" % max_err)
	var kbps: float = sim.average_sent_kbps(1) + sim.average_sent_kbps(2)
	_check(kbps < 100.0, "Total bandwidth < 100 kbps/player (%.1f kbps)" % kbps)

# 3. Real RaceNetSession ENet UDP loopback with ThamesRiverFlowField + VesselSimulation
func _test_lan_loopback_real_sim() -> void:
	print("[RaceNetSession ENet UDP loopback with real Thames]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var wakes_h: RiverWakeField = RiverWakeField.new()
	var wakes_c: RiverWakeField = RiverWakeField.new()

	var host: RaceNetSession = RaceNetSession.new()
	host.auto_tick = false
	host.course_hash = river.course_hash()
	host.sim_step_fn = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		var vs: VesselStats = host.stats.get(st.peer_id, VesselRoster.get_stats(VesselRoster.LOG_FLUME))
		return VesselSimulation.step(st, inp, vs, river, wakes_h, course, GameConfig.TICK_DT)
	host.local_input_fn = func(t: int) -> VesselInput:
		return VesselInput.create(t, 1.0, 0.0, 0.0, false)
	root.add_child(host)

	var client: RaceNetSession = RaceNetSession.new()
	client.auto_tick = false
	client.course_hash = river.course_hash()
	client.sim_step_fn = func(st: VesselState, inp: VesselInput, _t: int) -> VesselState:
		var vs: VesselStats = client.stats.get(st.peer_id, VesselRoster.get_stats(VesselRoster.LOG_FLUME))
		return VesselSimulation.step(st, inp, vs, river, wakes_c, course, GameConfig.TICK_DT)
	client.local_input_fn = func(t: int) -> VesselInput:
		return VesselInput.create(t, 0.9, 0.0, 0.0, false)
	root.add_child(client)

	var port: int = 24599
	_check(host.host_lan(port) == OK, "Host bound LAN UDP port %d" % port)
	var yaw0: float = _start_yaw(river, 12.0)
	host.add_vessel(1, VesselRoster.get_stats(VesselRoster.LOG_FLUME), river.point_at(12.0, 0.0))
	host.states[1] = VesselSimulation.make_initial_state(1, river.point_at(12.0, 0.0), yaw0, river)

	_check(client.join_lan("127.0.0.1", port) == OK, "Client started LAN join to 127.0.0.1:%d" % port)

	# Pump handshake & 60 ticks of live loopback
	for _i: int in range(100):
		host.step_tick()
		client.step_tick()
		OS.delay_msec(4)

	_check(client.handshake_ok, "Client completed protocol + Thames course_hash handshake")
	_check(host.states.size() == 2, "Host simulating both host and client vessels (%d)" % host.states.size())
	_check(client.render_states.has(1), "Client interpolating host vessel")

	client.disconnect_session()
	host.disconnect_session()
	client.queue_free()
	host.queue_free()

# 4. Scene load & step tests (Main Menu + Thames Race Solo & Split-Screen)
func _test_scenes_load_and_step() -> void:
	print("[Scenes: main_menu.tscn + thames_race.tscn (Solo & Split-Screen)]")
	var menu_packed: PackedScene = load("res://scenes/main_menu.tscn")
	_check(menu_packed != null, "scenes/main_menu.tscn loads")
	var menu_inst: Control = menu_packed.instantiate()
	root.add_child(menu_inst)
	_check(menu_inst != null and menu_inst.get_child_count() > 0, "MainMenu builds UI tree cleanly")
	root.remove_child(menu_inst)
	menu_inst.free()

	# Solo mode
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	var race_packed: PackedScene = load("res://scenes/thames_race.tscn")
	_check(race_packed != null, "scenes/thames_race.tscn loads")
	var race_solo: ThamesRace = race_packed.instantiate()
	race_solo.autopilot_p1 = true
	root.add_child(race_solo)
	for _t: int in range(120):
		race_solo.step_simulation_tick()
	_check(race_solo.states.size() == 3, "Solo mode spawns 3 vessels (P1 + 2 AI bots)")
	_check(race_solo.visuals.size() == 3, "Solo mode spawns 3 VesselVisuals")
	_check((race_solo.states[1] as VesselState).progress_s > 20.0, "Solo P1 advances downstream (%.1f m)" % (race_solo.states[1] as VesselState).progress_s)
	root.remove_child(race_solo)
	race_solo.free()

	# 2-Player Split-Screen mode
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	RaceLaunchConfig.p1_vessel_id = VesselRoster.KAYAK
	RaceLaunchConfig.p2_vessel_id = VesselRoster.RUBBER_DUCK
	var race_split: ThamesRace = race_packed.instantiate()
	root.add_child(race_split)
	for _t2: int in range(30):
		race_split.step_simulation_tick()
	_check(race_split.states.size() == 3, "Split-screen spawns P1 + P2 + AI bot")
	_check(race_split._vp1 != null and race_split._vp2 != null, "Split-screen creates top/bottom SubViewports")
	_check(race_split._cam_p1 != null and race_split._cam_p2 != null, "Split-screen creates P1 and P2 chase cameras")
	root.remove_child(race_split)
	race_split.free()
