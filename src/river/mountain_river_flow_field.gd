## Mountain Torrent — Deterministic steep, narrow alpine gorge flow field (v0.5.5, src/river/).
## Features a noticeably narrower channel (~21-27 m wide) and steeper continuous downhill gradient
## (~90 m vertical drop over ~1,750 m) than The Thames or Zambezi Gorge.
## Signature hazards & tactical energy interplay:
##   - Intermittent fast dark-blue current tongues separated by technical boulder stretches
##   - Mid-stream boulders & rock gardens with solid deterministic collision & clean navigable gaps
##   - Two signature fallen pine tree trunks spanning most of the channel with a clean chute around them
##   - Five swirling trapping eddies (circular + centripetal flow) that hold a drifting boat in a loop
##     until the player actively paddles out
##   - Five curling whitewater standing waves that exert strong upstream holding force and build roll
##     toward a capsize if entered slowly, but can be punched cleanly through at high speed / full burst
class_name MountainRiverFlowField
extends RiverFlowField

const COURSE_ID: String = "mountain"
const COURSE_DATA_VERSION: int = 1

## Winding alpine gorge S-bends (~1,750 m point-to-point).
const CONTROL_POINTS: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(8.0, -78.0),
	Vector2(-38.0, -158.0),
	Vector2(26.0, -238.0),
	Vector2(72.0, -315.0),
	Vector2(22.0, -395.0),
	Vector2(-52.0, -470.0),
	Vector2(-18.0, -552.0),
	Vector2(56.0, -622.0),
	Vector2(82.0, -706.0),
	Vector2(18.0, -785.0),
	Vector2(-58.0, -858.0),
	Vector2(-76.0, -942.0),
	Vector2(-10.0, -1018.0),
	Vector2(62.0, -1092.0),
	Vector2(12.0, -1172.0),
	Vector2(-54.0, -1248.0),
	Vector2(-18.0, -1332.0),
]

## Noticeably narrower than Thames (25 m half-width) and Zambezi (21 m half-width).
const HALF_WIDTH_NORMAL: float = 13.5
const HALF_WIDTH_CHUTE: float = 10.5
const SAMPLE_SPACING: float = 1.0
const CURVATURE_SMOOTH_RADIUS: int = 5
const BEND_EDGE_LATERAL: float = 0.85

## Faster alpine torrent base flow (Thames 4.6, Zambezi 5.6, Mountain Torrent 6.2 m/s).
const BASE_FLOW: float = 6.2
const OUTER_GAIN: float = 0.85
const INNER_LOSS: float = 0.55
const BEND_CURVATURE_SCALE: float = 130.0
const NARROW_GAIN: float = 0.42

const RIPPLE_AMPLITUDE: float = 0.09
const RIPPLE_TICK_AMPLITUDE: float = 0.05

const TURB_BASE: float = 0.14
const TURB_BEND: float = 0.28

## Steep continuous downhill alpine descent: 95 m -> ~5 m (~90 m drop, ~5.2% average grade).
const START_ELEVATION_M: float = 95.0
const BASE_SLOPE_PER_M: float = 0.052

## Steep pitch zones: [s_start, s_end, extra_slope_per_m]
const STEEP_PITCHES: Array = [
	[160.0, 320.0, 0.022],
	[560.0, 760.0, 0.026],
	[1040.0, 1260.0, 0.024],
	[1420.0, 1620.0, 0.020],
]

## Narrow gorge chutes: [s_center, half_len_m, depth_0_to_1]
const CHUTE_ZONES: Array = [
	[280.0, 75.0, 0.85],
	[680.0, 85.0, 0.95],
	[1120.0, 85.0, 0.90],
	[1480.0, 80.0, 0.85],
]

## Intermittent strong dark-blue current tongues: [center_s, half_len_m, center_lat, half_lat]
## Spaced so skilled players ride fast tongues at 1/3 effort to recharge before standing waves / eddies.
const MOUNTAIN_STRONG_ZONES: Array = [
	[115.0, 52.0, -0.05, 0.58],
	[255.0, 52.0, 0.12, 0.55],
	[430.0, 56.0, -0.15, 0.55],
	[610.0, 54.0, 0.18, 0.55],
	[805.0, 56.0, -0.12, 0.55],
	[995.0, 54.0, 0.10, 0.55],
	[1190.0, 56.0, -0.15, 0.55],
	[1385.0, 56.0, 0.12, 0.55],
	[1585.0, 62.0, 0.0, 0.60],
]

## Mid-stream boulders & rock gardens: [s, signed_lat, radius_m, height_m]
## Every boulder leaves >= 6.5 m navigable gap for boats (collision diameter ~2.4 m).
const BOULDER_SPECS: Array = [
	# Rock Garden 1 (upper gorge)
	[170.0, -0.28, 2.3, 2.2],
	[205.0, 0.34, 2.5, 2.5],
	[238.0, -0.10, 2.1, 2.0],
	# Hero / mid-upper boulders
	[375.0, 0.32, 2.4, 2.4],
	[455.0, -0.36, 2.6, 2.6],
	# Rock Garden 2 (central gorge)
	[540.0, 0.25, 2.3, 2.3],
	[578.0, -0.30, 2.4, 2.4],
	[622.0, 0.12, 2.0, 2.1],
	[755.0, -0.32, 2.5, 2.5],
	# Rock Garden 3 (lower-mid chute)
	[895.0, 0.30, 2.4, 2.5],
	[935.0, -0.26, 2.2, 2.2],
	[980.0, 0.14, 2.1, 2.1],
	# Lower gorge boulders
	[1110.0, -0.34, 2.5, 2.6],
	[1255.0, 0.30, 2.4, 2.4],
	[1425.0, -0.24, 2.3, 2.3],
	[1515.0, 0.28, 2.4, 2.5],
]

## Two signature fallen pine trees spanning most of the narrow channel:
## [s, bank_side (-1 left / +1 right), span_fraction (0..1 of full width), trunk_radius_m, gap_lat, name]
## Bank side -1 means trunk is anchored on the left bank and extends right, leaving an open chute on the right (+gap_lat).
const FALLEN_TREE_SPECS: Array = [
	[330.0, -1.0, 0.58, 1.05, 0.68, "Upper Gorge Fallen Pine"],
	[1175.0, 1.0, 0.58, 1.05, -0.68, "Lower Chute Fallen Pine"],
]

## Five trapping eddies: [s, signed_lat, radius_m, spin_dir (+1 CCW / -1 CW), name]
## Tucked into bank coves / behind boulder pockets so drifting in traps you in a circular loop
## until you actively paddle out.
const EDDY_SPECS: Array = [
	[275.0, -0.52, 5.8, 1.0, "Pine Cove Eddy"],
	[510.0, 0.52, 6.0, -1.0, "Boulder Back-Eddy"],
	[835.0, -0.50, 6.2, 1.0, "Granite Pocket Eddy"],
	[1065.0, 0.52, 6.0, -1.0, "Spruce Bend Eddy"],
	[1370.0, -0.50, 6.0, 1.0, "Lower Gorge Eddy"],
]

## Five standing wave ridges across the channel:
## [s, half_len_m, lat_min, lat_max, crest_height_m, hold_strength, name]
## Spaced after fast dark-blue current tongues so players have energy to burst through!
const STANDING_WAVE_SPECS: Array = [
	[305.0, 4.2, -0.92, 0.92, 1.25, 1.0, "First Hydraulic"],
	[665.0, 4.4, -0.92, 0.92, 1.35, 1.05, "Chute Stopper Wave"],
	[960.0, 4.4, -0.92, 0.92, 1.35, 1.05, "Granite Pillow Wave"],
	[1295.0, 4.5, -0.92, 0.92, 1.40, 1.10, "Torrent Keeper Wave"],
	[1560.0, 4.3, -0.92, 0.92, 1.30, 1.05, "Final Dropper Wave"],
]

## 5 Jump Ramps (natural foam wave lips): [s, signed_lat, half_width_m, length_m, launch_vy]
const RAMP_SPECS: Array = [
	[140.0, 0.15, 3.0, 9.0, 9.4],
	[420.0, -0.10, 3.0, 9.5, 9.6],
	[790.0, 0.18, 3.0, 9.5, 9.8],
	[1025.0, -0.15, 3.0, 9.5, 9.8],
	[1465.0, 0.08, 3.0, 9.5, 9.8],
]

## Power-Up Buoy stations (9 stations, 4 paired = 13 buoys total, placed clear of boulders/trees).
const BUOY_STATIONS: Array = [
	[105.0, true, 0.0, VesselState.ITEM_ENERGY_DRINK, VesselState.ITEM_OUTBOARD_MOTOR],
	[245.0, false, 0.25, VesselState.ITEM_ENERGY_DRINK],
	[400.0, true, 0.0, VesselState.ITEM_HUMPBACK_WHALE, VesselState.ITEM_ANCHOR],
	[600.0, false, -0.15, VesselState.ITEM_ENERGY_DRINK],
	[780.0, true, 0.0, VesselState.ITEM_SHARK_ATTACK, VesselState.ITEM_WATER_CANNON],
	[915.0, false, -0.10, VesselState.ITEM_OUTBOARD_MOTOR],
	[1090.0, true, 0.0, VesselState.ITEM_ENERGY_DRINK, VesselState.ITEM_HUMPBACK_WHALE],
	[1270.0, false, -0.20, VesselState.ITEM_WATER_CANNON],
	[1485.0, false, -0.15, VesselState.ITEM_OUTBOARD_MOTOR],
]

## 5 Spiked River Mines in open stretches: [s, signed_lat]
const MINE_SPECS: Array = [
	[480.0, -0.12],
	[720.0, 0.24],
	[1005.0, -0.22],
	[1230.0, -0.20],
	[1445.0, 0.22],
]

## 2 Rocky gravel side shoals: [s_start, s_end, side, lat_inner, name]
const SHALLOW_ZONES: Array = [
	[460.0, 520.0, -1.0, 0.55, "Alpine Gravel Bar"],
	[1325.0, 1380.0, 1.0, 0.55, "Cobble Shelf"],
]

var _pts: PackedVector3Array = PackedVector3Array()
var _tan: PackedVector3Array = PackedVector3Array()
var _curv: PackedFloat32Array = PackedFloat32Array()
var _s: PackedFloat32Array = PackedFloat32Array()
var _half_w: PackedFloat32Array = PackedFloat32Array()
var _elev: PackedFloat32Array = PackedFloat32Array()
var _length: float = 0.0
var _hash: int = 0

var _grid: Dictionary = {}
const CELL_SIZE: float = 32.0

var _boulders: Array[Dictionary] = []
var _fallen_trees: Array[Dictionary] = []
var _eddies: Array[Dictionary] = []
var _standing_waves: Array[Dictionary] = []
var _ramps: Array[Dictionary] = []
var _buoys: Array[Dictionary] = []
var _mines: Array[Dictionary] = []

func _init() -> void:
	_build_spline()
	_build_elevation()
	_build_grid()
	_build_hazards()
	_compute_hash()

# --- Public RiverFlowField Contract -------------------------------------------

func sample_at(pos: Vector3) -> RiverSample:
	return _sample(pos, -1)

func sample_at_tick(pos: Vector3, tick: int) -> RiverSample:
	return _sample(pos, tick)

func sample_at_near_s(pos: Vector3, s_hint: float, tick: int = -1) -> RiverSample:
	if _pts.size() < 2 or s_hint < 0.0:
		return _sample(pos, tick)
	var i_c: int = clampi(int(s_hint / SAMPLE_SPACING), 0, _pts.size() - 2)
	var i_lo: int = maxi(i_c - 18, 0)
	var i_hi: int = mini(i_c + 18, _pts.size() - 2)
	var best_i: int = i_lo
	var best_t: float = 0.0
	var best_d2: float = INF
	for i: int in range(i_lo, i_hi + 1):
		var a: Vector3 = _pts[i]
		var b: Vector3 = _pts[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var ab2: float = abx * abx + abz * abz
		var t: float = clampf(((pos.x - a.x) * abx + (pos.z - a.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-8 else 0.0
		var dx: float = pos.x - (a.x + abx * t)
		var dz: float = pos.z - (a.z + abz * t)
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
			best_t = t
	if best_i == i_lo or best_i == i_hi or best_d2 > 225.0:
		return _sample(pos, tick)
	return _sample_from_closest(pos, tick, Vector3(float(best_i), best_t, best_d2))

func get_length() -> float:
	return _length

func is_loop() -> bool:
	return false

func course_hash() -> int:
	return _hash

func make_course_config() -> CourseConfig:
	var cfg: CourseConfig = CourseConfig.new()
	cfg.course_id = COURSE_ID
	cfg.display_name = "Mountain Torrent"
	cfg.is_loop = false
	cfg.section_count = 3
	cfg.course_length_m = _length - 8.0
	cfg.section_boundaries_s = PackedFloat32Array([_length * (1.0 / 3.0), _length * (2.0 / 3.0)])
	return cfg

# --- Geometry Helpers ---------------------------------------------------------

func water_elevation_at_s(s: float) -> float:
	if _elev.is_empty():
		return START_ELEVATION_M
	var sc: float = clampf(s, 0.0, _length)
	var f_idx: float = sc / SAMPLE_SPACING
	var i: int = clampi(int(floor(f_idx)), 0, _elev.size() - 2)
	var t: float = clampf(f_idx - float(i), 0.0, 1.0)
	return lerpf(_elev[i], _elev[i + 1], t)

func slope_at_s(s: float) -> float:
	var sl: float = BASE_SLOPE_PER_M
	for sp: Array in STEEP_PITCHES:
		var s0: float = float(sp[0])
		var s1: float = float(sp[1])
		if s >= s0 - 15.0 and s <= s1 + 15.0:
			var r_in: float = clampf((s - (s0 - 15.0)) / 20.0, 0.0, 1.0)
			var r_out: float = clampf(((s1 + 15.0) - s) / 20.0, 0.0, 1.0)
			sl += float(sp[2]) * minf(r_in, r_out)
	return sl

func half_width_at_s(s: float) -> float:
	var ch: float = 0.0
	for cz: Array in CHUTE_ZONES:
		var d: float = absf(s - float(cz[0])) / float(cz[1])
		if d < 1.0:
			ch = maxf(ch, float(cz[2]) * (0.5 + 0.5 * cos(PI * d)))
	return lerpf(HALF_WIDTH_NORMAL, HALF_WIDTH_CHUTE, ch)

func tangent_at_s(s: float) -> Vector3:
	var idx: int = _index_for_s(s)
	return _tan[idx]

func point_at(s: float, signed_lat: float = 0.0) -> Vector3:
	var sc: float = clampf(s, 0.0, _length)
	var idx: int = _index_for_s(sc)
	var j: int = mini(idx + 1, _pts.size() - 1)
	var seg_len: float = maxf(_s[j] - _s[idx], 1e-6)
	var t: float = clampf((sc - _s[idx]) / seg_len, 0.0, 1.0) if j > idx else 0.0
	var c: Vector3 = _pts[idx].lerp(_pts[j], t)
	var tan_v: Vector3 = _tan[idx].lerp(_tan[j], t)
	tan_v.y = 0.0
	tan_v = tan_v.normalized() if tan_v.length_squared() > 1e-12 else _tan[idx]
	var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
	var hw: float = lerpf(_half_w[idx], _half_w[j], t)
	var p: Vector3 = c + right * (signed_lat * hw)
	p.y = water_elevation_at_s(sc)
	return p

func strong_current_factor_at(s: float, lat: float = 0.0) -> float:
	var best: float = 0.0
	for z: Array in MOUNTAIN_STRONG_ZONES:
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
		var along_fade: float = minf(clampf((s - s0) / 10.0, 0.0, 1.0), clampf((s1 - s) / 10.0, 0.0, 1.0))
		var lat_fade: float = clampf((side_lat - lat_in) / maxf(0.88 - lat_in, 0.12), 0.0, 1.0)
		best = maxf(best, along_fade * smoothstep(0.0, 1.0, lat_fade))
	return best

# --- Hazard Accessors & Samplers ----------------------------------------------

func get_river_boulders() -> Array[Dictionary]:
	return _boulders

func get_fallen_trees() -> Array[Dictionary]:
	return _fallen_trees

func get_eddies() -> Array[Dictionary]:
	return _eddies

func get_standing_waves() -> Array[Dictionary]:
	return _standing_waves

func get_jump_ramps() -> Array[Dictionary]:
	return _ramps

func get_powerup_buoys() -> Array[Dictionary]:
	return _buoys

func get_river_mines() -> Array[Dictionary]:
	return _mines

func sample_ramp(pos: Vector3) -> Dictionary:
	for r: Dictionary in _ramps:
		var rp: Vector3 = r["pos"]
		var d: Vector3 = pos - rp
		d.y = 0.0
		var tan_v: Vector3 = r["tangent"]
		var right: Vector3 = r["right"]
		var along: float = d.dot(tan_v)
		var across: float = absf(d.dot(right))
		var half_l: float = float(r["length_m"]) * 0.5
		if absf(along) <= half_l and across <= float(r["half_width_m"]):
			return r
	return {}

## Samples whether pos lies inside one of the circular trapping eddies.
## Returns {"in_eddy": bool, "intensity": 0..1, "spin_dir": +1/-1, "center": Vector3,
##          "radius": float, "r_norm": float, "escape_dir": Vector3, "name": String}
func sample_eddy_zone(pos: Vector3) -> Dictionary:
	for ed: Dictionary in _eddies:
		var ep: Vector3 = ed["pos"]
		var rad: float = float(ed["radius"])
		var dx: float = pos.x - ep.x
		var dz: float = pos.z - ep.z
		var dist2: float = dx * dx + dz * dz
		var outer: float = rad * 1.18
		if dist2 < outer * outer:
			var dist: float = sqrt(dist2)
			var r_norm: float = dist / maxf(rad, 0.1)
			var intensity: float = clampf(1.0 - maxf(r_norm - 0.85, 0.0) / 0.33, 0.0, 1.0)
			return {
				"in_eddy": true,
				"intensity": intensity,
				"spin_dir": float(ed["spin_dir"]),
				"center": ep,
				"radius": rad,
				"r_norm": r_norm,
				"escape_dir": ed["escape_dir"],
				"name": String(ed["name"]),
				"s": float(ed["s"]),
			}
	return {"in_eddy": false, "intensity": 0.0}

## Samples whether pos lies inside one of the holding/capsizing standing wave ridges.
## Returns {"in_wave": bool, "intensity": 0..1, "hold_strength": float, "crest_height": float,
##          "tangent": Vector3, "right": Vector3, "s": float, "name": String}
func sample_standing_wave(pos: Vector3) -> Dictionary:
	for sw: Dictionary in _standing_waves:
		var wp: Vector3 = sw["pos"]
		var d: Vector3 = pos - wp
		d.y = 0.0
		var tan_v: Vector3 = sw["tangent"]
		var right: Vector3 = sw["right"]
		var along: float = d.dot(tan_v)
		var half_l: float = float(sw["half_len"])
		if absf(along) > half_l:
			continue
		var hw: float = float(sw["half_w"])
		var lat: float = d.dot(right) / maxf(hw, 1.0)
		if lat < float(sw["lat_min"]) or lat > float(sw["lat_max"]):
			continue
		var u: float = absf(along) / half_l
		var intensity: float = 0.5 + 0.5 * cos(PI * u)
		return {
			"in_wave": true,
			"intensity": intensity,
			"hold_strength": float(sw["hold_strength"]),
			"crest_height": float(sw["crest_height"]),
			"tangent": tan_v,
			"right": right,
			"s": float(sw["s"]),
			"name": String(sw["name"]),
		}
	return {"in_wave": false, "intensity": 0.0}

# --- Core Deterministic Flow Sampling -----------------------------------------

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

	# Intermittent dark-blue current tongues (0.58x base in technical stretches, up to ~1.88x in fast tongues)
	var inter_strong: float = strong_current_factor_at(s, clamped_lat)
	var speed_mult: float = 0.58 + 1.25 * inter_strong
	if outer_side >= 0.0:
		speed_mult += OUTER_GAIN * bend_strength * outer_side
	else:
		speed_mult = maxf(speed_mult - INNER_LOSS * bend_strength * (-outer_side), 0.12)

	var narrow_factor: float = clampf((HALF_WIDTH_NORMAL - half_w) / maxf(HALF_WIDTH_NORMAL - HALF_WIDTH_CHUTE, 1.0), 0.0, 1.0)
	speed_mult += NARROW_GAIN * narrow_factor

	# Steeper pitches accelerate the torrent
	var extra_slope: float = maxf(slope_at_s(s) - BASE_SLOPE_PER_M, 0.0)
	speed_mult += extra_slope * 12.0

	# Soft bank drag
	var wall_drag: float = clampf(1.0 - 0.16 * pow(absf(clamped_lat), 4.0), 0.84, 1.0)
	speed_mult *= wall_drag

	var sh: float = shallow_factor_at_slat(s, signed_lat) if in_river else 0.0
	if sh > 0.001:
		speed_mult *= lerpf(1.0, 0.32, sh)

	var flow_vel: Vector3 = tangent * (BASE_FLOW * speed_mult)
	var turb: float = TURB_BASE + TURB_BEND * bend_strength * absf(clamped_lat) + extra_slope * 8.0

	# Water surface height: steep continuous descent + ripples + standing wave crests
	var h: float = water_elevation_at_s(s)
	h += RIPPLE_AMPLITUDE * sin(s * 0.28 + lat_m * 0.48) * (0.5 + 0.5 * turb)
	if tick >= 0:
		var phase: float = float(tick) * (TAU / 60.0) * 0.95
		h += RIPPLE_TICK_AMPLITUDE * sin(s * 0.42 - phase + lat_m * 0.38)

	# --- Trapping Eddies: circular orbital + centripetal restoring flow field ---
	for ed: Dictionary in _eddies:
		var ep: Vector3 = ed["pos"]
		var rad: float = float(ed["radius"])
		var d_ed: Vector3 = Vector3(pos.x - ep.x, 0.0, pos.z - ep.z)
		var dist: float = d_ed.length()
		var outer: float = rad * 1.18
		if dist < outer:
			var r_norm: float = dist / maxf(rad, 0.1)
			var blend: float = clampf(1.0 - maxf(r_norm - 0.78, 0.0) / 0.40, 0.0, 1.0)
			var dir_out: Vector3 = d_ed / maxf(dist, 0.05) if dist > 0.05 else right
			var spin_dir: float = float(ed["spin_dir"])
			var tang_v: Vector3 = Vector3(-dir_out.z, 0.0, dir_out.x) * spin_dir
			# Equilibrium circular orbit at r_norm ~ 0.55; pulls inward outside, gently pushes out inside
			var radial_pull: float
			if r_norm > 0.52:
				radial_pull = -5.4 * clampf((r_norm - 0.52) / 0.48, 0.15, 1.0)
			else:
				radial_pull = 2.6 * clampf((0.52 - r_norm) / 0.52, 0.0, 1.0)
			var eddy_flow: Vector3 = tang_v * 5.2 + dir_out * radial_pull
			flow_vel = flow_vel.lerp(eddy_flow, blend)
			turb = maxf(turb, 0.36 * blend)
			h -= 0.18 * (1.0 - clampf(r_norm, 0.0, 1.0)) * blend
			break

	# --- Standing Waves: raised curling whitewater crest + turbulent boil ---
	for sw: Dictionary in _standing_waves:
		var sw_s: float = float(sw["s"])
		var half_l: float = float(sw["half_len"])
		var ds_w: float = absf(s - sw_s)
		if ds_w < half_l:
			if clamped_lat >= float(sw["lat_min"]) and clamped_lat <= float(sw["lat_max"]):
				var u: float = ds_w / half_l
				var wf: float = 0.5 + 0.5 * cos(PI * u)
				var crest_h: float = float(sw["crest_height"])
				# Raised wave crest + upstream boil chop
				var t_w: float = float(maxi(tick, 0)) * (TAU / 60.0) * 1.8
				h += crest_h * 0.55 * wf + 0.14 * wf * sin(lat_m * 0.9 + t_w)
				turb = clampf(turb + 0.58 * wf, 0.0, 1.0)
				break

	var out: RiverSample = RiverSample.new()
	out.in_river = in_river
	out.water_height = h
	out.flow_velocity = flow_vel
	out.turbulence = clampf(turb, 0.0, 1.0)
	out.bank_distance = bank_dist
	out.signed_lateral = signed_lat
	out.progress_s = s
	out.curvature = curv
	out.nearest_center = Vector3(center.x, h, center.z)
	out.tangent = tangent
	out.shallow_factor = sh
	return out

# --- Internal Spline, Elevation, Spatial Grid & Hazard Construction -----------

func _build_spline() -> void:
	var dense: Array[Vector2] = []
	var n: int = CONTROL_POINTS.size()
	var steps_per_seg: int = 36
	for i: int in range(n - 1):
		var p0: Vector2 = CONTROL_POINTS[maxi(i - 1, 0)]
		var p1: Vector2 = CONTROL_POINTS[i]
		var p2: Vector2 = CONTROL_POINTS[i + 1]
		var p3: Vector2 = CONTROL_POINTS[mini(i + 2, n - 1)]
		for k: int in range(steps_per_seg):
			var u: float = float(k) / float(steps_per_seg)
			dense.append(_catmull_rom(p0, p1, p2, p3, u))
	dense.append(CONTROL_POINTS[n - 1])

	var arc: PackedFloat32Array = PackedFloat32Array()
	arc.resize(dense.size())
	arc[0] = 0.0
	for i: int in range(1, dense.size()):
		arc[i] = arc[i - 1] + dense[i].distance_to(dense[i - 1])
	_length = arc[arc.size() - 1]

	var count: int = int(floor(_length / SAMPLE_SPACING)) + 1
	_pts.resize(count)
	_s.resize(count)
	_half_w.resize(count)
	var cursor: int = 0
	for i: int in range(count):
		var target_s: float = minf(float(i) * SAMPLE_SPACING, _length)
		while cursor < arc.size() - 2 and arc[cursor + 1] < target_s:
			cursor += 1
		var seg_d: float = maxf(arc[cursor + 1] - arc[cursor], 1e-6)
		var u: float = clampf((target_s - arc[cursor]) / seg_d, 0.0, 1.0)
		var p2: Vector2 = dense[cursor].lerp(dense[cursor + 1], u)
		_pts[i] = Vector3(p2.x, 0.0, p2.y)
		_s[i] = target_s
		_half_w[i] = half_width_at_s(target_s)

	_tan.resize(count)
	for i: int in range(count):
		var a: Vector3 = _pts[maxi(i - 1, 0)]
		var b: Vector3 = _pts[mini(i + 1, count - 1)]
		var d: Vector3 = b - a
		d.y = 0.0
		_tan[i] = d.normalized() if d.length_squared() > 1e-12 else Vector3.FORWARD

	var raw_c: PackedFloat32Array = PackedFloat32Array()
	raw_c.resize(count)
	for i: int in range(count):
		var t0: Vector3 = _tan[maxi(i - 1, 0)]
		var t1: Vector3 = _tan[mini(i + 1, count - 1)]
		var ds: float = maxf(_s[mini(i + 1, count - 1)] - _s[maxi(i - 1, 0)], 1e-6)
		var cross_y: float = t0.x * t1.z - t0.z * t1.x
		var dot_v: float = clampf(t0.dot(t1), -1.0, 1.0)
		raw_c[i] = atan2(cross_y, dot_v) / ds

	_curv.resize(count)
	for i: int in range(count):
		var acc: float = 0.0
		var cnt: int = 0
		for k: int in range(-CURVATURE_SMOOTH_RADIUS, CURVATURE_SMOOTH_RADIUS + 1):
			var j: int = clampi(i + k, 0, count - 1)
			acc += raw_c[j]
			cnt += 1
		_curv[i] = acc / float(cnt)

func _build_elevation() -> void:
	var count: int = _pts.size()
	_elev.resize(count)
	var cur_y: float = START_ELEVATION_M
	_elev[0] = cur_y
	for i: int in range(1, count):
		var ds: float = _s[i] - _s[i - 1]
		var mid_s: float = 0.5 * (_s[i] + _s[i - 1])
		cur_y -= ds * slope_at_s(mid_s)
		_elev[i] = cur_y
		_pts[i].y = cur_y
	_pts[0].y = START_ELEVATION_M

func _build_grid() -> void:
	_grid.clear()
	for i: int in range(_pts.size() - 1):
		var mid: Vector3 = (_pts[i] + _pts[i + 1]) * 0.5
		var key: Vector2i = Vector2i(int(floor(mid.x / CELL_SIZE)), int(floor(mid.z / CELL_SIZE)))
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _grid[key]
		arr.append(i)
		_grid[key] = arr

func _build_hazards() -> void:
	_boulders.clear()
	for idx: int in range(BOULDER_SPECS.size()):
		var sp: Array = BOULDER_SPECS[idx]
		var bs: float = float(sp[0])
		if bs >= _length - 30.0:
			continue
		var lat: float = float(sp[1])
		var rad: float = float(sp[2])
		var bh: float = float(sp[3])
		var pos: Vector3 = point_at(bs, lat)
		_boulders.append({
			"index": idx,
			"s": bs,
			"lat": lat,
			"pos": pos,
			"radius": rad,
			"height": bh,
		})

	_fallen_trees.clear()
	for idx: int in range(FALLEN_TREE_SPECS.size()):
		var sp: Array = FALLEN_TREE_SPECS[idx]
		var ts: float = float(sp[0])
		if ts >= _length - 40.0:
			continue
		var bank_side: float = float(sp[1])
		var span_frac: float = float(sp[2])
		var trad: float = float(sp[3])
		var gap_lat: float = float(sp[4])
		var tname: String = String(sp[5])
		var hw: float = half_width_at_s(ts)
		var tan_v: Vector3 = tangent_at_s(ts)
		var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
		# Trunk starts anchored slightly up on bank_side and extends across span_frac * (2 * hw)
		var total_w: float = hw * 2.0
		var span_len: float = total_w * span_frac
		var start_lat_m: float = bank_side * (hw + 2.0)
		var end_lat_m: float = bank_side * hw - bank_side * span_len
		var mid_lat_m: float = 0.5 * (start_lat_m + end_lat_m)
		var half_len: float = 0.5 * absf(end_lat_m - start_lat_m)
		# Slight downstream angle (~10 degrees) so it looks naturally wedged by current
		var axis: Vector3 = (right * (-bank_side) + tan_v * 0.16).normalized()
		var normal: Vector3 = Vector3.UP.cross(axis).normalized()
		var center_pos: Vector3 = point_at(ts, mid_lat_m / hw)
		var base_pos: Vector3 = point_at(ts, start_lat_m / hw)
		var tip_pos: Vector3 = point_at(ts, end_lat_m / hw)
		_fallen_trees.append({
			"index": idx,
			"s": ts,
			"bank_side": bank_side,
			"pos": center_pos,
			"base_pos": base_pos,
			"tip_pos": tip_pos,
			"axis": axis,
			"normal": normal,
			"tangent": tan_v,
			"right": right,
			"half_len": half_len,
			"radius": trad,
			"gap_lat": gap_lat,
			"name": tname,
		})

	_eddies.clear()
	for idx: int in range(EDDY_SPECS.size()):
		var sp: Array = EDDY_SPECS[idx]
		var es: float = float(sp[0])
		if es >= _length - 40.0:
			continue
		var lat: float = float(sp[1])
		var rad: float = float(sp[2])
		var spin_dir: float = float(sp[3])
		var ename: String = String(sp[4])
		var pos: Vector3 = point_at(es, lat)
		var tan_v: Vector3 = tangent_at_s(es)
		var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
		# Escape direction points back into the main current channel + slightly downstream
		var toward_mid: Vector3 = right * (-signf(lat) if absf(lat) > 0.05 else 1.0)
		var escape_dir: Vector3 = (toward_mid * 0.8 + tan_v * 0.6).normalized()
		_eddies.append({
			"index": idx,
			"s": es,
			"lat": lat,
			"pos": pos,
			"radius": rad,
			"spin_dir": spin_dir,
			"escape_dir": escape_dir,
			"name": ename,
		})

	_standing_waves.clear()
	for idx: int in range(STANDING_WAVE_SPECS.size()):
		var sp: Array = STANDING_WAVE_SPECS[idx]
		var ws: float = float(sp[0])
		if ws >= _length - 40.0:
			continue
		var tan_v: Vector3 = tangent_at_s(ws)
		var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
		var hw: float = half_width_at_s(ws)
		var pos: Vector3 = point_at(ws, 0.0)
		_standing_waves.append({
			"index": idx,
			"s": ws,
			"half_len": float(sp[1]),
			"lat_min": float(sp[2]),
			"lat_max": float(sp[3]),
			"crest_height": float(sp[4]),
			"hold_strength": float(sp[5]),
			"name": String(sp[6]),
			"pos": pos,
			"tangent": tan_v,
			"right": right,
			"half_w": hw,
			"yaw": atan2(-tan_v.x, -tan_v.z),
		})

	_ramps.clear()
	for idx: int in range(RAMP_SPECS.size()):
		var sp: Array = RAMP_SPECS[idx]
		var rs_s: float = float(sp[0])
		if rs_s >= _length - 30.0:
			continue
		var tan_v: Vector3 = tangent_at_s(rs_s)
		var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
		_ramps.append({
			"index": idx,
			"s": rs_s,
			"lat": float(sp[1]),
			"half_width_m": float(sp[2]),
			"length_m": float(sp[3]),
			"launch_vy": float(sp[4]),
			"pos": point_at(rs_s, float(sp[1])),
			"tangent": tan_v,
			"right": right,
			"yaw": atan2(-tan_v.x, -tan_v.z),
		})

	_buoys.clear()
	var b_idx: int = 0
	for st: Array in BUOY_STATIONS:
		var bs: float = float(st[0])
		if bs >= _length - 30.0:
			continue
		var is_pair: bool = bool(st[1])
		var base_lat: float = float(st[2])
		if is_pair:
			var hw: float = maxf(half_width_at_s(bs), 6.0)
			var d_lat: float = clampf(3.2 / hw, 0.16, 0.36)
			for side_i: int in range(2):
				var slat: float = clampf(base_lat + (-d_lat if side_i == 0 else d_lat), -0.68, 0.68)
				_buoys.append({
					"index": b_idx,
					"s": bs,
					"lat": slat,
					"item_id": int(st[3 + side_i]),
					"pos": point_at(bs, slat),
					"radius": 2.1,
				})
				b_idx += 1
		else:
			_buoys.append({
				"index": b_idx,
				"s": bs,
				"lat": base_lat,
				"item_id": int(st[3]),
				"pos": point_at(bs, base_lat),
				"radius": 2.1,
			})
			b_idx += 1

	_mines.clear()
	for idx: int in range(MINE_SPECS.size()):
		var sp: Array = MINE_SPECS[idx]
		var ms: float = float(sp[0])
		if ms >= _length - 30.0:
			continue
		_mines.append({
			"index": idx,
			"s": ms,
			"lat": float(sp[1]),
			"pos": point_at(ms, float(sp[1])),
			"radius": 1.35,
		})

func _closest(pos: Vector3) -> Vector3:
	var cx: int = int(floor(pos.x / CELL_SIZE))
	var cz: int = int(floor(pos.z / CELL_SIZE))
	var best_i: int = 0
	var best_t: float = 0.0
	var best_d2: float = INF
	var found: bool = false
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var key: Vector2i = Vector2i(cx + dx, cz + dz)
			if not _grid.has(key):
				continue
			var arr: PackedInt32Array = _grid[key]
			for i: int in arr:
				var a: Vector3 = _pts[i]
				var b: Vector3 = _pts[i + 1]
				var abx: float = b.x - a.x
				var abz: float = b.z - a.z
				var ab2: float = abx * abx + abz * abz
				var t: float = clampf(((pos.x - a.x) * abx + (pos.z - a.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-8 else 0.0
				var px: float = pos.x - (a.x + abx * t)
				var pz: float = pos.z - (a.z + abz * t)
				var d2: float = px * px + pz * pz
				if d2 < best_d2:
					best_d2 = d2
					best_i = i
					best_t = t
					found = true
	if found:
		return Vector3(float(best_i), best_t, best_d2)
	for i: int in range(_pts.size() - 1):
		var a: Vector3 = _pts[i]
		var b: Vector3 = _pts[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var ab2: float = abx * abx + abz * abz
		var t: float = clampf(((pos.x - a.x) * abx + (pos.z - a.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-8 else 0.0
		var px: float = pos.x - (a.x + abx * t)
		var pz: float = pos.z - (a.z + abz * t)
		var d2: float = px * px + pz * pz
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
			best_t = t
	return Vector3(float(best_i), best_t, best_d2)

func _index_for_s(s: float) -> int:
	if _s.is_empty():
		return 0
	return clampi(int(floor(s / SAMPLE_SPACING)), 0, _s.size() - 1)

static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

func _compute_hash() -> void:
	var h: int = GameConfig.COURSE_HASH_SEED ^ 0x55AA1055 ^ COURSE_DATA_VERSION
	h = int((h * 16777619) ^ int(round(_length * 100.0)))
	for p: Vector2 in CONTROL_POINTS:
		h = int((h * 16777619) ^ int(round(p.x * 10.0)) ^ (int(round(p.y * 10.0)) << 11))
	h = int((h * 16777619) ^ _boulders.size() ^ (_fallen_trees.size() << 5) ^ (_eddies.size() << 9) ^ (_standing_waves.size() << 13))
	_hash = h & 0x7FFFFFFF
