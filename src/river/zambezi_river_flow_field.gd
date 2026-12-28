## Zambezi Gorge — Deterministic whitewater canyon river flow field (v0.3.0, src/river/).
## Features sharper, tighter S-bends than The Thames, faster whitewater flow,
## 2 dramatic Waterfalls with real vertical elevation drops, 4 spinning Whirlpools
## (outer-rim slingshot boost + centre vortex turbulence/pull), 3 Whitewater Rapids zones
## (+45% surging flow + choppy wave bounce + high turbulence), plus floating Power-Up Buoys,
## Spiked River Mines, and Jump Ramps.
class_name ZambeziRiverFlowField
extends RiverFlowField

const COURSE_ID: String = "zambezi"
const COURSE_DATA_VERSION: int = 1

## Tighter, sharper canyon S-bends (~1,820 m point-to-point).
const CONTROL_POINTS: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(13.8, -75.7),
	Vector2(-65.4, -144.5),
	Vector2(44.7, -220.2),
	Vector2(99.8, -295.8),
	Vector2(103.2, -385.3),   # Waterfall 1 chute around s ~ 520 m
	Vector2(27.5, -467.8),
	Vector2(-79.1, -522.9),
	Vector2(-31.0, -612.3),
	Vector2(79.1, -660.5),
	Vector2(17.2, -743.0),
	Vector2(-65.4, -805.0),
	Vector2(-72.2, -894.4), # Waterfall 2 chute around s ~ 1220 m
	Vector2(10.3, -970.1),
	Vector2(86.0, -1032.0),
	Vector2(-10.3, -1107.7),
	Vector2(-72.2, -1183.4),
	Vector2(-24.1, -1265.9),
]

const HALF_WIDTH_NORMAL: float = 21.0
const HALF_WIDTH_GORGE: float = 16.0
const SAMPLE_SPACING: float = 1.0
const CURVATURE_SMOOTH_RADIUS: int = 5
const BEND_EDGE_LATERAL: float = 0.85

## Faster whitewater base flow than The Thames (4.6 -> 5.6 m/s).
const BASE_FLOW: float = 5.6
const OUTER_GAIN: float = 0.88
const INNER_LOSS: float = 0.60
const BEND_CURVATURE_SCALE: float = 135.0
const EDDY_THRESHOLD: float = 0.62
const EDDY_MAX_UPSTREAM: float = 0.14
const NARROW_GAIN: float = 0.38

const RIPPLE_AMPLITUDE: float = 0.08
const RIPPLE_TICK_AMPLITUDE: float = 0.045

const TURB_BASE: float = 0.09
const TURB_BEND: float = 0.30
const TURB_EDDY: float = 0.18

## Elevation constants: starts high in the gorge and drops ~20 m across two waterfalls.
const START_ELEVATION_M: float = 22.0
const GENTLE_SLOPE_PER_M: float = 0.0011

## 2 Dramatic Waterfalls: [s_lip, drop_m, drop_len_m, name]
const WATERFALL_SPECS: Array = [
	[520.0, 9.0, 18.0, "Devil's Chute"],
	[1220.0, 11.0, 20.0, "Thunder Falls"],
]

## 4 Spinning Whirlpools: [s, signed_lat, radius_m, spin_dir (+1 CCW / -1 CW)]
const WHIRLPOOL_SPECS: Array = [
	[290.0, -0.18, 10.0, 1.0],
	[780.0, 0.22, 10.5, -1.0],
	[1040.0, -0.20, 10.0, 1.0],
	[1520.0, 0.15, 10.5, -1.0],
]


## v0.3.2: 3 rocky/sandy side shoals in calmer side eddies (clear of waterfalls & whirlpools).
## [s_start, s_end, side (+1 right bank / -1 left bank), lat_inner (0..1), name]
const SHALLOW_ZONES: Array = [
	[380.0, 455.0, 1.0, 0.40, "Batoka Gravel Bar"],
	[870.0, 955.0, -1.0, 0.40, "Gorge Sandbank"],
	[1355.0, 1435.0, 1.0, 0.40, "Lower Shoal"],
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

## 3 Whitewater Rapids Zones: [s_start, s_end, name]
const RAPIDS_SPECS: Array = [
	[140.0, 360.0, "Batoka Rapid"],
	[660.0, 950.0, "Stairway to Heaven"],
	[1360.0, 1660.0, "Devil's Toilet Bowl"],
]

## 6 Jump Ramps: [s, signed_lat, half_width_m, length_m, launch_vy]
const RAMP_SPECS: Array = [
	[185.0, 0.22, 3.8, 10.0, 9.4],
	[425.0, -0.15, 3.8, 10.5, 9.8],
	[710.0, -0.25, 3.8, 10.5, 9.8],
	[965.0, 0.20, 3.8, 10.5, 10.0],
	[1415.0, -0.22, 3.8, 10.5, 10.2],
	[1640.0, 0.12, 3.8, 10.0, 9.6],
]

## v0.4.1: fewer stations (9) with 4 side-by-side PAIRS; 13 buoys total. Pair buoys share the
## exact same s and sit +/-4.0 m either side of the centreline.
## [s, signed_lat_m (metres from centreline), radius_m, display_item_id, station_id, is_pair]
const BUOY_SPECS: Array = [
	[90.0, 2.0, 2.2, VesselState.ITEM_ENERGY_DRINK, 0, false],
	[240.0, -4.0, 2.2, VesselState.ITEM_CANNON, 1, true],
	[240.0, 4.0, 2.2, VesselState.ITEM_ANCHOR, 1, true],
	[470.0, -2.0, 2.2, VesselState.ITEM_OUTBOARD_MOTOR, 2, false],
	[640.0, -4.0, 2.2, VesselState.ITEM_HUMPBACK_WHALE, 3, true],
	[640.0, 4.0, 2.2, VesselState.ITEM_SHARK_ATTACK, 3, true],
	[820.0, 2.0, 2.2, VesselState.ITEM_CANNON, 4, false],
	[1000.0, -4.0, 2.2, VesselState.ITEM_OUTBOARD_MOTOR, 5, true],
	[1000.0, 4.0, 2.2, VesselState.ITEM_ENERGY_DRINK, 5, true],
	[1150.0, -2.0, 2.2, VesselState.ITEM_ANCHOR, 6, false],
	[1330.0, -4.0, 2.2, VesselState.ITEM_HUMPBACK_WHALE, 7, true],
	[1330.0, 4.0, 2.2, VesselState.ITEM_CANNON, 7, true],
	[1600.0, 2.0, 2.2, VesselState.ITEM_SHARK_ATTACK, 8, false],
]

## 10 Floating Spiked River Mines: [s, signed_lat, radius_m]
const MINE_SPECS: Array = [
	[155.0, 0.15, 2.2],
	[335.0, -0.10, 2.2],
	[455.0, -0.28, 2.2],
	[645.0, 0.25, 2.2],
	[835.0, -0.24, 2.2],
	[990.0, 0.12, 2.2],
	[1135.0, -0.20, 2.2],
	[1355.0, -0.15, 2.2],
	[1490.0, 0.26, 2.2],
	[1680.0, -0.12, 2.2],
]

var _pts: PackedVector3Array = PackedVector3Array()
var _s: PackedFloat32Array = PackedFloat32Array()
var _tan: PackedVector3Array = PackedVector3Array()
var _curv: PackedFloat32Array = PackedFloat32Array()
var _half_w: PackedFloat32Array = PackedFloat32Array()
var _length: float = 0.0
var _hash: int = 0
var _grid: Dictionary = {}

const GRID_CELL: float = 16.0
const GRID_SEARCH_RADIUS_CELLS: int = 3
const GRID_TRUST_DISTANCE: float = GRID_CELL * float(GRID_SEARCH_RADIUS_CELLS)

var _waterfalls_cache: Array[Dictionary] = []
var _whirlpools_cache: Array[Dictionary] = []
var _rapids_cache: Array[Dictionary] = []
var _ramps_cache: Array[Dictionary] = []
var _buoys_cache: Array[Dictionary] = []
var _mines_cache: Array[Dictionary] = []

func _init() -> void:
	_build()
	_build_grid()
	_hash = _compute_hash()

func _build() -> void:
	var dense: PackedVector2Array = _sample_catmull_rom(CONTROL_POINTS, 24)
	var resampled: PackedVector2Array = _resample_by_arclength(dense, SAMPLE_SPACING)
	var n: int = resampled.size()
	_pts.resize(n)
	_s.resize(n)
	_tan.resize(n)
	_curv.resize(n)
	_half_w.resize(n)

	for i: int in range(n):
		var p2: Vector2 = resampled[i]
		_s[i] = 0.0 if i == 0 else _s[i - 1] + resampled[i - 1].distance_to(p2)
		var elev: float = water_elevation_at_s(_s[i])
		_pts[i] = Vector3(p2.x, elev, p2.y)
	_length = _s[n - 1]

	for i: int in range(n):
		var a: Vector3 = _pts[maxi(i - 1, 0)]
		var b: Vector3 = _pts[mini(i + 1, n - 1)]
		var d: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z)
		_tan[i] = d.normalized() if d.length_squared() > 1e-12 else Vector3.FORWARD

	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(n)
	for i: int in range(n):
		var ia: int = maxi(i - 1, 0)
		var ib: int = mini(i + 1, n - 1)
		var ha: float = _left_heading(_tan[ia])
		var hb: float = _left_heading(_tan[ib])
		var dh: float = wrapf(hb - ha, -PI, PI)
		var ds: float = _s[ib] - _s[ia]
		raw[i] = 0.0 if ds <= 1e-6 else dh / ds
	var sm: PackedFloat32Array = _smooth(raw, CURVATURE_SMOOTH_RADIUS)
	for i: int in range(n):
		_curv[i] = sm[i]
		_half_w[i] = _width_profile(_s[i])

## Smooth deterministic water elevation (m) along the gorge, including both waterfall drops.
func water_elevation_at_s(s: float) -> float:
	var h: float = START_ELEVATION_M - GENTLE_SLOPE_PER_M * maxf(s, 0.0)
	for sp: Array in WATERFALL_SPECS:
		var wf_s: float = float(sp[0])
		var drop_m: float = float(sp[1])
		var drop_len: float = float(sp[2])
		if s > wf_s:
			var u: float = clampf((s - wf_s) / maxf(drop_len, 1.0), 0.0, 1.0)
			# Steep smoothstep drop profile (clean lip -> plunge -> pool).
			var smooth_u: float = u * u * (3.0 - 2.0 * u)
			h -= drop_m * smooth_u
	return h

func _sample_catmull_rom(ctrl: Array[Vector2], per_segment: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var m: int = ctrl.size()
	for seg: int in range(m - 1):
		var p0: Vector2 = ctrl[maxi(seg - 1, 0)]
		var p1: Vector2 = ctrl[seg]
		var p2: Vector2 = ctrl[seg + 1]
		var p3: Vector2 = ctrl[mini(seg + 2, m - 1)]
		var t0: float = 0.0
		var t1: float = t0 + sqrt(maxf(p0.distance_to(p1), 1e-6))
		var t2: float = t1 + sqrt(maxf(p1.distance_to(p2), 1e-6))
		var t3: float = t2 + sqrt(maxf(p2.distance_to(p3), 1e-6))
		var steps: int = per_segment if seg < m - 2 else per_segment + 1
		for k: int in range(steps):
			var t: float = lerpf(t1, t2, float(k) / float(per_segment))
			var a1: Vector2 = _lerp2(p0, p1, t0, t1, t)
			var a2: Vector2 = _lerp2(p1, p2, t1, t2, t)
			var a3: Vector2 = _lerp2(p2, p3, t2, t3, t)
			var b1: Vector2 = _lerp2(a1, a2, t0, t2, t)
			var b2: Vector2 = _lerp2(a2, a3, t1, t3, t)
			out.append(_lerp2(b1, b2, t1, t2, t))
	return out

static func _lerp2(a: Vector2, b: Vector2, ta: float, tb: float, t: float) -> Vector2:
	if absf(tb - ta) < 1e-9:
		return a
	return a.lerp(b, (t - ta) / (tb - ta))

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
	for k: int in range(count + 1):
		var target: float = minf(float(k) * spacing, total)
		while j < cum.size() - 2 and cum[j + 1] < target:
			j += 1
		var seg_len: float = cum[j + 1] - cum[j]
		var u: float = 0.0 if seg_len <= 0.0 else clampf((target - cum[j]) / seg_len, 0.0, 1.0)
		out.append(pts[j].lerp(pts[j + 1], u))
	if out[out.size() - 1].distance_to(pts[pts.size() - 1]) > 0.01:
		out.append(pts[pts.size() - 1])
	return out

static func _left_heading(t: Vector3) -> float:
	return atan2(-t.x, -t.z)

func _smooth(src: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var n: int = src.size()
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	for i: int in range(n):
		var sum: float = 0.0
		var wsum: float = 0.0
		for k: int in range(-radius, radius + 1):
			var j: int = clampi(i + k, 0, n - 1)
			var w: float = float(radius + 1 - absi(k))
			sum += src[j] * w
			wsum += w
		out[i] = sum / wsum
	return out

func _width_profile(s: float) -> float:
	var hw: float = HALF_WIDTH_NORMAL
	# Narrow canyon pinch around waterfalls and rapids!
	for sp: Array in WATERFALL_SPECS:
		var wf_s: float = float(sp[0])
		var d: float = absf(s - wf_s)
		if d < 35.0:
			var f: float = 0.5 * (1.0 + cos(PI * d / 35.0))
			hw = minf(hw, lerpf(HALF_WIDTH_NORMAL, HALF_WIDTH_GORGE, f))
	return hw

func _cell_key(x: float, z: float) -> int:
	var cx: int = int(floor(x / GRID_CELL))
	var cz: int = int(floor(z / GRID_CELL))
	return (cx + 32768) * 65536 + (cz + 32768)

func _build_grid() -> void:
	_grid.clear()
	for i: int in range(_pts.size() - 1):
		var mid: Vector3 = (_pts[i] + _pts[i + 1]) * 0.5
		var key: int = _cell_key(mid.x, mid.z)
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var bucket: PackedInt32Array = _grid[key]
		bucket.append(i)
		_grid[key] = bucket

func sample_at(pos: Vector3) -> RiverSample:
	return _sample(pos, -1)

func sample_at_tick(pos: Vector3, tick: int) -> RiverSample:
	return _sample(pos, tick)

func sample_at_near_s(pos: Vector3, s_hint: float, tick: int = -1) -> RiverSample:
	var n_seg: int = _pts.size() - 1
	var ci: int = clampi(int(round(clampf(s_hint, 0.0, _length) / SAMPLE_SPACING)), 0, n_seg - 1)
	var lo: int = maxi(ci - 6, 0)
	var hi: int = mini(ci + 6, n_seg - 1)
	var px: float = pos.x
	var pz: float = pos.z
	var best_i: int = -1
	var best_t: float = 0.0
	var best_d2: float = INF
	for idx: int in range(lo, hi + 1):
		var a: Vector3 = _pts[idx]
		var b: Vector3 = _pts[idx + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var ab2: float = abx * abx + abz * abz
		var t: float = 0.0 if ab2 <= 1e-12 else clampf(((px - a.x) * abx + (pz - a.z) * abz) / ab2, 0.0, 1.0)
		var dx: float = px - (a.x + abx * t)
		var dz: float = pz - (a.z + abz * t)
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_i = idx
			best_t = t
	if best_i < 0 or best_d2 > GRID_TRUST_DISTANCE * GRID_TRUST_DISTANCE or (best_i == lo and lo > 0) or (best_i == hi and hi < n_seg - 1):
		return _sample(pos, tick)
	return _sample_from_closest(pos, tick, Vector3(float(best_i), best_t, best_d2))

func get_length() -> float:
	return _length

func is_loop() -> bool:
	return false

func course_hash() -> int:
	return _hash

func _closest(pos: Vector3) -> Vector3:
	var cx: int = int(floor(pos.x / GRID_CELL))
	var cz: int = int(floor(pos.z / GRID_CELL))
	var candidates: PackedInt32Array = PackedInt32Array()
	for dx: int in range(-GRID_SEARCH_RADIUS_CELLS, GRID_SEARCH_RADIUS_CELLS + 1):
		for dz: int in range(-GRID_SEARCH_RADIUS_CELLS, GRID_SEARCH_RADIUS_CELLS + 1):
			var key: int = (cx + dx + 32768) * 65536 + (cz + dz + 32768)
			if _grid.has(key):
				candidates.append_array(_grid[key])
	var best: Vector3 = _search(pos, candidates)
	if best.x < 0.0 or best.z > GRID_TRUST_DISTANCE * GRID_TRUST_DISTANCE:
		var all_ids: PackedInt32Array = PackedInt32Array()
		all_ids.resize(_pts.size() - 1)
		for i: int in range(_pts.size() - 1):
			all_ids[i] = i
		best = _search(pos, all_ids)
	return best

func _search(pos: Vector3, candidates: PackedInt32Array) -> Vector3:
	var best_i: int = -1
	var best_t: float = 0.0
	var best_d2: float = INF
	var px: float = pos.x
	var pz: float = pos.z
	for idx: int in candidates:
		var a: Vector3 = _pts[idx]
		var b: Vector3 = _pts[idx + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var ab2: float = abx * abx + abz * abz
		var t: float = 0.0
		if ab2 > 1e-12:
			t = clampf(((px - a.x) * abx + (pz - a.z) * abz) / ab2, 0.0, 1.0)
		var qx: float = a.x + abx * t
		var qz: float = a.z + abz * t
		var d2: float = (px - qx) * (px - qx) + (pz - qz) * (pz - qz)
		if d2 < best_d2:
			best_d2 = d2
			best_i = idx
			best_t = t
	return Vector3(float(best_i), best_t, best_d2)

## Returns 0..1 intensity of whitewater rapids at progress distance s.
## v0.5.0 Intermittent strong current sections on Zambezi: [center_s, half_len_m, center_lat, half_lat].
const ZAMBEZI_STRONG_ZONES: Array = [
	[115.0, 52.0, 0.0, 0.65],
	[340.0, 55.0, 0.12, 0.65],
	[575.0, 54.0, -0.15, 0.65],
	[810.0, 56.0, 0.05, 0.65],
	[1060.0, 55.0, 0.15, 0.65],
	[1310.0, 56.0, -0.10, 0.65],
	[1560.0, 55.0, 0.0, 0.65],
	[1805.0, 55.0, 0.0, 0.65],
]

func strong_current_factor_at(s: float, lat: float = 0.0) -> float:
	var best: float = 0.0
	for z: Array in ZAMBEZI_STRONG_ZONES:
		var ds: float = absf(s - float(z[0])) / float(z[1])
		if ds >= 1.0:
			continue
		var dl: float = absf(lat - float(z[2])) / float(z[3])
		if dl >= 1.0:
			continue
		var w_s: float = 0.5 + 0.5 * cos(PI * ds)
		var w_l: float = 0.5 + 0.5 * cos(PI * dl)
		best = maxf(best, w_s * w_l)
	return best

func rapids_intensity_at(s: float) -> float:
	var best: float = 0.0
	for sp: Array in RAPIDS_SPECS:
		var s0: float = float(sp[0])
		var s1: float = float(sp[1])
		if s >= s0 - 15.0 and s <= s1 + 15.0:
			var ramp_in: float = clampf((s - (s0 - 15.0)) / 25.0, 0.0, 1.0)
			var ramp_out: float = clampf(((s1 + 15.0) - s) / 25.0, 0.0, 1.0)
			best = maxf(best, minf(ramp_in, ramp_out))
	return best

func _sample(pos: Vector3, tick: int) -> RiverSample:
	return _sample_from_closest(pos, tick, _closest(pos))

func _sample_from_closest(pos: Vector3, tick: int, hit: Vector3) -> RiverSample:
	var i: int = int(hit.x)
	var t: float = hit.y
	var j: int = mini(i + 1, _pts.size() - 1)

	var center: Vector3 = _pts[i].lerp(_pts[j], t)
	var s: float = lerpf(_s[i], _s[j], t)
	var tangent: Vector3 = _tan[i].lerp(_tan[j], t)
	tangent.y = 0.0
	tangent = tangent.normalized() if tangent.length_squared() > 1e-12 else _tan[i]
	var curv: float = lerpf(_curv[i], _curv[j], t)
	var half_w: float = lerpf(_half_w[i], _half_w[j], t)

	var right: Vector3 = Vector3.UP.cross(tangent).normalized()
	var dx: float = pos.x - center.x
	var dz: float = pos.z - center.z
	var lat_m: float = dx * right.x + dz * right.z
	var signed_lat: float = lat_m / half_w
	var bank_dist: float = half_w - absf(lat_m)
	var in_river: bool = bank_dist >= 0.0

	var clamped_lat: float = clampf(signed_lat, -1.0, 1.0)
	var edge_norm: float = clampf(clamped_lat / BEND_EDGE_LATERAL, -1.0, 1.0)
	var bend_strength: float = clampf(absf(curv) * BEND_CURVATURE_SCALE, 0.0, 1.0)
	var outer_side: float = (1.0 if curv >= 0.0 else -1.0) * edge_norm

	# --- v0.5.0 Intermittent Strong Currents (calmer pools ~0.45x base separated by fast dark-blue stretches) ---
	var inter_strong: float = strong_current_factor_at(s, clamped_lat)
	var speed_mult: float = 0.45 + 1.30 * inter_strong
	if outer_side >= 0.0:
		speed_mult += OUTER_GAIN * bend_strength * outer_side
	else:
		speed_mult = maxf(speed_mult - INNER_LOSS * bend_strength * (-outer_side), 0.0)
		if bend_strength > 0.35 and (-outer_side) > EDDY_THRESHOLD:
			var eddy_f: float = ((-outer_side) - EDDY_THRESHOLD) / (1.0 - EDDY_THRESHOLD)
			speed_mult = minf(speed_mult, lerpf(0.20, -EDDY_MAX_UPSTREAM, eddy_f * bend_strength))

	var narrow_factor: float = clampf((HALF_WIDTH_NORMAL - half_w) / maxf(HALF_WIDTH_NORMAL - HALF_WIDTH_GORGE, 1.0), 0.0, 1.0)
	speed_mult += NARROW_GAIN * narrow_factor

	# --- Whitewater Rapids surge (+55% extra downstream flow!) ---
	var rap: float = rapids_intensity_at(s)
	speed_mult += 0.55 * rap

	# --- Waterfall lip acceleration ---
	var wf_boost: float = 0.0
	for wf: Array in WATERFALL_SPECS:
		var wf_s: float = float(wf[0])
		var drop_len: float = float(wf[2])
		if s >= wf_s - 18.0 and s <= wf_s + drop_len + 12.0:
			wf_boost = maxf(wf_boost, 0.55)
	speed_mult += wf_boost

	# Soft bank drag
	var wall_drag: float = clampf(1.0 - 0.15 * pow(absf(clamped_lat), 4.0), 0.85, 1.0)
	speed_mult *= wall_drag

	var sh: float = shallow_factor_at_slat(s, signed_lat) if in_river else 0.0
	if sh > 0.001:
		speed_mult *= lerpf(1.0, 0.30, sh)
	var flow_vel: Vector3 = tangent * (BASE_FLOW * speed_mult)
	var turb: float = TURB_BASE + TURB_BEND * bend_strength * absf(clamped_lat) + 0.55 * rap
	if outer_side < 0.0 and (-outer_side) > EDDY_THRESHOLD:
		turb += TURB_EDDY * bend_strength
	if wf_boost > 0.0:
		turb += 0.40

	# --- Water surface height (elevation + ripples + choppy rapids waves) ---
	var h: float = water_elevation_at_s(s)
	h += RIPPLE_AMPLITUDE * sin(s * 0.24 + lat_m * 0.42) * (0.5 + 0.5 * turb)
	if rap > 0.01:
		var t_phase: float = float(maxi(tick, 0)) * (TAU / 60.0) * 1.4
		h += 0.24 * rap * (sin(s * 0.55 - t_phase) * 0.65 + cos(lat_m * 0.75 + t_phase * 0.8) * 0.35)
	if tick >= 0:
		var phase: float = float(tick) * (TAU / 60.0) * 0.8
		h += RIPPLE_TICK_AMPLITUDE * sin(s * 0.38 - phase + lat_m * 0.35)

	# --- Spinning Whirlpools (outer-rim slingshot boost + centre vortex pull & turbulence!) ---
	for wp: Dictionary in get_whirlpools():
		var wp_pos: Vector3 = wp["pos"]
		var wp_r: float = float(wp["radius"])
		var spin_dir: float = float(wp["spin_dir"])
		var d_wp: Vector3 = Vector3(pos.x - wp_pos.x, 0.0, pos.z - wp_pos.z)
		var dist: float = d_wp.length()
		if dist < wp_r * 1.45:
			var r_norm: float = dist / maxf(wp_r, 0.1)
			var dir_out: Vector3 = d_wp / maxf(dist, 0.05) if dist > 0.05 else right
			var tang_v: Vector3 = Vector3(-dir_out.z, 0.0, dir_out.x) * spin_dir
			if r_norm >= 0.48:
				# v0.5.0: Strong forward current boost on the downstream-swirl side,
				# and strong opposing (negative) current on the upstream-swirl side!
				var rim_f: float = 1.0 - absf(r_norm - 0.88) / 0.58
				rim_f = clampf(rim_f, 0.0, 1.0)
				var swirl_dot: float = tang_v.dot(tangent)
				flow_vel += tang_v * (10.5 * rim_f) + tangent * (5.0 * swirl_dot * rim_f)
				turb += 0.28 * rim_f
			else:
				# Vortex centre: powerful inward suction, violent swirl, deep funnel depression & heavy capsize risk!
				var core_f: float = 1.0 - (r_norm / 0.50)
				flow_vel += (-dir_out) * (8.5 * (0.40 + 0.60 * core_f)) + tang_v * (9.2 * (0.45 + 0.55 * core_f))
				turb += 0.95 * (0.50 + 0.50 * core_f)
				h -= 1.45 * core_f

	var r: RiverSample = RiverSample.new()
	r.in_river = in_river
	r.water_height = h
	r.flow_velocity = flow_vel
	r.turbulence = clampf(turb, 0.0, 1.0)
	r.bank_distance = bank_dist
	r.signed_lateral = signed_lat
	r.progress_s = s
	r.curvature = curv
	r.nearest_center = center
	r.tangent = tangent
	r.shallow_factor = sh
	return r

func _compute_hash() -> int:
	var h: int = GameConfig.COURSE_HASH_SEED ^ 0x5A414D42  # "ZAMB"
	h = ((h * 16777619) ^ COURSE_DATA_VERSION) & 0x7FFFFFFF
	h = ((h * 16777619) ^ _pts.size()) & 0x7FFFFFFF
	for i: int in range(0, _pts.size(), 10):
		var p: Vector3 = _pts[i]
		h = ((h * 16777619) ^ int(round(p.x * 100.0))) & 0x7FFFFFFF
		h = ((h * 16777619) ^ int(round(p.y * 100.0))) & 0x7FFFFFFF
		h = ((h * 16777619) ^ int(round(p.z * 100.0))) & 0x7FFFFFFF
	return h

# --- Geometry & prop accessors ---

func get_point_count() -> int:
	return _pts.size()

func get_point(i: int) -> Vector3:
	return _pts[clampi(i, 0, _pts.size() - 1)]

func get_point_s(i: int) -> float:
	return _s[clampi(i, 0, _s.size() - 1)]

func get_point_tangent(i: int) -> Vector3:
	return _tan[clampi(i, 0, _tan.size() - 1)]

func get_point_curvature(i: int) -> float:
	return _curv[clampi(i, 0, _curv.size() - 1)]

func get_point_half_width(i: int) -> float:
	return _half_w[clampi(i, 0, _half_w.size() - 1)]

func point_at(s: float, signed_lat: float) -> Vector3:
	var clamped_s: float = clampf(s, 0.0, _length)
	var idx_f: float = clamped_s / SAMPLE_SPACING
	var i: int = clampi(int(floor(idx_f)), 0, _pts.size() - 2)
	var seg_ds: float = _s[i + 1] - _s[i]
	var t: float = 0.0 if seg_ds <= 1e-6 else clampf((clamped_s - _s[i]) / seg_ds, 0.0, 1.0)
	var c: Vector3 = _pts[i].lerp(_pts[i + 1], t)
	var tan_v: Vector3 = _tan[i].lerp(_tan[i + 1], t).normalized()
	var hw: float = lerpf(_half_w[i], _half_w[i + 1], t)
	var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
	var p: Vector3 = c + right * (signed_lat * hw)
	p.y = water_elevation_at_s(clamped_s)
	return p

func tangent_at_s(s: float) -> Vector3:
	var clamped_s: float = clampf(s, 0.0, _length)
	var i: int = clampi(int(floor(clamped_s / SAMPLE_SPACING)), 0, _pts.size() - 2)
	var seg_ds: float = _s[i + 1] - _s[i]
	var t: float = 0.0 if seg_ds <= 1e-6 else clampf((clamped_s - _s[i]) / seg_ds, 0.0, 1.0)
	return _tan[i].lerp(_tan[i + 1], t).normalized()

func half_width_at_s(s: float) -> float:
	var clamped_s: float = clampf(s, 0.0, _length)
	var i: int = clampi(int(floor(clamped_s / SAMPLE_SPACING)), 0, _pts.size() - 2)
	var seg_ds: float = _s[i + 1] - _s[i]
	var t: float = 0.0 if seg_ds <= 1e-6 else clampf((clamped_s - _s[i]) / seg_ds, 0.0, 1.0)
	return lerpf(_half_w[i], _half_w[i + 1], t)

func make_course_config() -> CourseConfig:
	var cfg: CourseConfig = CourseConfig.new()
	cfg.course_id = COURSE_ID
	cfg.display_name = "Zambezi Gorge"
	cfg.is_loop = false
	cfg.course_length_m = _length
	cfg.section_count = 3
	cfg.section_boundaries_s = PackedFloat32Array([_length / 3.0, _length * 2.0 / 3.0])
	return cfg

func get_waterfalls() -> Array[Dictionary]:
	if _waterfalls_cache.is_empty():
		for i: int in WATERFALL_SPECS.size():
			var sp: Array = WATERFALL_SPECS[i]
			var s_lip: float = float(sp[0])
			var drop_m: float = float(sp[1])
			var drop_len: float = float(sp[2])
			var t: Vector3 = tangent_at_s(s_lip)
			_waterfalls_cache.append({
				"index": i,
				"s": s_lip,
				"drop_m": drop_m,
				"drop_len": drop_len,
				"name": str(sp[3]),
				"lip_pos": point_at(s_lip, 0.0),
				"pool_pos": point_at(s_lip + drop_len, 0.0),
				"half_width": half_width_at_s(s_lip),
				"tangent": t,
			})
	return _waterfalls_cache

## Returns the waterfall Dictionary if world pos is right on a waterfall launch lip, else {}.
func sample_waterfall_lip(pos: Vector3) -> Dictionary:
	for wf: Dictionary in get_waterfalls():
		var lip_pos: Vector3 = wf["lip_pos"]
		var d: Vector3 = pos - lip_pos
		d.y = 0.0
		var hw: float = float(wf["half_width"])
		if d.length_squared() > (hw + 12.0) * (hw + 12.0):
			continue
		var t: Vector3 = wf["tangent"]
		var right: Vector3 = Vector3.UP.cross(t).normalized()
		var along: float = d.dot(t)
		var across: float = absf(d.dot(right))
		if along >= -3.0 and along <= 5.0 and across <= hw + 1.0:
			return wf
	return {}

func get_whirlpools() -> Array[Dictionary]:
	if _whirlpools_cache.is_empty():
		for i: int in WHIRLPOOL_SPECS.size():
			var sp: Array = WHIRLPOOL_SPECS[i]
			var s_pos: float = float(sp[0])
			var lat: float = float(sp[1])
			_whirlpools_cache.append({
				"index": i,
				"s": s_pos,
				"lat": lat,
				"radius": float(sp[2]),
				"spin_dir": float(sp[3]),
				"pos": point_at(s_pos, lat),
			})
	return _whirlpools_cache

func get_rapids_zones() -> Array[Dictionary]:
	if _rapids_cache.is_empty():
		for i: int in RAPIDS_SPECS.size():
			var sp: Array = RAPIDS_SPECS[i]
			_rapids_cache.append({
				"index": i,
				"s_start": float(sp[0]),
				"s_end": float(sp[1]),
				"name": str(sp[2]),
			})
	return _rapids_cache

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

## Returns whirlpool interaction zone at world position:
##   {"zone": "none"|"rim"|"core", "intensity": float, "spin_dir": float, "center": Vector3, "radius": float}
func sample_whirlpool_zone(pos: Vector3) -> Dictionary:
	for wp: Dictionary in get_whirlpools():
		var wp_pos: Vector3 = wp["pos"]
		var wp_r: float = float(wp["radius"])
		var spin_dir: float = float(wp["spin_dir"])
		var d_wp: Vector3 = Vector3(pos.x - wp_pos.x, 0.0, pos.z - wp_pos.z)
		var dist: float = d_wp.length()
		if dist < wp_r * 1.45:
			var r_norm: float = dist / maxf(wp_r, 0.1)
			if r_norm < 0.50:
				var core_f: float = clampf(1.0 - r_norm / 0.50, 0.0, 1.0)
				return {"zone": "core", "intensity": core_f, "spin_dir": spin_dir, "center": wp_pos, "radius": wp_r}
			var rim_f: float = clampf(1.0 - absf(r_norm - 0.88) / 0.58, 0.0, 1.0)
			if rim_f > 0.15:
				var dir_out: Vector3 = d_wp / maxf(dist, 0.05)
				var tang_v: Vector3 = Vector3(-dir_out.z, 0.0, dir_out.x) * spin_dir
				var river_tan: Vector3 = tangent_at_s(float(wp["s"]))
				var swirl_dn: float = tang_v.dot(river_tan)
				return {"zone": "rim", "intensity": rim_f, "spin_dir": spin_dir, "center": wp_pos, "radius": wp_r, "swirl_downstream": swirl_dn}
	return {"zone": "none", "intensity": 0.0, "spin_dir": 1.0, "center": Vector3.ZERO, "radius": 0.0}
