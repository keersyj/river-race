## Keersy River Race: concrete gameplay wake field (Workstream 1, src/river/).
##
## Greg, 22 Dec 2026: wakes are REAL gameplay. Riding aligned along a rival's wake gives a
## surf_boost; crossing a rival's wake sideways applies a roll_nudge toward capsizing.
##
## Geometry: each recorded tick leaves a wake node behind the vessel's stern. Behind the vessel
## the wake spreads into a V: two crest arms at +/-KELVIN_HALF_ANGLE from the track, plus a
## weaker turbulent centre trail. Arm separation grows with distance behind the node.
##
## Determinism: a wake is fully defined by the tick-stamped position / heading / speed history
## recorded through record(). No frame time, particles, shaders or randomness are used.
## Recording is idempotent per (peer, tick), and pruning only drops nodes older than
## WAKE_LIFETIME_SEC, so server and clients evaluate identical wakes at the same tick.
class_name RiverWakeField
extends WakeField

## Half-angle of the V-wake arms (Kelvin wake ~19.47 degrees).
const KELVIN_HALF_ANGLE: float = 0.3398
## Distance behind the stern where the wake starts (m).
const WAKE_START_BEHIND: float = 1.0
## Maximum distance behind a node at which its wake is evaluated (m).
const WAKE_MAX_BEHIND: float = 45.0
## Half-width of a wake arm crest (m).
const ARM_HALF_WIDTH: float = 0.9
## Half-width of the weaker centre trail (m), growing slightly with distance behind.
const CENTRE_HALF_WIDTH: float = 1.1
## Strength of the centre trail relative to the arms.
const CENTRE_STRENGTH: float = 0.45
## Speed (m/s) below which a vessel leaves no meaningful wake.
const MIN_WAKE_SPEED: float = 1.5
## Speed (m/s) at which a vessel's wake reaches full strength.
const FULL_WAKE_SPEED: float = 9.0

## peer_id -> Array of node dictionaries {tick, pos, yaw, speed, strength}, sorted by tick.
var _nodes: Dictionary = {}
## Highest tick recorded so far.
var _latest_tick: int = 0

static func lifetime_ticks() -> int:
	return int(round(WAKE_LIFETIME_SEC * float(GameConfig.TICK_RATE)))

func record(state: VesselState, stats: VesselStats) -> void:
	if state == null:
		return
	var peer: int = state.peer_id
	var speed: float = state.speed
	if speed <= 0.0:
		speed = Vector2(state.velocity.x, state.velocity.z).length()
	# Bigger, faster hulls throw a stronger wake.
	var mass_factor: float = 1.0
	if stats != null:
		mass_factor = clampf(0.75 + 0.25 * stats.mass / 3.0, 0.75, 1.25)
	var speed_factor: float = clampf((speed - MIN_WAKE_SPEED) / (FULL_WAKE_SPEED - MIN_WAKE_SPEED), 0.0, 1.0)
	var strength: float = speed_factor * mass_factor
	if state.capsized:
		strength = 0.0
	var fwd: Vector3 = heading_vector(state.yaw)
	var stern_offset: float = 1.5
	if stats != null:
		stern_offset = maxf(stats.collision_radius, 0.5)
	var node: Dictionary = {
		"tick": state.tick,
		"pos": Vector3(state.position.x - fwd.x * stern_offset, 0.0, state.position.z - fwd.z * stern_offset),
		"yaw": state.yaw,
		"speed": speed,
		"strength": strength,
	}
	if not _nodes.has(peer):
		_nodes[peer] = []
	var arr: Array = _nodes[peer]
	# Keep sorted by tick; replace a duplicate (peer, tick).
	if arr.is_empty() or int(arr[arr.size() - 1]["tick"]) < state.tick:
		arr.append(node)
	else:
		var idx: int = arr.size() - 1
		while idx >= 0 and int(arr[idx]["tick"]) > state.tick:
			idx -= 1
		if idx >= 0 and int(arr[idx]["tick"]) == state.tick:
			arr[idx] = node
		else:
			arr.insert(idx + 1, node)
	_latest_tick = maxi(_latest_tick, state.tick)

func prune(current_tick: int) -> void:
	var oldest: int = current_tick - lifetime_ticks()
	for peer: int in _nodes.keys():
		var arr: Array = _nodes[peer]
		var drop: int = 0
		while drop < arr.size() and int(arr[drop]["tick"]) < oldest:
			drop += 1
		if drop > 0:
			arr = arr.slice(drop)
			_nodes[peer] = arr

## Number of stored wake nodes (all peers), for tests / debug.
func get_node_count() -> int:
	var n: int = 0
	for peer: int in _nodes.keys():
		n += (_nodes[peer] as Array).size()
	return n

func clear() -> void:
	_nodes.clear()
	_latest_tick = 0

## Forward direction for a yaw (Godot convention: yaw 0 faces -Z, positive yaw turns toward -X...
## consistent with Basis(Vector3.UP, yaw) * Vector3.FORWARD).
static func heading_vector(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

func sample_wake(pos: Vector3, heading_yaw: float, sampler_peer_id: int, stats: VesselStats, tick: int) -> WakeSample:
	var out: WakeSample = WakeSample.new()
	var best: float = 0.0
	var best_peer: int = -1
	var best_yaw: float = 0.0
	var best_side: float = 0.0
	var life: int = lifetime_ticks()
	var peers: Array = _nodes.keys()
	peers.sort()
	for peer: int in peers:
		if peer == sampler_peer_id:
			continue  # never surf or trip on your own wake
		var arr: Array = _nodes[peer]
		for node: Dictionary in arr:
			var age_ticks: int = tick - int(node["tick"])
			if age_ticks < 0 or age_ticks > life:
				continue
			var src_strength: float = float(node["strength"])
			if src_strength <= 0.0:
				continue
			var node_pos: Vector3 = node["pos"]
			var yaw: float = float(node["yaw"])
			var fwd: Vector3 = heading_vector(yaw)
			var dx: float = pos.x - node_pos.x
			var dz: float = pos.z - node_pos.z
			# Distance behind the stern along the source heading.
			var behind: float = -(dx * fwd.x + dz * fwd.z)
			if behind < WAKE_START_BEHIND or behind > WAKE_MAX_BEHIND:
				continue
			# Lateral offset from the track (+ = source's right).
			var right: Vector3 = Vector3.UP.cross(fwd).normalized()
			var lateral: float = dx * right.x + dz * right.z
			var arm_offset: float = behind * tan(KELVIN_HALF_ANGLE)
			var d_arm: float = absf(absf(lateral) - arm_offset)
			var arm_profile: float = clampf(1.0 - d_arm / ARM_HALF_WIDTH, 0.0, 1.0)
			var centre_hw: float = CENTRE_HALF_WIDTH + behind * 0.03
			var centre_profile: float = CENTRE_STRENGTH * clampf(1.0 - absf(lateral) / centre_hw, 0.0, 1.0)
			# Inside the V, between the arms, the water is slightly disturbed too (weak).
			var profile: float = maxf(arm_profile, centre_profile)
			if profile <= 0.0:
				continue
			var age_fade: float = 1.0 - float(age_ticks) / float(life)
			var dist_fade: float = 1.0 - 0.6 * (behind - WAKE_START_BEHIND) / (WAKE_MAX_BEHIND - WAKE_START_BEHIND)
			var strength: float = clampf(src_strength * profile * age_fade * dist_fade, 0.0, 1.0)
			if strength > best + 1e-9:
				best = strength
				best_peer = peer
				best_yaw = yaw
				# Which side of the track: sign of lateral (0 on the centreline).
				best_side = signf(lateral)
	if best_peer < 0 or best <= 0.0:
		return out
	var angle: float = WakeField.crossing_angle_between(heading_yaw, best_yaw)
	out.in_wake = true
	out.source_peer_id = best_peer
	out.strength = best
	out.wake_direction = heading_vector(best_yaw)
	out.crossing_angle = angle
	var wave_bonus: float = stats.wave_bonus if stats != null else 1.0
	var stability: float = maxf(stats.stability, 1.0) if stats != null else 1.0
	out.surf_boost = SURF_BOOST_BASE * best * WakeField.alignment_factor(angle) * wave_bonus
	# Sideways crossing: roll away from the crest, scaled down by Stability (rating 1..5).
	var side: float = best_side if best_side != 0.0 else 1.0
	out.roll_nudge = SIDEWAYS_ROLL_BASE * best * WakeField.sideways_factor(angle) * side / stability
	return out
