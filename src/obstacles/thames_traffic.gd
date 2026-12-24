## v0.4.1 Thames river traffic obstacles (src/obstacles/).
##   - 4 animated UPRIVER rowing sculls patrolling distinct Thames sections, moving upriver
##     (decreasing s) at 4.6-5.4 m/s in clear lateral lanes.
##   - 3 slow classic Thames narrowboats cruising side lanes at 2.0-2.4 m/s.
##
## 100% deterministic: every pose is a pure function of the race tick (no RNG, no network state),
## so Solo, Split-Screen and LAN peers stay perfectly in sync with zero extra bandwidth.
## Each boat ping-pongs inside its own patrol stretch; the turn-around happens over ~3 s with the
## boat easing to a stop and swinging round, so it never pops or teleports.
class_name ThamesTraffic
extends RefCounted

const KIND_ROWER: int = 0
const KIND_NARROWBOAT: int = 1

const TICK_DT: float = 1.0 / 60.0
const TURN_SEC: float = 3.0

## Rowing scull half-extents (hull ~7.9 m long, ~0.58 m beam; oars reach ~3.1 m each side).
const ROWER_HALF_LEN: float = 3.95
const ROWER_HALF_BEAM: float = 0.42
## Narrowboat half-extents (hull ~13.5 m long, ~2.1 m beam).
const NARROW_HALF_LEN: float = 6.75
const NARROW_HALF_BEAM: float = 1.08

## Collision response tuning.
const HIT_COOLDOWN_SEC: float = 1.1
const ROWER_HEADON_CLOSING: float = 9.0
const ROWER_BUMP_SPEED_KEEP: float = 0.55
const NARROW_BUMP_SPEED_KEEP: float = 0.62
const AIRBORNE_CLEAR_M: float = 0.9

## Rowers: [id, s_lo, s_hi, lat_m, speed_mps, phase01, start_dir (-1 = upriver)]
const ROWER_SPECS: Array = [
	[0, 200.0, 470.0, -9.0, 5.0, 0.10, -1.0],
	[1, 640.0, 900.0, 9.5, 5.3, 0.55, -1.0],
	[2, 1030.0, 1290.0, -9.0, 4.7, 0.30, -1.0],
	[3, 1540.0, 1760.0, 8.5, 5.1, 0.80, -1.0],
]

## Narrowboats: [id, s_lo, s_hi, lat_m, speed_mps, phase01, start_dir, colourway (0 green, 1 crimson)]
const NARROWBOAT_SPECS: Array = [
	[10, 330.0, 620.0, 17.0, 2.2, 0.40, 1.0, 0],
	[11, 1060.0, 1400.0, 17.5, 2.4, 0.15, -1.0, 1],
	[12, 1560.0, 1770.0, -16.5, 2.0, 0.65, 1.0, 0],
]

## Per-vessel re-hit cooldown (peer_id -> seconds). Kept outside VesselState so network
## serialization is unchanged; stepped identically on every peer from the same tick sequence.
var hit_cooldowns: Dictionary = {}
## Events produced by the last step: [{kind, peer_id, obstacle_id, pos}]
var events: Array = []


static func _smooth(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## One-way upriver patrol: s decreases steadily from s_hi to s_lo, then the boat loops back to
## s_hi while hidden (faded out over FADE_M at each end), so it never visibly pops or reverses.
## Returns [s, visibility 0..1].
const FADE_M: float = 14.0

static func patrol_upriver(s_lo: float, s_hi: float, speed: float, time_sec: float, phase01: float) -> Array:
	var span: float = s_hi - s_lo
	var travelled: float = fposmod(phase01 * span + speed * time_sec, span)
	var s_pos: float = s_hi - travelled
	var vis: float = _smooth(minf(travelled, span - travelled) / FADE_M)
	return [s_pos, vis]


## World pose for a spec at a tick: {id, kind, s, lat_m, pos, forward, yaw, speed_along, turning}
static func pose_for_spec(river: RiverFlowField, spec: Array, kind: int, tick: int) -> Dictionary:
	var s_lo: float = float(spec[1])
	var s_hi: float = float(spec[2])
	var lat_m: float = float(spec[3])
	var speed: float = float(spec[4])
	var t: float = float(tick) * TICK_DT
	var pr: Array = patrol_upriver(s_lo, s_hi, speed, t, float(spec[5]))
	var s_pos: float = float(pr[0])
	var center: Vector3 = river.point_at(s_pos, 0.0)
	var tan_v: Vector3 = river.tangent_at_s(s_pos)
	tan_v.y = 0.0
	tan_v = tan_v.normalized()
	var right_v: Vector3 = Vector3.UP.cross(tan_v).normalized()
	# Bow heading: always points upriver (opposite the downstream tangent).
	var fwd: Vector3 = -tan_v
	var lat_now: float = lat_m
	var pos: Vector3 = center + right_v * lat_now
	var rs: RiverSample = river.sample_at_near_s(pos, s_pos, tick)
	if rs != null:
		pos.y = rs.water_height
	return {
		"id": int(spec[0]),
		"kind": kind,
		"s": s_pos,
		"lat_m": lat_now,
		"pos": pos,
		"forward": fwd,
		"yaw": atan2(-fwd.x, -fwd.z),
		"dir": -1.0,
		"speed": speed,
		"visibility": float(pr[1]),
		"turning": false,
		"colorway": int(spec[7]) if spec.size() > 7 else 0,
	}


static func is_thames(river: RiverFlowField) -> bool:
	return river is ThamesRiverFlowField


static var _cached_river_id: int = 0
static var _cached_tick: int = -999999
static var _cached_poses: Array[Dictionary] = []

static func poses_at_tick(river: RiverFlowField, tick: int) -> Array[Dictionary]:
	if river == null or not is_thames(river):
		return []
	var rid: int = river.get_instance_id()
	if rid == _cached_river_id and tick == _cached_tick:
		return _cached_poses
	var out: Array[Dictionary] = []
	for sp: Array in ROWER_SPECS:
		out.append(pose_for_spec(river, sp, KIND_ROWER, tick))
	for nb: Array in NARROWBOAT_SPECS:
		out.append(pose_for_spec(river, nb, KIND_NARROWBOAT, tick))
	_cached_river_id = rid
	_cached_tick = tick
	_cached_poses = out
	return out


## Closest point on the obstacle hull centre segment to p (horizontal), plus along/across coords.
static func _segment_distance(p: Vector3, pose: Dictionary, half_len: float) -> Array:
	var c: Vector3 = pose["pos"]
	var f: Vector3 = pose["forward"]
	var rel: Vector3 = p - c
	rel.y = 0.0
	var along: float = clampf(rel.dot(f), -half_len, half_len)
	var closest: Vector3 = c + f * along
	var dv: Vector3 = p - closest
	dv.y = 0.0
	return [dv, rel.dot(f)]


## Deterministic collision step. Call once per simulation tick after vessels moved.
func step(states: Dictionary, stats_map: Dictionary, river: RiverFlowField, tick: int, dt: float) -> void:
	events.clear()
	if river == null or not is_thames(river):
		return
	for k: Variant in hit_cooldowns.keys():
		var v: float = float(hit_cooldowns[k]) - dt
		if v <= 0.0:
			hit_cooldowns.erase(k)
		else:
			hit_cooldowns[k] = v
	var poses: Array[Dictionary] = poses_at_tick(river, tick)
	var ids: Array = states.keys()
	ids.sort()
	for pose: Dictionary in poses:
		var kind: int = int(pose["kind"])
		var half_len: float = ROWER_HALF_LEN if kind == KIND_ROWER else NARROW_HALF_LEN
		var half_beam: float = ROWER_HALF_BEAM if kind == KIND_ROWER else NARROW_HALF_BEAM
		var ofwd: Vector3 = pose["forward"]
		var ovel: Vector3 = ofwd * float(pose["speed"])
		if float(pose.get("visibility", 1.0)) < 0.5:
			continue   # faded out at the ends of its patrol: not solid
		for id: int in ids:
			var st: VesselState = states[id]
			if st.finished or st.capsized:
				continue
			var vs: VesselStats = stats_map.get(id, VesselStats.log_flume())
			var rr: float = vs.collision_radius
			var sd: Array = _segment_distance(st.position, pose, half_len - half_beam)
			var dv: Vector3 = sd[0]
			var dist: float = dv.length()
			var reach: float = half_beam + rr
			if dist >= reach:
				continue
			# Diving underneath: the hull passes cleanly overhead.
			if st.submerged:
				continue
			# Airborne over a low scull: clears it. Narrowboat cabin is taller.
			var water_y: float = (pose["pos"] as Vector3).y
			var clear_h: float = AIRBORNE_CLEAR_M if kind == KIND_ROWER else 2.2
			if st.position.y - water_y > clear_h and st.air_height > clear_h:
				continue
			var n: Vector3 = dv / dist if dist > 0.01 else Vector3.UP.cross(ofwd).normalized()
			# Always separate so nobody gets stuck inside a hull.
			var push: float = reach - dist + 0.02
			st.position += n * push
			if hit_cooldowns.has(id):
				# Still overlapping during cooldown: slide along the hull instead of re-hitting.
				var vn_cd: float = st.velocity.dot(n)
				if vn_cd < 0.0:
					st.velocity -= n * vn_cd
				continue
			hit_cooldowns[id] = HIT_COOLDOWN_SEC
			var rel_v: Vector3 = st.velocity - ovel
			var closing: float = -rel_v.dot(n)
			var vn: float = st.velocity.dot(n)
			if vn < 0.0:
				st.velocity -= n * vn * 1.35   # reflect a little bounce
			var along_c: float = float(sd[1])
			var head_on: bool = absf(along_c) > half_len - half_beam - rr * 0.5 and closing > 1.0
			var right_v: Vector3 = Vector3.UP.cross(Vector3(cos(st.yaw), 0.0, -sin(st.yaw))).normalized()
			if kind == KIND_ROWER:
				if head_on and closing >= ROWER_HEADON_CLOSING and st.invuln_timer <= 0.0:
					st.capsized = true
					st.capsize_timer = vs.capsize_recovery_sec
					st.velocity = st.velocity * 0.2 + n * 2.0
					events.append({"kind": "rower_capsize", "peer_id": id, "obstacle_id": int(pose["id"]), "pos": st.position})
				else:
					st.velocity = st.velocity * ROWER_BUMP_SPEED_KEEP + n * 2.4
					var kick: float = 1.0 if n.dot(right_v) < 0.0 else -1.0
					st.roll_rate += kick * 2.2
					events.append({"kind": "rower_bump", "peer_id": id, "obstacle_id": int(pose["id"]), "pos": st.position})
			else:
				if head_on:
					# Knocked back off the bow/stern and slowed, never trapped.
					st.velocity = st.velocity * 0.25 + n * 3.2
					events.append({"kind": "narrowboat_headon", "peer_id": id, "obstacle_id": int(pose["id"]), "pos": st.position})
				else:
					st.velocity = st.velocity * NARROW_BUMP_SPEED_KEEP + n * 2.0
					events.append({"kind": "narrowboat_bump", "peer_id": id, "obstacle_id": int(pose["id"]), "pos": st.position})
			st.speed = st.velocity.length()
