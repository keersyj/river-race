## Deterministic packet-queue network simulator for headless netcode tests (DEV_PLAN §2.2).
## Models Greg's hard "no lag" pass mark (150 ms RTT + 2% packet loss, < 100 kbps/player)
## without real sockets: packets are queued with one-way delay (rtt_ms / 2) plus seeded
## jitter, dropped with probability packet_loss, and (optionally) delivered in
## unreliable-ordered fashion (a packet that arrives after a newer one is discarded, as
## ENet's unreliable-ordered channel does).
##
## Usage (tick-driven):
##   var sim := NetSimulator.new()
##   sim.configure(150.0, 10.0, 0.02, 1234)
##   sim.send(client_id, server_id, bytes)
##   sim.advance(GameConfig.TICK_DT * 1000.0)
##   for p in sim.receive(server_id): ...
class_name NetSimulator
extends RefCounted

## Round-trip time in ms (one-way delay = rtt_ms / 2).
var rtt_ms: float = 0.0
## Maximum +/- random jitter added to each packet's one-way delay (ms).
var jitter_ms: float = 0.0
## Probability in [0, 1] that a packet is dropped (0.02 = 2%).
var packet_loss: float = 0.0
## Drop packets that arrive after a newer packet on the same (from -> to) link.
var ordered: bool = true
## Fixed per-packet overhead counted for bandwidth (UDP 8 + IPv4 20 + Ethernet 0 = 28 bytes).
var overhead_bytes_per_packet: int = 28
## Simulated clock in ms.
var now_ms: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _seed: int = 1
## Queued packets: {from, to, data, deliver_at, seq, size}
var _queue: Array[Dictionary] = []
var _next_seq: Dictionary = {}          # link key -> next seq
var _last_delivered_seq: Dictionary = {} # link key -> last delivered seq
var _sent_bytes: Dictionary = {}        # from peer -> total bytes (incl. overhead)
var _recv_bytes: Dictionary = {}        # to peer -> total bytes (incl. overhead)
var _sent_packets: Dictionary = {}
var _recv_packets: Dictionary = {}
var _dropped: int = 0
var _dropped_late: int = 0
var _delivered: int = 0
var _attempted: int = 0
## History for per-second rates: Array of {t, peer, bytes, dir}
var _events: Array[Dictionary] = []
var _start_ms: float = 0.0

func _init() -> void:
	_rng.seed = _seed

func configure(p_rtt_ms: float, p_jitter_ms: float, p_packet_loss: float, p_seed: int = 1) -> void:
	rtt_ms = maxf(p_rtt_ms, 0.0)
	jitter_ms = maxf(p_jitter_ms, 0.0)
	packet_loss = clampf(p_packet_loss, 0.0, 1.0)
	_seed = p_seed
	_rng.seed = p_seed
	reset_stats()

func reset_stats() -> void:
	_sent_bytes.clear()
	_recv_bytes.clear()
	_sent_packets.clear()
	_recv_packets.clear()
	_dropped = 0
	_dropped_late = 0
	_delivered = 0
	_attempted = 0
	_events.clear()
	_start_ms = now_ms

static func _link(from_peer: int, to_peer: int) -> int:
	return from_peer * 1000003 + to_peer

## Queues a packet. Returns false if the packet was lost.
func send(from_peer: int, to_peer: int, data: PackedByteArray) -> bool:
	_attempted += 1
	var size: int = data.size() + overhead_bytes_per_packet
	var link: int = _link(from_peer, to_peer)
	var seq: int = int(_next_seq.get(link, 0))
	_next_seq[link] = seq + 1
	if packet_loss > 0.0 and _rng.randf() < packet_loss:
		_dropped += 1
		return false
	var one_way: float = rtt_ms * 0.5
	if jitter_ms > 0.0:
		one_way += _rng.randf_range(-jitter_ms, jitter_ms)
	one_way = maxf(one_way, 0.0)
	_queue.append({
		"from": from_peer, "to": to_peer, "data": data,
		"deliver_at": now_ms + one_way, "seq": seq, "size": size,
	})
	_sent_bytes[from_peer] = int(_sent_bytes.get(from_peer, 0)) + size
	_sent_packets[from_peer] = int(_sent_packets.get(from_peer, 0)) + 1
	_events.append({"t": now_ms, "peer": from_peer, "bytes": size, "dir": "sent"})
	return true

## Advances the simulated clock.
func advance(dt_ms: float) -> void:
	now_ms += maxf(dt_ms, 0.0)

## Returns and removes all packets due for delivery to peer_id, in delivery order.
## Each element is {"from": int, "data": PackedByteArray}.
func receive(peer_id: int) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	var keep: Array[Dictionary] = []
	for p: Dictionary in _queue:
		if int(p["to"]) == peer_id and float(p["deliver_at"]) <= now_ms + 0.0001:
			due.append(p)
		else:
			keep.append(p)
	_queue = keep
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["deliver_at"]), float(b["deliver_at"])):
			return float(a["deliver_at"]) < float(b["deliver_at"])
		return int(a["seq"]) < int(b["seq"]))
	var out: Array[Dictionary] = []
	for p: Dictionary in due:
		var link: int = _link(int(p["from"]), peer_id)
		var seq: int = int(p["seq"])
		if ordered and _last_delivered_seq.has(link) and seq <= int(_last_delivered_seq[link]):
			_dropped_late += 1
			continue
		_last_delivered_seq[link] = seq
		_delivered += 1
		var size: int = int(p["size"])
		_recv_bytes[peer_id] = int(_recv_bytes.get(peer_id, 0)) + size
		_recv_packets[peer_id] = int(_recv_packets.get(peer_id, 0)) + 1
		_events.append({"t": now_ms, "peer": peer_id, "bytes": size, "dir": "recv"})
		out.append({"from": int(p["from"]), "data": p["data"]})
	return out

func pending_count() -> int:
	return _queue.size()

# ---------------------------------------------------------------- bandwidth

func total_sent_bytes(peer_id: int) -> int:
	return int(_sent_bytes.get(peer_id, 0))

func total_received_bytes(peer_id: int) -> int:
	return int(_recv_bytes.get(peer_id, 0))

func elapsed_seconds() -> float:
	return maxf((now_ms - _start_ms) / 1000.0, 0.0001)

## Average kbps sent by a peer since reset_stats().
func average_sent_kbps(peer_id: int) -> float:
	return float(total_sent_bytes(peer_id)) * 8.0 / 1000.0 / elapsed_seconds()

## Average kbps received by a peer since reset_stats().
func average_received_kbps(peer_id: int) -> float:
	return float(total_received_bytes(peer_id)) * 8.0 / 1000.0 / elapsed_seconds()

## Bytes in/out for a peer within the last window_ms (rolling per-second rate when 1000).
func _window_bytes(peer_id: int, dir: String, window_ms: float) -> int:
	var total: int = 0
	var from_t: float = now_ms - window_ms
	for e: Dictionary in _events:
		if int(e["peer"]) == peer_id and str(e["dir"]) == dir and float(e["t"]) > from_t:
			total += int(e["bytes"])
	return total

func sent_kbps_last_second(peer_id: int) -> float:
	return float(_window_bytes(peer_id, "sent", 1000.0)) * 8.0 / 1000.0

func received_kbps_last_second(peer_id: int) -> float:
	return float(_window_bytes(peer_id, "recv", 1000.0)) * 8.0 / 1000.0

## Peak rolling 1-second received kbps for a peer over the whole run.
func peak_received_kbps(peer_id: int) -> float:
	return _peak(peer_id, "recv")

func peak_sent_kbps(peer_id: int) -> float:
	return _peak(peer_id, "sent")

func _peak(peer_id: int, dir: String) -> float:
	var times: Array[float] = []
	var sizes: Array[int] = []
	for e: Dictionary in _events:
		if int(e["peer"]) == peer_id and str(e["dir"]) == dir:
			times.append(float(e["t"]))
			sizes.append(int(e["bytes"]))
	var peak: int = 0
	var j: int = 0
	var window: int = 0
	for i: int in range(times.size()):
		window += sizes[i]
		while times[j] <= times[i] - 1000.0:
			window -= sizes[j]
			j += 1
		peak = maxi(peak, window)
	return float(peak) * 8.0 / 1000.0

func dropped_count() -> int:
	return _dropped

func dropped_late_count() -> int:
	return _dropped_late

func delivered_count() -> int:
	return _delivered

func attempted_count() -> int:
	return _attempted

## Observed loss ratio (lost in transit / attempted); late ordered drops not counted.
func observed_loss_ratio() -> float:
	return float(_dropped) / float(maxi(_attempted, 1))
