## Authoritative simulation state of one vessel at one tick. Used for prediction,
## reconciliation, snapshots and remote interpolation.
## Wire format (little-endian, fixed 71 bytes):
##   u32 tick | u32 peer_id | 3xf32 position | 3xf32 velocity | f32 yaw | f32 yaw_rate |
##   f32 roll | f32 roll_rate | u8 flags (bit0 capsized) | f32 capsize_timer |
##   f32 invuln_timer | f32 progress_s | u8 section | u8 flags2 (bit0 finished) | f32 finish_time | f32 speed
## Race structure (Greg, 22 Dec 2026): point-to-point in 3 timed sections; section replaces laps.
class_name VesselState
extends RefCounted

const SERIALIZED_SIZE: int = 71
const _FLAG_CAPSIZED: int = 1
const _FLAG_FINISHED: int = 1

var tick: int = 0
var peer_id: int = 0
var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
## Heading in radians around +Y.
var yaw: float = 0.0
var yaw_rate: float = 0.0
## Balance / tilt angle in radians (capsizing uses this, SPEC §3.5).
var roll: float = 0.0
var roll_rate: float = 0.0
## True while capsized and climbing back on board; controls are locked until capsize_timer reaches 0.
var capsized: bool = false
## Seconds of climb-back recovery remaining.
var capsize_timer: float = 0.0
## Seconds of post-recovery invulnerability remaining.
var invuln_timer: float = 0.0
## Distance (m) along the river centreline.
var progress_s: float = 0.0
## Current timed section, 1..3 on point-to-point rivers (on loop courses: current lap).
var section: int = 1
## True once the vessel has crossed the finish line.
var finished: bool = false
## Race time in seconds when the vessel finished (0 until finished). Server-authoritative.
var finish_time: float = 0.0
## Scalar speed (m/s), cached for HUD / audio.
var speed: float = 0.0

func duplicate_state() -> VesselState:
	var s: VesselState = VesselState.new()
	s.tick = tick
	s.peer_id = peer_id
	s.position = position
	s.velocity = velocity
	s.yaw = yaw
	s.yaw_rate = yaw_rate
	s.roll = roll
	s.roll_rate = roll_rate
	s.capsized = capsized
	s.capsize_timer = capsize_timer
	s.invuln_timer = invuln_timer
	s.progress_s = progress_s
	s.section = section
	s.finished = finished
	s.finish_time = finish_time
	s.speed = speed
	return s

## Smooth interpolation between two states for remote vessels. Continuous values are lerped
## (angles along the shortest arc); discrete values (tick, peer_id, section, capsized, finished) switch at t >= 0.5,
## so a capsize appears at the snapshot where the server recorded it.
static func lerp_state(a: VesselState, b: VesselState, t: float) -> VesselState:
	var s: VesselState = VesselState.new()
	var pick_b: bool = t >= 0.5
	s.tick = b.tick if pick_b else a.tick
	s.peer_id = a.peer_id
	s.position = a.position.lerp(b.position, t)
	s.velocity = a.velocity.lerp(b.velocity, t)
	s.yaw = lerp_angle(a.yaw, b.yaw, t)
	s.yaw_rate = lerpf(a.yaw_rate, b.yaw_rate, t)
	s.roll = lerp_angle(a.roll, b.roll, t)
	s.roll_rate = lerpf(a.roll_rate, b.roll_rate, t)
	s.capsized = b.capsized if pick_b else a.capsized
	s.capsize_timer = lerpf(a.capsize_timer, b.capsize_timer, t)
	s.invuln_timer = lerpf(a.invuln_timer, b.invuln_timer, t)
	s.progress_s = lerpf(a.progress_s, b.progress_s, t)
	s.section = b.section if pick_b else a.section
	s.finished = b.finished if pick_b else a.finished
	s.finish_time = b.finish_time if b.finished else a.finish_time
	s.speed = lerpf(a.speed, b.speed, t)
	return s

func serialize() -> PackedByteArray:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u32(tick & 0xFFFFFFFF)
	buf.put_u32(peer_id & 0xFFFFFFFF)
	for v: float in [position.x, position.y, position.z, velocity.x, velocity.y, velocity.z]:
		buf.put_float(v)
	buf.put_float(yaw)
	buf.put_float(yaw_rate)
	buf.put_float(roll)
	buf.put_float(roll_rate)
	buf.put_u8(_FLAG_CAPSIZED if capsized else 0)
	buf.put_float(capsize_timer)
	buf.put_float(invuln_timer)
	buf.put_float(progress_s)
	buf.put_u8(clampi(section, 0, 255))
	buf.put_u8(_FLAG_FINISHED if finished else 0)
	buf.put_float(finish_time)
	buf.put_float(speed)
	return buf.data_array

static func deserialize(bytes: PackedByteArray) -> VesselState:
	var s: VesselState = VesselState.new()
	if bytes.size() < SERIALIZED_SIZE:
		push_error("VesselState.deserialize: expected %d bytes, got %d" % [SERIALIZED_SIZE, bytes.size()])
		return s
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = bytes
	s.tick = buf.get_u32()
	s.peer_id = buf.get_u32()
	s.position = Vector3(buf.get_float(), buf.get_float(), buf.get_float())
	s.velocity = Vector3(buf.get_float(), buf.get_float(), buf.get_float())
	s.yaw = buf.get_float()
	s.yaw_rate = buf.get_float()
	s.roll = buf.get_float()
	s.roll_rate = buf.get_float()
	s.capsized = (buf.get_u8() & _FLAG_CAPSIZED) != 0
	s.capsize_timer = buf.get_float()
	s.invuln_timer = buf.get_float()
	s.progress_s = buf.get_float()
	s.section = buf.get_u8()
	s.finished = (buf.get_u8() & _FLAG_FINISHED) != 0
	s.finish_time = buf.get_float()
	s.speed = buf.get_float()
	return s

## True if all fields match (floats within tol). Used by reconciliation and tests.
func equals_approx(other: VesselState, tol: float = 0.0001) -> bool:
	return tick == other.tick and peer_id == other.peer_id 		and position.distance_to(other.position) <= tol 		and velocity.distance_to(other.velocity) <= tol 		and absf(yaw - other.yaw) <= tol and absf(yaw_rate - other.yaw_rate) <= tol 		and absf(roll - other.roll) <= tol and absf(roll_rate - other.roll_rate) <= tol 		and capsized == other.capsized 		and absf(capsize_timer - other.capsize_timer) <= tol 		and absf(invuln_timer - other.invuln_timer) <= tol 		and absf(progress_s - other.progress_s) <= tol 		and section == other.section and finished == other.finished \
		and absf(finish_time - other.finish_time) <= tol and absf(speed - other.speed) <= tol
