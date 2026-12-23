## Authoritative LAN / Internet UDP race session built on Godot's ENetMultiplayerPeer.
##
## Host (peer 1) simulates every vessel at a fixed 60 Hz using a pluggable sim_step_fn
## (Workstream 3's VesselSimulation.step plugs in here), resolves pairwise boat-to-boat bumps
## with BumpResolver, and broadcasts 30 Hz compact binary VesselState snapshots on the
## unreliable-ordered channel. Clients send 60 Hz compact binary VesselInput packets (with
## the last GameConfig.INPUT_REDUNDANCY inputs repeated so single losses are covered), run
## local prediction + server reconciliation (PredictionBuffer) and render remote vessels
## through RemoteInterpolator. Joining clients exchange protocol version + course hash.
##
## Wire formats (little-endian):
##   HELLO    : u8 MSG_HELLO | u16 protocol | u32 course_hash
##   WELCOME  : u8 MSG_WELCOME | u16 protocol | u32 course_hash | u32 start_server_tick
##              | u8 count | count x (u32 peer_id | u8 stats_kind)
##   INPUT    : u8 MSG_INPUT | u8 count | count x 8-byte VesselInput (oldest .. newest)
##   SNAPSHOT : u8 MSG_SNAPSHOT | u32 server_tick | u32 ack_input_seq (0xFFFFFFFF = none)
##              | u8 count | count x 71-byte VesselState
class_name RaceNetSession
extends Node

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
## events: Array[BumpEvent] with one entry per involved vessel.
signal bump_occurred(tick: int, events: Array)
signal race_state_updated(server_tick: int)
signal handshake_completed(accepted: bool, reason: String)

enum Mode { OFFLINE, HOST, CLIENT }

const MSG_HELLO: int = 1
const MSG_WELCOME: int = 2
const MSG_REJECT: int = 3
const MSG_INPUT: int = 4
const MSG_SNAPSHOT: int = 5
const NO_ACK: int = 0xFFFFFFFF

const CHANNEL_RELIABLE: int = 0
const CHANNEL_STATE: int = 1
## Input ticks the client runs ahead of its estimated server tick, so inputs arrive before
## the server needs them (covers one-way delay + jitter up to ~150 ms RTT).
const DEFAULT_INPUT_LEAD_TICKS: int = 6
## If a client's input queue grows beyond this, the server consumes two inputs in one tick.
const MAX_INPUT_QUEUE: int = 12

var mode: Mode = Mode.OFFLINE
## Pluggable deterministic step: Callable(state: VesselState, input: VesselInput, tick: int) -> VesselState.
## Must not modify the state passed in. Defaults to a simple placeholder paddling model.
var sim_step_fn: Callable = Callable()
var post_step_fn: Callable = Callable()
var course_hash: int = GameConfig.COURSE_HASH_SEED
var input_lead_ticks: int = DEFAULT_INPUT_LEAD_TICKS
## When true, _physics_process drives the 60 Hz loop. Tests can set false and call step_tick().
var auto_tick: bool = true
## Local player input source: Callable(tick: int) -> VesselInput. Defaults to the input map.
var local_input_fn: Callable = Callable()

var server_tick: int = 0
var local_peer_id: int = 0
var handshake_ok: bool = false

## Authoritative states (host) keyed by peer_id.
var states: Dictionary = {}
var stats: Dictionary = {}
## Latest rendered states for every vessel as seen by this peer (local = predicted visual).
var render_states: Dictionary = {}

var prediction: PredictionBuffer = PredictionBuffer.new()
var interpolators: Dictionary = {}   # remote peer_id -> RemoteInterpolator

var _peer: ENetMultiplayerPeer = null
var _inputs: Dictionary = {}          # peer_id -> Array[VesselInput] queued in seq order (host)
var _last_input: Dictionary = {}      # peer_id -> VesselInput
var _last_applied_seq: Dictionary = {} # peer_id -> int
var _client_seq: int = -1
var _client_history: Array[VesselInput] = []
var _pending_clients: Dictionary = {}  # connected but not yet handshaken
var _connected_peers: Dictionary = {}  # all connected peer ids (ENetMultiplayerPeer has no get_peers)
var _bytes_sent_window: Array[Dictionary] = []
var _bytes_recv_window: Array[Dictionary] = []
var _bytes_sent_total: int = 0
var _bytes_recv_total: int = 0
var _time_ms: float = 0.0
var _welcomed_tick_estimate: int = 0
var _last_snapshot_local_time: float = 0.0
var _welcomed_local_time: float = 0.0
var _client_started: bool = false
var _first_local_snapshot: VesselState = null
var _last_ack_seq: int = -2
var _host_local_player: bool = true

func _ready() -> void:
	if not sim_step_fn.is_valid():
		sim_step_fn = Callable(RaceNetSession, "default_step")

# ------------------------------------------------------------------ connection

func host_lan(port: int = GameConfig.DEFAULT_PORT, max_peers: int = GameConfig.MAX_PLAYERS) -> Error:
	disconnect_session()
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_server(port, max_peers, 2)
	if err != OK:
		_peer = null
		return err
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_disconnected)
	mode = Mode.HOST
	local_peer_id = 1
	server_tick = 0
	handshake_ok = true
	if not sim_step_fn.is_valid():
		sim_step_fn = Callable(RaceNetSession, "default_step")
	if _host_local_player:
		add_vessel(1, VesselStats.log_flume(), Vector3.ZERO)
	return OK

func join_lan(ip: String, port: int = GameConfig.DEFAULT_PORT) -> Error:
	disconnect_session()
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_client(ip, port, 2)
	if err != OK:
		_peer = null
		return err
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_disconnected)
	mode = Mode.CLIENT
	handshake_ok = false
	_client_started = false
	if not sim_step_fn.is_valid():
		sim_step_fn = Callable(RaceNetSession, "default_step")
	return OK

func disconnect_session() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	mode = Mode.OFFLINE
	states.clear()
	stats.clear()
	render_states.clear()
	interpolators.clear()
	_inputs.clear()
	_last_input.clear()
	_last_applied_seq.clear()
	_pending_clients.clear()
	_connected_peers.clear()
	_client_history.clear()
	_client_seq = -1
	handshake_ok = false
	local_peer_id = 0

func connected_peer_ids() -> Array:
	return _connected_peers.keys()

func is_host() -> bool:
	return mode == Mode.HOST

func get_peer_ids() -> Array:
	return states.keys()

## Host: registers a vessel for a peer.
func add_vessel(peer_id: int, vessel_stats: VesselStats, start_pos: Vector3) -> void:
	var s: VesselState = VesselState.new()
	s.peer_id = peer_id
	s.position = start_pos
	s.tick = server_tick
	states[peer_id] = s
	stats[peer_id] = vessel_stats
	_inputs[peer_id] = []
	_last_applied_seq[peer_id] = -1

func _on_peer_connected(id: int) -> void:
	_connected_peers[id] = true
	if mode == Mode.CLIENT and id == 1:
		local_peer_id = _peer.get_unique_id()
		var buf: StreamPeerBuffer = _buf()
		buf.put_u8(MSG_HELLO)
		buf.put_u16(GameConfig.PROTOCOL_VERSION)
		buf.put_u32(course_hash & 0xFFFFFFFF)
		_send_to(1, buf.data_array, true)
	elif mode == Mode.HOST:
		_pending_clients[id] = true

func _on_peer_disconnected(id: int) -> void:
	_pending_clients.erase(id)
	_connected_peers.erase(id)
	if mode == Mode.HOST:
		states.erase(id)
		stats.erase(id)
		_inputs.erase(id)
	interpolators.erase(id)
	render_states.erase(id)
	peer_left.emit(id)

# ------------------------------------------------------------------ main loop

func _physics_process(_delta: float) -> void:
	if auto_tick and mode != Mode.OFFLINE:
		step_tick()

## Advances networking + simulation by one 60 Hz tick.
func step_tick() -> void:
	if _peer == null:
		return
	_time_ms += GameConfig.TICK_DT * 1000.0
	_poll()
	match mode:
		Mode.HOST:
			_host_tick()
		Mode.CLIENT:
			if handshake_ok:
				_client_tick()
	_poll()

func _poll() -> void:
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	while _peer.get_available_packet_count() > 0:
		var from: int = _peer.get_packet_peer()
		var data: PackedByteArray = _peer.get_packet()
		_bytes_recv_total += data.size() + 28
		_bytes_recv_window.append({"t": _time_ms, "b": data.size() + 28})
		_handle(from, data)

static func _buf() -> StreamPeerBuffer:
	var b: StreamPeerBuffer = StreamPeerBuffer.new()
	b.big_endian = false
	return b

func _send_to(target: int, data: PackedByteArray, reliable: bool) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(target)
	_peer.transfer_channel = CHANNEL_RELIABLE if reliable else CHANNEL_STATE
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(data)
	_bytes_sent_total += data.size() + 28
	_bytes_sent_window.append({"t": _time_ms, "b": data.size() + 28})

# ------------------------------------------------------------------ host

func _host_tick() -> void:
	var ids: Array = states.keys()
	ids.sort()
	# 1. Gather inputs: host player reads locally; remote peers from their queues.
	var used: Dictionary = {}
	for id: int in ids:
		if id == local_peer_id:
			var li: VesselInput = _sample_local_input(server_tick)
			li = PredictionBuffer.quantize(li)
			used[id] = li
			_last_applied_seq[id] = server_tick
		else:
			used[id] = _consume_input(id)
	# 2. Step all vessels.
	for id: int in ids:
		var st: VesselState = states[id]
		var nx: VesselState = sim_step_fn.call(st.duplicate_state(), used[id], server_tick)
		if nx == null:
			nx = st.duplicate_state()
			nx.tick = server_tick + 1
		nx.peer_id = id
		states[id] = nx
	# 2b. World power-ups / hooks / anchors (server authoritative).
	if post_step_fn.is_valid():
		post_step_fn.call(states, used, server_tick + 1)
	# 3. Pairwise bumps (server authoritative).
	_resolve_bumps(server_tick + 1)
	server_tick += 1
	# 4. Snapshots at 30 Hz.
	if server_tick % GameConfig.SNAPSHOT_INTERVAL_TICKS == 0:
		_broadcast_snapshots()
	if local_peer_id == 1 and states.has(1):
		render_states[1] = (states[1] as VesselState).duplicate_state()
	for id: int in ids:
		if id != 1:
			render_states[id] = (states[id] as VesselState).duplicate_state()
	race_state_updated.emit(server_tick)

func _consume_input(id: int) -> VesselInput:
	var q: Array = _inputs.get(id, [])
	var inp: VesselInput
	if q.is_empty():
		var last: VesselInput = _last_input.get(id, null)
		if last == null:
			inp = VesselInput.create(server_tick, 0.0, 0.0, 0.0, false)
		else:
			inp = last.duplicate_input()
			inp.hop_pressed = false
			inp.use_item_pressed = false
			inp.backflip_pressed = false
		return inp
	if q.size() > MAX_INPUT_QUEUE:
		q.pop_front()
	inp = q.pop_front()
	_last_input[id] = inp
	_last_applied_seq[id] = inp.tick
	_inputs[id] = q
	return inp

func _resolve_bumps(tick: int) -> void:
	var ids: Array = states.keys()
	ids.sort()
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			var a: int = ids[i]
			var b: int = ids[j]
			if not BumpResolver.are_touching(states[a], stats[a], states[b], stats[b]):
				continue
			var ev: Array[BumpEvent] = BumpResolver.resolve(states[a], stats[a], states[b], stats[b], tick)
			BumpResolver.apply(states[a], ev[0])
			BumpResolver.apply(states[b], ev[1])
			bump_occurred.emit(tick, ev)

func _snapshot_bytes(for_peer: int) -> PackedByteArray:
	var buf: StreamPeerBuffer = _buf()
	buf.put_u8(MSG_SNAPSHOT)
	buf.put_u32(server_tick & 0xFFFFFFFF)
	buf.put_u32(int(_last_applied_seq.get(for_peer, -1)) & 0xFFFFFFFF if int(_last_applied_seq.get(for_peer, -1)) >= 0 else NO_ACK)
	var ids: Array = states.keys()
	ids.sort()
	buf.put_u8(ids.size())
	for id: int in ids:
		buf.put_data((states[id] as VesselState).serialize())
	return buf.data_array

func _broadcast_snapshots() -> void:
	if _peer == null:
		return
	for pid: int in connected_peer_ids():
		if _pending_clients.has(pid):
			continue
		_send_to(pid, _snapshot_bytes(pid), false)

# ------------------------------------------------------------------ client

func _sample_local_input(tick: int) -> VesselInput:
	if local_input_fn.is_valid():
		var r: Variant = local_input_fn.call(tick)
		if r is VesselInput:
			return r
	return VesselInput.from_input_map(tick)

func _estimated_server_tick() -> int:
	var elapsed_ticks: int = int(floor((_time_ms - _last_snapshot_local_time) / (GameConfig.TICK_DT * 1000.0) + 0.001))
	return _welcomed_tick_estimate + elapsed_ticks

func _client_tick() -> void:
	if not _client_started:
		# Wait for the first authoritative snapshot of our vessel, then start predicting from it.
		var init: VesselState = _first_local_snapshot
		if init == null:
			return
		_client_started = true
		_client_seq = -1
		init = init.duplicate_state()
		prediction.reset(init)
	# Input for the next sequence number, stamped with the sequence.
	_client_seq += 1
	var inp: VesselInput = PredictionBuffer.quantize(_sample_local_input(_client_seq))
	inp.tick = _client_seq
	prediction.predict(inp, sim_step_fn)
	_client_history.append(inp)
	while _client_history.size() > GameConfig.INPUT_REDUNDANCY + 1:
		_client_history.pop_front()
	var buf: StreamPeerBuffer = _buf()
	buf.put_u8(MSG_INPUT)
	buf.put_u8(_client_history.size())
	for h: VesselInput in _client_history:
		buf.put_data(h.serialize())
	_send_to(1, buf.data_array, false)
	prediction.decay_visual(GameConfig.TICK_DT)
	render_states[local_peer_id] = prediction.get_visual_state()
	for rid: int in interpolators.keys():
		var rs: VesselState = (interpolators[rid] as RemoteInterpolator).advance(1.0)
		if rs != null:
			render_states[rid] = rs
	race_state_updated.emit(prediction.current_tick)

# ------------------------------------------------------------------ messages

func _handle(from: int, data: PackedByteArray) -> void:
	if data.is_empty():
		return
	var buf: StreamPeerBuffer = _buf()
	buf.data_array = data
	var type: int = buf.get_u8()
	match type:
		MSG_HELLO:
			if mode != Mode.HOST:
				return
			var proto: int = buf.get_u16()
			var ch: int = buf.get_u32()
			if proto != GameConfig.PROTOCOL_VERSION or ch != (course_hash & 0xFFFFFFFF):
				var rej: StreamPeerBuffer = _buf()
				rej.put_u8(MSG_REJECT)
				_send_to(from, rej.data_array, true)
				return
			_pending_clients.erase(from)
			if not states.has(from):
				add_vessel(from, VesselStats.log_flume(), Vector3(float(states.size()) * 5.0, 0.0, 0.0))
			var w: StreamPeerBuffer = _buf()
			w.put_u8(MSG_WELCOME)
			w.put_u16(GameConfig.PROTOCOL_VERSION)
			w.put_u32(course_hash & 0xFFFFFFFF)
			w.put_u32(server_tick & 0xFFFFFFFF)
			var ids: Array = states.keys()
			ids.sort()
			w.put_u8(ids.size())
			for id: int in ids:
				w.put_u32(id)
				w.put_u8(0)
			_send_to(from, w.data_array, true)
			peer_joined.emit(from)
		MSG_WELCOME:
			if mode != Mode.CLIENT:
				return
			buf.get_u16()
			var ch2: int = buf.get_u32()
			_welcomed_tick_estimate = buf.get_u32()
			_last_snapshot_local_time = _time_ms
			var count: int = buf.get_u8()
			for i: int in range(count):
				var id: int = buf.get_u32()
				buf.get_u8()
				var s: VesselState = VesselState.new()
				s.peer_id = id
				s.position = Vector3(float(i) * 5.0, 0.0, 0.0)
				states[id] = s
				stats[id] = VesselStats.log_flume()
				if id != local_peer_id:
					interpolators[id] = RemoteInterpolator.new()
			handshake_ok = ch2 == (course_hash & 0xFFFFFFFF)
			handshake_completed.emit(handshake_ok, "ok" if handshake_ok else "course hash mismatch")
			peer_joined.emit(1)
		MSG_REJECT:
			handshake_ok = false
			handshake_completed.emit(false, "rejected by host (protocol or course hash mismatch)")
		MSG_INPUT:
			if mode != Mode.HOST:
				return
			var n: int = buf.get_u8()
			var q: Array = _inputs.get(from, [])
			var last_seq: int = int(_last_applied_seq.get(from, -1))
			var queued_max: int = last_seq
			for e: VesselInput in q:
				queued_max = maxi(queued_max, e.tick)
			for i: int in range(n):
				var bytes: PackedByteArray = buf.get_data(VesselInput.SERIALIZED_SIZE)[1]
				var inp: VesselInput = VesselInput.deserialize(bytes)
				if inp.tick <= queued_max:
					continue
				q.append(inp)
				queued_max = inp.tick
			_inputs[from] = q
		MSG_SNAPSHOT:
			if mode != Mode.CLIENT:
				return
			var st: int = buf.get_u32()
			var ack: int = buf.get_u32()
			var cnt: int = buf.get_u8()
			if st >= _welcomed_tick_estimate:
				_welcomed_tick_estimate = st
				_last_snapshot_local_time = _time_ms
			for i: int in range(cnt):
				var bytes: PackedByteArray = buf.get_data(VesselState.SERIALIZED_SIZE)[1]
				var s: VesselState = VesselState.deserialize(bytes)
				states[s.peer_id] = s
				if s.peer_id == local_peer_id:
					if not _client_started:
						_first_local_snapshot = s.duplicate_state()
					else:
						var ack_seq: int = -1 if ack == NO_ACK else ack
						if ack_seq > _last_ack_seq:
							_last_ack_seq = ack_seq
							prediction.reconcile_after_input(s, ack_seq, sim_step_fn)
						elif ack_seq == _last_ack_seq and ack_seq >= 0:
							# Same input re-applied by the server (queue ran dry): compare against
							# our current prediction only if it is newer.
							pass
				else:
					if not interpolators.has(s.peer_id):
						interpolators[s.peer_id] = RemoteInterpolator.new()
						peer_joined.emit(s.peer_id)
					(interpolators[s.peer_id] as RemoteInterpolator).push_snapshot(s)

# ------------------------------------------------------------------ stats

func get_ping_ms() -> float:
	if _peer == null:
		return 0.0
	if mode == Mode.CLIENT:
		var p: ENetPacketPeer = _peer.get_peer(1)
		return p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if p != null else 0.0
	var total: float = 0.0
	var n: int = 0
	for pid: int in connected_peer_ids():
		var pp: ENetPacketPeer = _peer.get_peer(pid)
		if pp != null:
			total += pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
			n += 1
	return total / float(n) if n > 0 else 0.0

func _window_sum(arr: Array[Dictionary]) -> int:
	var t: int = 0
	for e: Dictionary in arr:
		if float(e["t"]) > _time_ms - 1000.0:
			t += int(e["b"])
	while not arr.is_empty() and float(arr[0]["t"]) <= _time_ms - 2000.0:
		arr.pop_front()
	return t

## Returns {"up_kbps": float, "down_kbps": float} over the last second (incl. UDP/IP overhead).
func get_bandwidth_kbps() -> Dictionary:
	return {
		"up_kbps": float(_window_sum(_bytes_sent_window)) * 8.0 / 1000.0,
		"down_kbps": float(_window_sum(_bytes_recv_window)) * 8.0 / 1000.0,
	}

func get_total_bytes() -> Dictionary:
	return {"sent": _bytes_sent_total, "received": _bytes_recv_total}

## Placeholder deterministic paddling model used until Workstream 3's VesselSimulation is
## plugged in via sim_step_fn. Uses river flow only if a flow field is supplied elsewhere.
static func default_step(state: VesselState, input: VesselInput, _tick: int) -> VesselState:
	var s: VesselState = state.duplicate_state()
	var dt: float = GameConfig.TICK_DT
	var stats_default: VesselStats = VesselStats.log_flume()
	s.yaw_rate = move_toward(s.yaw_rate, -input.steer * stats_default.turn_rate, 6.0 * dt)
	s.yaw = wrapf(s.yaw + s.yaw_rate * dt, -PI, PI)
	var fwd: Vector3 = Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
	var v: Vector3 = s.velocity
	var target: float = maxf(input.throttle, 0.0) * stats_default.top_speed + 2.0
	var along: float = v.dot(fwd)
	along = move_toward(along, target, stats_default.acceleration * dt * (1.5 if input.throttle >= 0.0 else 3.0))
	var lateral: Vector3 = v - fwd * v.dot(fwd)
	lateral.y = 0.0
	lateral *= exp(-3.0 * dt)
	s.velocity = fwd * along + lateral
	s.velocity.y = 0.0
	s.position += s.velocity * dt
	s.roll_rate += (-input.steer * 0.8 - s.roll * 6.0 - s.roll_rate * 3.0) * dt
	s.roll += s.roll_rate * dt
	s.speed = Vector3(s.velocity.x, 0.0, s.velocity.z).length()
	s.progress_s += s.velocity.dot(Vector3.FORWARD) * -dt
	return s
