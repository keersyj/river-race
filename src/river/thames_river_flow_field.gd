## Keersy River Race: deterministic Thames (London) river flow field (Workstream 1, src/river/).
##
## Implements the RiverFlowField contract (src/core/river_flow_field.gd):
##   - Point-to-point centreline (~1,800 m) in 3 timed sections of ~600 m (Greg, 22 Dec 2026).
##   - Wide sweeping bends inspired by the Isle of Dogs and Barnes bends, plus long straightaways
##     and bridge narrows.
##   - Bend current physics: outer-bend flow up to ~1.45x base, inner-bend slack water / eddy
##     down to ~0.55x base, with a gentle upstream eddy on the tightest inner bends.
##   - Subtle deterministic ripples (water_height) and turbulence near bends and bridge narrows.
##
## Geometry: control points -> centripetal Catmull-Rom spline, resampled at a fixed arc-length
## spacing (~1 m). Curvature is derived from the SAME polyline as the tangents (the heading change
## per metre of the smooth chord tangents), and smoothed with fixed kernels, so it is smooth,
## signed (positive = turning left) and consistent with the geometry.
##
## Determinism: every constant is a literal; the only maths used is +, -, *, /, sqrt and
## (for the animated ripple phase only) sin. No frame time, no random numbers. Newton's method
## for closest points uses a fixed iteration count. The static part of sample_at() depends only
## on position; sample_at_tick() additionally animates the decorative ripple height with the tick.
class_name ThamesRiverFlowField
extends RiverFlowField

## Course identity mixed into course_hash().
const COURSE_ID: String = "thames"
## Version of the course data/algorithm; bump if the river shape or flow rules change.
const COURSE_DATA_VERSION: int = 4  # v0.5.0: intermittent dark-blue currents + strong outside / zero inside bends

## Centreline control points (x, z), world metres. +X is world right at the start,
## the river flows toward -Z at the start (Godot forward).
const CONTROL_POINTS: Array[Vector2] = [
	Vector2(0.0, 0.0),        # Start: Putney straight
	Vector2(0.0, -77.4),
	Vector2(2.1, -149.7),
	Vector2(36.1, -221.9),    # Barnes-style bend, turning left
	Vector2(100.6, -273.5),
	Vector2(178.0, -289.0),
	Vector2(252.9, -273.5),   # Barnes-style bend, turning right (S-bend)
	Vector2(309.6, -227.1),
	Vector2(343.2, -160.0),
	Vector2(356.1, -82.6),   # Hammersmith-style straightaway
	Vector2(361.3, -5.2),
	Vector2(369.0, 61.9),    # bridge narrows
	Vector2(397.4, 126.4),    # Isle of Dogs-style bend, turning left
	Vector2(454.1, 170.3),
	Vector2(523.8, 180.6),
	Vector2(588.3, 157.4),   # Isle of Dogs-style bend, turning right
	Vector2(632.2, 105.8),
	Vector2(650.3, 38.7),
	Vector2(655.4, -36.1),   # Greenwich-style straightaway
	Vector2(663.2, -113.5),
	Vector2(686.4, -178.0),  # bridge narrows
	Vector2(732.8, -224.5),  # final sweeping bend, turning left
	Vector2(794.8, -242.6),
	Vector2(856.7, -232.2),
	Vector2(905.7, -198.7),  # Finish straight
	Vector2(944.4, -154.8),
]

## Thames greybox layout: normal half-width, and narrows under bridges
## (bridge centre as a fraction of course length, half-length in metres).
const HALF_WIDTH_NORMAL: float = 28.0
const HALF_WIDTH_BRIDGE: float = 19.0
const BRIDGE_FRACTIONS: Array[float] = [0.535, 0.835]
const BRIDGE_HALF_LENGTH: float = 30.0

## Spline resampling spacing (m).
const SAMPLE_SPACING: float = 1.0
## Curvature smoothing half-window (samples) and its passes.
const CURVATURE_SMOOTH_RADIUS: int = 6
## Lateral shaping: current multipliers reach their extremes at this |signed_lateral|.
const BEND_EDGE_LATERAL: float = 0.85

## Base downstream current (m/s) on a straight, wide reach.
const BASE_FLOW: float = 4.6
## Maximum outer-bend speed-up and inner-bend slow-down at |bend_strength| = 1.
const OUTER_GAIN: float = 0.85
const INNER_LOSS: float = 0.65
## Bend strength = clamp(curvature * BEND_CURVATURE_SCALE); tuned so sweeping Thames bends
## (radius ~110-150 m) reach full strength.
const BEND_CURVATURE_SCALE: float = 150.0
## Inner-bend slack/eddy: where the inner current is slower than this fraction, a small
## upstream component appears, strongest near the inner bank.
const EDDY_THRESHOLD: float = 0.58
const EDDY_MAX_UPSTREAM: float = 0.14
## Narrows speed-up: continuity, flow speeds up as the channel narrows.
const NARROW_GAIN: float = 0.35

## Ripples (visual/subtle): amplitude (m) and spatial frequencies.
const RIPPLE_AMPLITUDE: float = 0.06
const RIPPLE_TICK_AMPLITUDE: float = 0.035

## Turbulence levels.
const TURB_BASE: float = 0.05
const TURB_BEND: float = 0.25
const TURB_BRIDGE: float = 0.35
const TURB_EDDY: float = 0.15

## Centreline polyline (world space, y = 0).
var _pts: PackedVector3Array = PackedVector3Array()
## Arc length at each polyline point.
var _s: PackedFloat32Array = PackedFloat32Array()
## Unit downstream tangent at each polyline point (chord tangent).
var _tan: PackedVector3Array = PackedVector3Array()
## Signed smoothed curvature at each polyline point (1/m, positive = turning left).
var _curv: PackedFloat32Array = PackedFloat32Array()
## Half-width at each polyline point (m).
var _half_w: PackedFloat32Array = PackedFloat32Array()
var _length: float = 0.0
var _hash: int = 0
## Spatial hint grid: cell key -> packed point indices (accelerates closest-point search).
var _grid: Dictionary = {}
const GRID_CELL: float = 16.0
## Cell radius searched around the query cell (covers the widest channel plus margin).
const GRID_SEARCH_RADIUS_CELLS: int = 2
## If the best candidate is farther than this from the query, fall back to brute force.
const GRID_TRUST_DISTANCE: float = GRID_CELL * float(GRID_SEARCH_RADIUS_CELLS) - 1.0

func _init() -> void:
	_build()

# ---------------------------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------------------------

func _build() -> void:
	var dense: PackedVector2Array = _sample_catmull_rom(CONTROL_POINTS, 24)
	var resampled: PackedVector2Array = _resample_by_arclength(dense, SAMPLE_SPACING)
	var n: int = resampled.size()
	_pts.resize(n)
	_s.resize(n)
	for i: int in n:
		_pts[i] = Vector3(resampled[i].x, 0.0, resampled[i].y)
		_s[i] = 0.0 if i == 0 else _s[i - 1] + _flat_dist(_pts[i - 1], _pts[i])
	_length = _s[n - 1]

	# Chord tangents.
	_tan.resize(n)
	for i: int in n:
		var a: Vector3 = _pts[maxi(i - 1, 0)]
		var b: Vector3 = _pts[mini(i + 1, n - 1)]
		var d: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z)
		_tan[i] = d.normalized() if d.length_squared() > 0.0 else Vector3.FORWARD

	# Raw signed curvature: heading change over arc length, heading measured so that
	# increasing heading = turning left (left = -right; right = UP x tangent).
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(n)
	for i: int in n:
		var ia: int = maxi(i - 1, 0)
		var ib: int = mini(i + 1, n - 1)
		var ha: float = _left_heading(_tan[ia])
		var hb: float = _left_heading(_tan[ib])
		var dh: float = wrapf(hb - ha, -PI, PI)
		var ds: float = _s[ib] - _s[ia]
		raw[i] = dh / ds if ds > 0.0 else 0.0
	var sm: PackedFloat32Array = _smooth(raw, CURVATURE_SMOOTH_RADIUS)
	sm = _smooth(sm, CURVATURE_SMOOTH_RADIUS)
	sm = _smooth(sm, CURVATURE_SMOOTH_RADIUS)
	_curv = sm

	# Half-widths with bridge narrows.
	_half_w.resize(n)
	for i: int in n:
		_half_w[i] = _width_profile(_s[i])

	_build_grid()
	_hash = _compute_hash()

func _sample_catmull_rom(ctrl: Array[Vector2], per_segment: int) -> PackedVector2Array:
	# Centripetal Catmull-Rom (alpha = 0.5) via Barry-Goldman pyramidal formulation.
	var out: PackedVector2Array = PackedVector2Array()
	var m: int = ctrl.size()
	for seg: int in m - 1:
		var p0: Vector2 = ctrl[maxi(seg - 1, 0)]
		var p1: Vector2 = ctrl[seg]
		var p2: Vector2 = ctrl[seg + 1]
		var p3: Vector2 = ctrl[mini(seg + 2, m - 1)]
		if seg == 0:
			p0 = p1 + (p1 - p2)  # mirror for a straight start tangent
		if seg == m - 2:
			p3 = p2 + (p2 - p1)
		var t0: float = 0.0
		var t1: float = t0 + sqrt(maxf(p0.distance_to(p1), 1e-6))
		var t2: float = t1 + sqrt(maxf(p1.distance_to(p2), 1e-6))
		var t3: float = t2 + sqrt(maxf(p2.distance_to(p3), 1e-6))
		for k: int in per_segment:
			var t: float = lerpf(t1, t2, float(k) / float(per_segment))
			var a1: Vector2 = _lerp2(p0, p1, t0, t1, t)
			var a2: Vector2 = _lerp2(p1, p2, t1, t2, t)
			var a3: Vector2 = _lerp2(p2, p3, t2, t3, t)
			var b1: Vector2 = _lerp2(a1, a2, t0, t2, t)
			var b2: Vector2 = _lerp2(a2, a3, t1, t3, t)
			out.append(_lerp2(b1, b2, t1, t2, t))
	out.append(ctrl[m - 1])
	return out

static func _lerp2(a: Vector2, b: Vector2, ta: float, tb: float, t: float) -> Vector2:
	if tb - ta <= 0.0:
		return a
	var u: float = (t - ta) / (tb - ta)
	return a + (b - a) * u

func _resample_by_arclength(pts: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var cum: PackedFloat32Array = PackedFloat32Array()
	cum.resize(pts.size())
	cum[0] = 0.0
	for i: int in range(1, pts.size()):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	var total: float = cum[cum.size() - 1]
	var count: int = int(floor(total / spacing))
	var out: PackedVector2Array = PackedVector2Array()
	var j: int = 0
	for k: int in count + 1:
		var target: float = minf(float(k) * spacing, total)
		while j < pts.size() - 2 and cum[j + 1] < target:
			j += 1
		var seg_len: float = cum[j + 1] - cum[j]
		var u: float = 0.0 if seg_len <= 0.0 else clampf((target - cum[j]) / seg_len, 0.0, 1.0)
		out.append(pts[j].lerp(pts[j + 1], u))
	if out[out.size() - 1].distance_to(pts[pts.size() - 1]) > 0.01:
		out.append(pts[pts.size() - 1])
	return out

static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return sqrt((b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z))

## Heading angle that increases when turning left.
static func _left_heading(t: Vector3) -> float:
	return atan2(t.x, -t.z)

func _smooth(src: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var n: int = src.size()
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	for i: int in n:
		var acc: float = 0.0
		var wsum: float = 0.0
		for k: int in range(-radius, radius + 1):
			var j: int = clampi(i + k, 0, n - 1)
			var w: float = float(radius + 1 - absi(k))
			acc += src[j] * w
			wsum += w
		out[i] = acc / wsum
	return out

func _width_profile(s: float) -> float:
	var narrow: float = 0.0
	for f: float in BRIDGE_FRACTIONS:
		var c: float = f * _length
		var d: float = absf(s - c) / BRIDGE_HALF_LENGTH
		if d < 1.0:
			# Smooth cosine bump.
			narrow = maxf(narrow, 0.5 + 0.5 * cos(PI * d))
	return lerpf(HALF_WIDTH_NORMAL, HALF_WIDTH_BRIDGE, narrow)

func _cell_key(x: float, z: float) -> int:
	var cx: int = int(floor(x / GRID_CELL))
	var cz: int = int(floor(z / GRID_CELL))
	return (cx + 100000) * 1000000 + (cz + 100000)

func _build_grid() -> void:
	# v0.4.3: Register each segment ONCE in its midpoint cell (matches ZambeziRiverFlowField),
	# eliminating 9x-18x duplicate candidate checks per lookup while keeping exact results.
	_grid.clear()
	for i: int in range(_pts.size() - 1):
		var mid: Vector3 = (_pts[i] + _pts[i + 1]) * 0.5
		var key: int = _cell_key(mid.x, mid.z)
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _grid[key]
		arr.append(i)
		_grid[key] = arr

# ---------------------------------------------------------------------------------------------
# RiverFlowField contract
# ---------------------------------------------------------------------------------------------

func sample_at(pos: Vector3) -> RiverSample:
	return _sample(pos, -1)

func sample_at_tick(pos: Vector3, tick: int) -> RiverSample:
	return _sample(pos, tick)

func get_length() -> float:
	return _length

func is_loop() -> bool:
	return false

func course_hash() -> int:
	return _hash

# ---------------------------------------------------------------------------------------------
# Sampling
# ---------------------------------------------------------------------------------------------

## Closest-point result: [segment index, u along segment, distance]
func _closest(pos: Vector3) -> Vector3:
	var px: float = pos.x
	var pz: float = pos.z
	var cx: int = int(floor(px / GRID_CELL))
	var cz: int = int(floor(pz / GRID_CELL))
	var best_seg: int = -1
	var best_u: float = 0.0
	var best_d2: float = INF
	for ox: int in range(-GRID_SEARCH_RADIUS_CELLS, GRID_SEARCH_RADIUS_CELLS + 1):
		var row_base: int = (cx + ox + 100000) * 1000000
		for oz: int in range(-GRID_SEARCH_RADIUS_CELLS, GRID_SEARCH_RADIUS_CELLS + 1):
			var key: int = row_base + (cz + oz + 100000)
			var bucket: Variant = _grid.get(key, null)
			if bucket == null:
				continue
			var segs: PackedInt32Array = bucket
			for seg: int in segs:
				var a: Vector3 = _pts[seg]
				var b: Vector3 = _pts[seg + 1]
				var abx: float = b.x - a.x
				var abz: float = b.z - a.z
				var len2: float = abx * abx + abz * abz
				var u: float = 0.0 if len2 <= 0.0 else clampf(((px - a.x) * abx + (pz - a.z) * abz) / len2, 0.0, 1.0)
				var dx: float = px - (a.x + abx * u)
				var dz: float = pz - (a.z + abz * u)
				var dd: float = dx * dx + dz * dz
				if dd < best_d2 - 1e-9 or (absf(dd - best_d2) <= 1e-9 and (best_seg < 0 or seg < best_seg)):
					best_d2 = dd
					best_seg = seg
					best_u = u
	if best_seg < 0 or best_d2 > GRID_TRUST_DISTANCE * GRID_TRUST_DISTANCE:
		# Far from the river (or nothing registered nearby): exact brute force.
		var n_seg: int = _pts.size() - 1
		best_seg = -1
		best_u = 0.0
		best_d2 = INF
		for seg: int in range(n_seg):
			var a: Vector3 = _pts[seg]
			var b: Vector3 = _pts[seg + 1]
			var abx: float = b.x - a.x
			var abz: float = b.z - a.z
			var len2: float = abx * abx + abz * abz
			var u: float = 0.0 if len2 <= 0.0 else clampf(((px - a.x) * abx + (pz - a.z) * abz) / len2, 0.0, 1.0)
			var dx: float = px - (a.x + abx * u)
			var dz: float = pz - (a.z + abz * u)
			var dd: float = dx * dx + dz * dz
			if dd < best_d2 - 1e-9 or (absf(dd - best_d2) <= 1e-9 and (best_seg < 0 or seg < best_seg)):
				best_d2 = dd
				best_seg = seg
				best_u = u
	return Vector3(float(best_seg), best_u, sqrt(best_d2))

static func _dist2(a: Vector3, b: Vector3) -> float:
	return (b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z)

## v0.3.8: same result as sample_at(pos), but the closest-centreline search only inspects the
## polyline points within NEAR_SEARCH_WINDOW samples of the known centreline distance s_hint.
## The Thames course mesh builder knows the (s, lat) each water vertex was generated from, and
## recovering it through the grid search in sample_at() cost ~1 ms per vertex (~15,700 vertices,
## built twice => ~30 s launch-screen freeze on desktop, longer on phones).
const NEAR_SEARCH_WINDOW: int = 6

func sample_at_near_s(pos: Vector3, s_hint: float, tick: int = -1) -> RiverSample:
	return _sample_from_closest(pos, tick, _closest_near_s(pos, s_hint))

func _closest_near_s(pos: Vector3, s_hint: float) -> Vector3:
	var n_seg: int = _pts.size() - 1
	var ci: int = clampi(int(round(clampf(s_hint, 0.0, _length) / SAMPLE_SPACING)), 0, n_seg - 1)
	var lo: int = maxi(ci - NEAR_SEARCH_WINDOW, 0)
	var hi: int = mini(ci + NEAR_SEARCH_WINDOW, n_seg - 1)
	var px: float = pos.x
	var pz: float = pos.z
	var best_seg: int = -1
	var best_u: float = 0.0
	var best_d2: float = INF
	for seg: int in range(lo, hi + 1):
		var a: Vector3 = _pts[seg]
		var b: Vector3 = _pts[seg + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var len2: float = abx * abx + abz * abz
		var u: float = 0.0 if len2 <= 0.0 else clampf(((px - a.x) * abx + (pz - a.z) * abz) / len2, 0.0, 1.0)
		var dx: float = px - (a.x + abx * u)
		var dz: float = pz - (a.z + abz * u)
		var dd: float = dx * dx + dz * dz
		if dd < best_d2 - 1e-9 or (absf(dd - best_d2) <= 1e-9 and (best_seg < 0 or seg < best_seg)):
			best_d2 = dd
			best_seg = seg
			best_u = u
	# Not confidently local (at window edge or far from the hint): fall back to the full exact search.
	if best_seg < 0 or best_d2 > GRID_TRUST_DISTANCE * GRID_TRUST_DISTANCE or (best_seg == lo and lo > 0) or (best_seg == hi and hi < n_seg - 1):
		return _closest(pos)
	return Vector3(float(best_seg), best_u, sqrt(best_d2))

func _sample(pos: Vector3, tick: int) -> RiverSample:
	return _sample_from_closest(pos, tick, _closest(pos))

func _sample_from_closest(pos: Vector3, tick: int, c: Vector3) -> RiverSample:
	var seg: int = int(c.x)
	var u: float = c.y
	var n: int = _pts.size()

	var a: Vector3 = _pts[seg]
	var b: Vector3 = _pts[seg + 1]
	var center: Vector3 = a.lerp(b, u)
	var s: float = lerpf(_s[seg], _s[seg + 1], u)
	var tangent: Vector3 = _tan[seg].lerp(_tan[seg + 1], u)
	tangent.y = 0.0
	tangent = tangent.normalized() if tangent.length_squared() > 1e-12 else _tan[seg]
	var curv: float = lerpf(_curv[seg], _curv[seg + 1], u)
	var half_w: float = lerpf(_half_w[seg], _half_w[seg + 1], u)

	# Beyond the start / finish, extend along the end tangent so progress keeps going.
	var dx: float = pos.x - center.x
	var dz: float = pos.z - center.z
	if seg == 0 and u <= 0.0:
		var along: float = dx * tangent.x + dz * tangent.z
		if along < 0.0:
			s = along
			center = Vector3(a.x + tangent.x * along, 0.0, a.z + tangent.z * along)
			dx = pos.x - center.x
			dz = pos.z - center.z
	elif seg == n - 2 and u >= 1.0:
		var along_e: float = dx * tangent.x + dz * tangent.z
		if along_e > 0.0:
			s = _length + along_e
			center = Vector3(b.x + tangent.x * along_e, 0.0, b.z + tangent.z * along_e)
			dx = pos.x - center.x
			dz = pos.z - center.z

	var right: Vector3 = Vector3.UP.cross(tangent).normalized()
	var lat_m: float = dx * right.x + dz * right.z
	var lat: float = lat_m / half_w

	return _finish_sample(pos, tick, s, lat, lat_m, center, tangent, curv, half_w)

func _finish_sample(pos: Vector3, tick: int, s: float, lat: float, lat_m: float, center: Vector3, tangent: Vector3, curv: float, half_w: float) -> RiverSample:
	var r: RiverSample = RiverSample.new()
	r.nearest_center = Vector3(center.x, 0.0, center.z)
	r.tangent = tangent
	r.progress_s = s
	r.curvature = curv
	r.signed_lateral = lat
	r.bank_distance = half_w - absf(lat_m)
	r.in_river = absf(lat_m) <= half_w

	# --- v0.5.0 Bend & Intermittent Current Physics (NO whirlpools on Thames!) ---
	# Calmer water between strong current sections (~0.45x base) so a skilled player can
	# spend a 4 s energy burst to bridge from one strong dark-blue current section to the next.
	var bend: float = clampf(curv * BEND_CURVATURE_SCALE, -1.0, 1.0)
	var bend_mag: float = absf(bend)
	# Positive curvature = turning left => outer bank is on the right (+lateral).
	var outer_coord: float = bend * lat
	var shape: float = clampf(outer_coord / BEND_EDGE_LATERAL, -1.0, 1.0)
	shape = shape * (0.75 + 0.25 * absf(shape))

	var narrow_mult: float = 1.0 + NARROW_GAIN * (HALF_WIDTH_NORMAL / half_w - 1.0) / (HALF_WIDTH_NORMAL / HALF_WIDTH_BRIDGE - 1.0)
	var inter_mult: float = _intermittent_current_mult(s, lat)

	var speed: float = BASE_FLOW * inter_mult * narrow_mult
	var eddy: float = 0.0
	if shape >= 0.0:
		# Outside of bends: strong dark-blue forward current!
		var outer_boost: float = BASE_FLOW * (1.20 * shape) * narrow_mult
		speed = maxf(speed, BASE_FLOW * (0.55 + 1.35 * shape) * narrow_mult) + outer_boost * 0.25
	else:
		# Inside of bends: NO forward current on the inside of a bend (smoothly drops to 0.0)!
		var inner_t: float = clampf((-shape) / 0.42, 0.0, 1.0)
		var inner_fade: float = 1.0 - inner_t * clampf(bend_mag / 0.30, 0.0, 1.0)
		speed = maxf(speed * inner_fade, 0.0)
		if inner_fade <= 0.05 and bend_mag > 0.35:
			eddy = EDDY_MAX_UPSTREAM * clampf((absf(lat) - 0.50) / 0.50, 0.0, 1.0) * bend_mag
	var flow: Vector3 = tangent * speed
	var sh: float = shallow_factor_at_slat(s, lat) if (r.in_river and outer_coord <= 0.08) else 0.0
	r.shallow_factor = sh
	if sh > 0.001:
		flow *= lerpf(1.0, 0.28, sh)
	r.flow_velocity = flow

	# --- Turbulence ---
	var bridge_amt: float = clampf((HALF_WIDTH_NORMAL - half_w) / (HALF_WIDTH_NORMAL - HALF_WIDTH_BRIDGE), 0.0, 1.0)
	var turb: float = TURB_BASE + TURB_BEND * absf(bend) * (0.5 + 0.5 * absf(lat)) + TURB_BRIDGE * bridge_amt + TURB_EDDY * (eddy / EDDY_MAX_UPSTREAM)
	r.turbulence = clampf(turb, 0.0, 1.0)

	# --- Water height: subtle deterministic ripples ---
	var h: float = RIPPLE_AMPLITUDE * (
		0.55 * sin(s * 0.21 + lat_m * 0.37)
		+ 0.30 * sin(s * 0.53 - lat_m * 0.19 + 1.3)
		+ 0.15 * sin(lat_m * 0.9 + s * 0.07))
	h *= 1.0 + 0.8 * r.turbulence
	if tick >= 0:
		var t: float = float(tick) * GameConfig.TICK_DT
		h += RIPPLE_TICK_AMPLITUDE * sin(s * 0.35 - t * 2.2 + lat_m * 0.25)
		# v0.2.1 Tidal Bore Wave: dramatic rolling crest + churning turbulence inside the ~20 m band.
		var bore: float = bore_strength_at(s, tick)
		if bore > 0.0 and r.in_river:
			h += BORE_CREST_HEIGHT * bore
			r.turbulence = clampf(r.turbulence + BORE_TURBULENCE * bore, 0.0, 1.0)
	r.water_height = h
	r.nearest_center.y = 0.0
	return r

func _compute_hash() -> int:
	# Quantise to millimetres and mix with an FNV-1a style 32-bit hash plus the seed.
	var hsh: int = 0x811C9DC5
	var vals: Array[int] = [GameConfig.COURSE_HASH_SEED, COURSE_DATA_VERSION, _pts.size()]
	for p: Vector2 in CONTROL_POINTS:
		vals.append(int(round(p.x * 1000.0)))
		vals.append(int(round(p.y * 1000.0)))
	vals.append(int(round(_length * 1000.0)))
	for v: int in vals:
		var x: int = v & 0xFFFFFFFF
		for byte_i: int in 4:
			hsh = hsh ^ ((x >> (byte_i * 8)) & 0xFF)
			hsh = (hsh * 0x01000193) & 0xFFFFFFFF
	for ch: int in COURSE_ID.to_utf8_buffer():
		hsh = hsh ^ ch
		hsh = (hsh * 0x01000193) & 0xFFFFFFFF
	return hsh

# ---------------------------------------------------------------------------------------------
# Helpers for mesh building / tests / courses (read-only course data)
# ---------------------------------------------------------------------------------------------

## Number of centreline polyline points.
func get_point_count() -> int:
	return _pts.size()

## Centreline polyline point i (world, y = 0).
func get_point(i: int) -> Vector3:
	return _pts[i]

## Arc length at polyline point i.
func get_point_s(i: int) -> float:
	return _s[i]

## Unit downstream tangent at polyline point i.
func get_point_tangent(i: int) -> Vector3:
	return _tan[i]

## Signed curvature at polyline point i.
func get_point_curvature(i: int) -> float:
	return _curv[i]

## Half-width at polyline point i.
func get_point_half_width(i: int) -> float:
	return _half_w[i]

## Centreline distances (m) of the bridge narrows.
func get_bridge_positions_s() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for f: float in BRIDGE_FRACTIONS:
		out.append(f * _length)
	return out

## World position at centreline distance s and signed lateral (-1..1), on the flat water plane.
func point_at(s: float, signed_lat: float) -> Vector3:
	var n: int = _pts.size()
	var sc: float = clampf(s, 0.0, _length)
	var i: int = clampi(int(floor(sc / SAMPLE_SPACING)), 0, n - 2)
	var seg_len: float = _s[i + 1] - _s[i]
	var u: float = 0.0 if seg_len <= 0.0 else clampf((sc - _s[i]) / seg_len, 0.0, 1.0)
	var c: Vector3 = _pts[i].lerp(_pts[i + 1], u)
	var t: Vector3 = _tan[i].lerp(_tan[i + 1], u).normalized()
	var right: Vector3 = Vector3.UP.cross(t).normalized()
	var hw: float = lerpf(_half_w[i], _half_w[i + 1], u)
	var p: Vector3 = c + right * (signed_lat * hw)
	var extra: float = s - sc
	if extra != 0.0:
		p += t * extra
	return p

## Unit downstream tangent at centreline distance s.
func tangent_at_s(s: float) -> Vector3:
	var n: int = _pts.size()
	var sc: float = clampf(s, 0.0, _length)
	var i: int = clampi(int(floor(sc / SAMPLE_SPACING)), 0, n - 2)
	var seg_len: float = _s[i + 1] - _s[i]
	var u: float = 0.0 if seg_len <= 0.0 else clampf((sc - _s[i]) / seg_len, 0.0, 1.0)
	return _tan[i].lerp(_tan[i + 1], u).normalized()

## Half-width (m) at centreline distance s.
func half_width_at_s(s: float) -> float:
	var n: int = _pts.size()
	var sc: float = clampf(s, 0.0, _length)
	var i: int = clampi(int(floor(sc / SAMPLE_SPACING)), 0, n - 2)
	var seg_len: float = _s[i + 1] - _s[i]
	var u: float = 0.0 if seg_len <= 0.0 else clampf((sc - _s[i]) / seg_len, 0.0, 1.0)
	return lerpf(_half_w[i], _half_w[i + 1], u)

## CourseConfig for this river: point-to-point, 3 equal timed sections.
func make_course_config() -> CourseConfig:
	var c: CourseConfig = CourseConfig.thames_greybox()
	c.course_length_m = _length
	c.is_loop = false
	c.section_count = GameConfig.DEFAULT_SECTION_COUNT
	return c

# ---------------------------------------------------------------------------------------------
# v0.2.0 Course Features: Fast Current Chutes, Jump Ramps, Power-Up Buoys & River Mines
# ---------------------------------------------------------------------------------------------

## Mid-river fast-current chutes on straightaways: [center_s, half_len_s, center_lat, half_w_lat, bonus]

## v0.3.2: 4 shallow sandy/gravel side shoals hugging inner bends along Chiswick -> Putney.
## [s_start, s_end, side (+1 right bank / -1 left bank), lat_inner (0..1), name]
const SHALLOW_ZONES: Array = [
	[225.0, 325.0, 1.0, 0.36, "Chiswick Eyot Shoal"],
	[545.0, 645.0, -1.0, 0.38, "Barnes Bend Sandbar"],
	[925.0, 1030.0, 1.0, 0.36, "Hammersmith Flats"],
	[1250.0, 1350.0, -1.0, 0.40, "Putney Gravel Bank"],
]

func get_shallow_zones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp: Array in SHALLOW_ZONES:
		out.append({
			"s_start": float(sp[0]),
			"s_end": float(sp[1]),
			"side": float(sp[2]),
			"lat_inner": float(sp[3]),
			"name": String(sp[4]),
		})
	return out

func shallow_factor_at_slat(s: float, signed_lat: float) -> float:
	var best: float = 0.0
	for sp: Array in SHALLOW_ZONES:
		var s0: float = float(sp[0])
		var s1: float = float(sp[1])
		if s < s0 or s > s1:
			continue
		var side: float = float(sp[2])
		var lat_in: float = float(sp[3])
		var side_lat: float = signed_lat * side
		if side_lat <= lat_in:
			continue
		var along_fade: float = minf(clampf((s - s0) / 14.0, 0.0, 1.0), clampf((s1 - s) / 14.0, 0.0, 1.0))
		var lat_fade: float = clampf((side_lat - lat_in) / maxf(0.88 - lat_in, 0.12), 0.0, 1.0)
		best = maxf(best, along_fade * smoothstep(0.0, 1.0, lat_fade))
	return best

func shallow_factor_at(pos: Vector3) -> float:
	var rs: RiverSample = sample_at(pos)
	return rs.shallow_factor if rs.in_river else 0.0

## v0.5.0 Intermittent strong current sections: [center_s, half_len_m, center_lat, half_lat, peak_mult_above_calm].
## Spaced ~180-220 m apart with ~80-100 m calmer water gaps between them so a 4 s energy burst bridges to the next.
const FAST_CHUTES: Array = [
	[95.0, 52.0, 0.0, 0.58, 1.35],
	[310.0, 50.0, 0.25, 0.55, 1.30],
	[520.0, 48.0, -0.20, 0.55, 1.30],
	[715.0, 54.0, -0.10, 0.58, 1.40],
	[955.0, 50.0, 0.15, 0.58, 1.35],
	[1160.0, 50.0, -0.15, 0.55, 1.30],
	[1360.0, 54.0, 0.10, 0.58, 1.40],
	[1590.0, 52.0, 0.0, 0.58, 1.35],
]

const CALM_FLOW_FRAC: float = 0.45

func strong_current_factor_at(s: float, lat: float = 0.0) -> float:
	var best: float = 0.0
	for ch: Array in FAST_CHUTES:
		var ds: float = absf(s - float(ch[0])) / float(ch[1])
		if ds >= 1.0:
			continue
		var dl: float = absf(lat - float(ch[2])) / float(ch[3])
		if dl >= 1.0:
			continue
		var w_s: float = 0.5 + 0.5 * cos(PI * ds)
		var w_l: float = 0.5 + 0.5 * cos(PI * dl)
		best = maxf(best, w_s * w_l)
	return best

func _intermittent_current_mult(s: float, lat: float) -> float:
	var best: float = 0.0
	for ch: Array in FAST_CHUTES:
		var ds: float = absf(s - float(ch[0])) / float(ch[1])
		if ds >= 1.0:
			continue
		var dl: float = absf(lat - float(ch[2])) / float(ch[3])
		if dl >= 1.0:
			continue
		var w_s: float = 0.5 + 0.5 * cos(PI * ds)
		var w_l: float = 0.5 + 0.5 * cos(PI * dl)
		best = maxf(best, float(ch[4]) * w_s * w_l)
	return CALM_FLOW_FRAC + best

## Deterministic floating jump ramps along The Thames:
## Each entry: { "s": float, "lat": float, "half_width_m": float, "length_m": float, "launch_vy": float, "pos": Vector3, "yaw": float }
var _ramps_cache: Array[Dictionary] = []
var _buoys_cache: Array[Dictionary] = []
var _mines_cache: Array[Dictionary] = []

const RAMP_SPECS: Array = [
	[120.0, 0.25, 4.5, 9.5, 10.6],
	[340.0, -0.35, 4.5, 9.5, 11.2],
	[580.0, 0.30, 4.5, 9.5, 11.0],
	[820.0, -0.20, 4.5, 9.5, 11.5],
	[916.0, -0.18, 4.5, 9.5, 11.4],
	[1085.0, 0.32, 4.5, 9.5, 11.5],
	[1360.0, -0.25, 4.5, 9.5, 11.3],
	[1600.0, 0.15, 4.5, 9.5, 11.8],
]

## v0.4.1: fewer stations (9) with 4 side-by-side PAIRS (Jasper: "remove some bouys ... some other
## bouys come in a pair (side by side)"). 13 buoys total. Pair buoys sit at the exact same s,
## laterally offset by +/-4.2 m; solo buoys sit near the centreline.
## [s, signed_lat_m (metres from centreline), radius_m, display_item_id, station_id, is_pair]
const BUOY_SPECS: Array = [
	[80.0, -2.0, 2.8, VesselState.ITEM_ENERGY_DRINK, 0, false],
	[250.0, -4.2, 2.8, VesselState.ITEM_CANNON, 1, true],
	[250.0, 4.2, 2.8, VesselState.ITEM_OUTBOARD_MOTOR, 1, true],
	[460.0, 2.5, 2.8, VesselState.ITEM_ANCHOR, 2, false],
	[690.0, -4.2, 2.8, VesselState.ITEM_HUMPBACK_WHALE, 3, true],
	[690.0, 4.2, 2.8, VesselState.ITEM_SHARK_ATTACK, 3, true],
	[870.0, -2.0, 2.8, VesselState.ITEM_CANNON, 4, false],
	[1120.0, -4.2, 2.8, VesselState.ITEM_OUTBOARD_MOTOR, 5, true],
	[1120.0, 4.2, 2.8, VesselState.ITEM_ENERGY_DRINK, 5, true],
	[1300.0, 2.0, 2.8, VesselState.ITEM_ANCHOR, 6, false],
	[1440.0, -4.2, 2.8, VesselState.ITEM_HUMPBACK_WHALE, 7, true],
	[1440.0, 4.2, 2.8, VesselState.ITEM_CANNON, 7, true],
	[1660.0, -2.0, 2.8, VesselState.ITEM_SHARK_ATTACK, 8, false],
]

## 10 deterministic floating spiked river mines: [s, signed_lat, radius_m]
const MINE_SPECS: Array = [
	[165.0, 0.08, 2.3],
	[290.0, -0.15, 2.3],
	[455.0, 0.18, 2.3],
	[620.0, -0.10, 2.3],
	[745.0, 0.12, 2.3],
	[908.0, -0.42, 2.3],
	[1045.0, 0.15, 2.3],
	[1240.0, -0.22, 2.3],
	[1415.0, 0.18, 2.3],
	[1560.0, -0.12, 2.3],
]

func get_jump_ramps() -> Array[Dictionary]:
	if _ramps_cache.is_empty():
		for i: int in RAMP_SPECS.size():
			var sp: Array = RAMP_SPECS[i]
			var s_pos: float = float(sp[0])
			var lat: float = float(sp[1])
			var pos: Vector3 = point_at(s_pos, lat)
			var t: Vector3 = tangent_at_s(s_pos)
			_ramps_cache.append({
				"index": i,
				"s": s_pos,
				"lat": lat,
				"half_width_m": float(sp[2]),
				"length_m": float(sp[3]),
				"launch_vy": float(sp[4]),
				"pos": pos,
				"yaw": atan2(-t.x, -t.z),
				"tangent": t,
			})
	return _ramps_cache

## Returns the jump ramp dictionary if world pos is inside a ramp's launch zone, else empty Dictionary.
func sample_ramp(pos: Vector3) -> Dictionary:
	for ramp: Dictionary in get_jump_ramps():
		var rp: Vector3 = ramp["pos"]
		var d: Vector3 = pos - rp
		d.y = 0.0
		var half_len: float = float(ramp["length_m"]) * 0.5
		var half_w: float = float(ramp["half_width_m"])
		if d.length_squared() > (half_len + half_w) * (half_len + half_w):
			continue
		var t: Vector3 = ramp["tangent"]
		var right: Vector3 = Vector3.UP.cross(t).normalized()
		var along: float = d.dot(t)
		var across: float = absf(d.dot(right))
		if absf(along) <= half_len and across <= half_w:
			return ramp
	return {}

func get_powerup_buoys() -> Array[Dictionary]:
	if _buoys_cache.is_empty():
		for i: int in BUOY_SPECS.size():
			var sp: Array = BUOY_SPECS[i]
			var s_pos: float = float(sp[0])
			var lat_m: float = float(sp[1])
			# v0.4.1: specs are in metres from the centreline; expose normalised lat for the meshes.
			var lat: float = lat_m / maxf(half_width_at_s(s_pos), 1.0)
			_buoys_cache.append({
				"index": i,
				"s": s_pos,
				"lat": lat,
				"lat_m": lat_m,
				"radius": float(sp[2]),
				"item_id": int(sp[3]),
				"station": int(sp[4]),
				"pair": bool(sp[5]),
				"pos": point_at(s_pos, lat),
			})
	return _buoys_cache

func get_river_mines() -> Array[Dictionary]:
	if _mines_cache.is_empty():
		for i: int in MINE_SPECS.size():
			var sp: Array = MINE_SPECS[i]
			var s_pos: float = float(sp[0])
			var lat: float = float(sp[1])
			_mines_cache.append({
				"index": i,
				"s": s_pos,
				"lat": lat,
				"radius": float(sp[2]),
				"pos": point_at(s_pos, lat),
			})
	return _mines_cache

# ---------------------------------------------------------------------------------------------
# v0.2.1 Tidal Bore Wave (Greg, 22 Dec 2026): "at least 1 tidal bore wave to negotiate on the Thames"
# ---------------------------------------------------------------------------------------------
## Deterministic upstream-travelling tidal bore. Starts at BORE_START_S and rolls UPSTREAM
## (decreasing s) at BORE_SPEED m/s, wrapping from BORE_MIN_S back to BORE_MAX_S so every racer
## meets at least one bore during a normal ~70-90 s descent.
const BORE_START_S: float = 1350.0
const BORE_SPEED: float = 14.0
const BORE_MIN_S: float = -40.0
const BORE_MAX_S_PAD: float = 90.0
## Full width (m) of the crest band along the centreline.
const BORE_BAND_M: float = 20.0
## Crest height above the normal water surface (m).
const BORE_CREST_HEIGHT: float = 2.4
## Extra turbulence at the crest.
const BORE_TURBULENCE: float = 0.55
## Peak upstream surge speed (m/s) felt by boats inside the band.
const BORE_SURGE_SPEED: float = 5.5

func bore_max_s() -> float:
	return _length + BORE_MAX_S_PAD

## Centreline distance (m) of the bore crest at a simulation tick.
func bore_s_at_tick(tick: int) -> float:
	var span: float = bore_max_s() - BORE_MIN_S
	var travelled: float = BORE_SPEED * float(maxi(tick, 0)) * GameConfig.TICK_DT
	return BORE_MIN_S + fposmod(BORE_START_S - travelled - BORE_MIN_S, span)

## 0..1 crest profile at centreline distance s (1 at the crest, 0 outside the band).
func bore_strength_at(s: float, tick: int) -> float:
	var half: float = BORE_BAND_M * 0.5
	var d: float = s - bore_s_at_tick(tick)
	if absf(d) >= half:
		return 0.0
	return 0.5 * (1.0 + cos(PI * d / half))

## Signed gap (m) from a boat at progress_s to the bore crest: positive = bore is downstream
## (ahead of a boat racing downstream). Accounts for the wrap-around.
func bore_gap_ahead(progress_s: float, tick: int) -> float:
	var span: float = bore_max_s() - BORE_MIN_S
	var d: float = bore_s_at_tick(tick) - progress_s
	if d < -span * 0.5:
		d += span
	elif d > span * 0.5:
		d -= span
	return d

## Upstream surge velocity (world space) felt at a position; zero outside the band.
func bore_surge_at(rs: RiverSample, tick: int) -> Vector3:
	if rs == null or not rs.in_river:
		return Vector3.ZERO
	var b: float = bore_strength_at(rs.progress_s, tick)
	if b <= 0.0:
		return Vector3.ZERO
	return -rs.tangent * BORE_SURGE_SPEED * b

## v0.3.3: Solid oriented river pier colliders for Barnes Railway Bridge & Hammersmith Bridge,
## matching the exact visual pier coordinates in ThamesRiverMesh 1:1.
func get_bridge_piers() -> Array:
	var out: Array = []
	var bridges: PackedFloat32Array = get_bridge_positions_s()
	var specs: Array = [
		[0, 0.44, 1.85, 6.2],
		[1, 0.66, 2.35, 6.5],
	]
	for sp: Array in specs:
		var bi: int = int(sp[0])
		if bi >= bridges.size():
			continue
		var bs: float = bridges[bi]
		var lat_abs: float = float(sp[1])
		var hx: float = float(sp[2])
		var hz: float = float(sp[3])
		var c: Vector3 = point_at(bs, 0.0)
		var tan_v: Vector3 = (point_at(minf(bs + 1.0, _length), 0.0) - point_at(maxf(bs - 1.0, 0.0), 0.0))
		tan_v.y = 0.0
		tan_v = tan_v.normalized() if tan_v.length_squared() > 1e-6 else Vector3.FORWARD
		var right_v: Vector3 = tan_v.cross(Vector3.UP).normalized()
		var hw: float = half_width_at_s(bs)
		for side: float in [-1.0, 1.0]:
			var p_pos: Vector3 = c + right_v * (side * hw * lat_abs)
			out.append({
				"pos": p_pos,
				"tangent": tan_v,
				"right": right_v,
				"half_x": hx,
				"half_z": hz,
				"s": bs,
				"lat": side * lat_abs,
			})
	return out
