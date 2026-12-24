## Keersy River Race v0.2.1 — Live On-Screen Course Overview Minimap.
## Draws the whole Thames ribbon (start, section splits, finish), every racer live,
## and the upstream-rolling Tidal Bore Wave, inside a semi-transparent rounded HUD panel.
class_name CourseMinimap
extends Control

const PANEL_SIZE: Vector2 = Vector2(190.0, 240.0)
const HEADER_H: float = 24.0
const PADDING: float = 12.0
const COURSE_SAMPLES: int = 140

const RACER_COLORS: Array[Color] = [
	Color(1.00, 0.86, 0.20),  # 1 gold
	Color(1.00, 0.36, 0.30),  # 2 red
	Color(0.40, 1.00, 0.50),  # 3 green
	Color(0.78, 0.50, 1.00),  # 4 purple
	Color(1.00, 0.60, 0.20),  # 5 orange
	Color(0.45, 0.80, 1.00),  # 6 sky
	Color(1.00, 0.50, 0.80),  # 7 pink
	Color(0.85, 0.95, 0.95),  # 8 white-cyan
]

var river: RiverFlowField = null
var course: CourseConfig = null

var _centre: PackedVector2Array = PackedVector2Array()
var _left: PackedVector2Array = PackedVector2Array()
var _right: PackedVector2Array = PackedVector2Array()
var _centre_s: PackedFloat32Array = PackedFloat32Array()
var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO   # world (x, z) mapped to _offset
var _offset: Vector2 = Vector2.ZERO
var _racers: Array = []
var _whales: Array = []
var _sharks: Array = []
var _bore_s: float = -1.0
var _pulse_t: float = 0.0
var _show_badges: bool = false
var _redraw_accum: float = 0.0
var _dirty: bool = true
const REDRAW_INTERVAL_S: float = 0.055 # ~18 Hz redraw throttle (v0.4.2)
var _panel_sb: StyleBoxFlat = null
var _cached_ribbon: PackedVector2Array = PackedVector2Array()
var _cached_closed: PackedVector2Array = PackedVector2Array()
var _cached_lp: PackedVector2Array = PackedVector2Array()
var _cached_rp: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = PANEL_SIZE
	if size.x < 10.0 or size.y < 10.0:
		size = PANEL_SIZE

## Samples the course spline (140 points) and fits the river ribbon into the panel.
func setup(p_river: RiverFlowField, p_course: CourseConfig) -> void:
	river = p_river
	course = p_course
	_resample()
	_refit()
	queue_redraw()

func set_split_badges(enabled: bool) -> void:
	_show_badges = enabled
	queue_redraw()

func _resample() -> void:
	_centre.clear()
	_left.clear()
	_right.clear()
	_centre_s.clear()
	if river == null or not river.has_method(&"point_at"):
		return
	var length: float = river.get_length()
	for i: int in range(COURSE_SAMPLES + 1):
		var s: float = length * float(i) / float(COURSE_SAMPLES)
		var c: Vector3 = river.call(&"point_at", s, 0.0)
		var l: Vector3 = river.call(&"point_at", s, -1.0)
		var rr: Vector3 = river.call(&"point_at", s, 1.0)
		_centre.append(Vector2(c.x, c.z))
		_left.append(Vector2(l.x, l.z))
		_right.append(Vector2(rr.x, rr.z))
		_centre_s.append(s)

func _map_rect() -> Rect2:
	var sz: Vector2 = size if size.x > 10.0 and size.y > 10.0 else PANEL_SIZE
	return Rect2(Vector2(PADDING, HEADER_H + 4.0), Vector2(sz.x - PADDING * 2.0, sz.y - HEADER_H - 4.0 - PADDING))

func _refit() -> void:
	if _left.is_empty():
		return
	var mn: Vector2 = _left[0]
	var mx: Vector2 = _left[0]
	for arr: PackedVector2Array in [_left, _right]:
		for p: Vector2 in arr:
			mn = mn.min(p)
			mx = mx.max(p)
	var extent: Vector2 = (mx - mn).max(Vector2(1.0, 1.0))
	var rect: Rect2 = _map_rect()
	_scale = minf(rect.size.x / extent.x, rect.size.y / extent.y)
	_origin = (mn + mx) * 0.5
	_offset = rect.get_center()

## Maps a world position onto the minimap panel (local pixels).
func world_to_map(world_pos: Vector3) -> Vector2:
	var w: Vector2 = Vector2(world_pos.x, world_pos.z)
	return _offset + (w - _origin) * _scale

func get_map_scale() -> float:
	return _scale

func get_sample_count() -> int:
	return _centre.size()

## Live update each frame. Each racer: Dictionary {peer_id, position, yaw, capsized, local, label,
## hook_target (peer id or 0), anchored}.
func update_racers(racers: Array) -> void:
	_racers = racers
	_dirty = true

## Live Tidal Bore Wave position along the centreline (negative hides it).
func set_bore_s(bore_s: float) -> void:
	_bore_s = bore_s
	_dirty = true

func get_racers() -> Array:
	return _racers

## v0.4.0: Live Humpback Whale & Shark Attack positions shown on the minimap.
func set_hazards(whales: Array, sharks: Array) -> void:
	_whales = whales
	_sharks = sharks
	_dirty = true

func get_hazard_markers() -> Dictionary:
	return { "whales": _whales, "sharks": _sharks }

func _process(delta: float) -> void:
	_pulse_t += delta
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL_S and (_dirty or not _racers.is_empty() or not _whales.is_empty() or not _sharks.is_empty()):
		_redraw_accum = 0.0
		_dirty = false
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refit()
		_rebuild_static_cache()
		queue_redraw()

func _section_boundaries() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if course == null:
		return out
	var n: int = maxi(course.section_count, 1)
	if course.section_boundaries_s.size() == n - 1:
		return course.section_boundaries_s
	for i: int in range(1, n):
		out.append(course.course_length_m * float(i) / float(n))
	return out

func _index_for_s(s: float) -> int:
	if _centre_s.is_empty():
		return 0
	var length: float = _centre_s[_centre_s.size() - 1]
	var f: float = clampf(s / maxf(length, 0.001), 0.0, 1.0)
	return clampi(int(round(f * float(_centre_s.size() - 1))), 0, _centre_s.size() - 1)

func _map_poly(src: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in src:
		out.append(_offset + (p - _origin) * _scale)
	return out

func _rebuild_static_cache() -> void:
	if _centre.size() < 2:
		_cached_ribbon.clear()
		_cached_closed.clear()
		_cached_lp.clear()
		_cached_rp.clear()
		return
	var lp: PackedVector2Array = _map_poly(_left)
	var rp: PackedVector2Array = _map_poly(_right)
	var ribbon: PackedVector2Array = PackedVector2Array()
	ribbon.append_array(lp)
	for i: int in range(rp.size() - 1, -1, -1):
		ribbon.append(rp[i])
	_cached_ribbon = ribbon
	var closed: PackedVector2Array = ribbon.duplicate()
	closed.append(ribbon[0])
	_cached_closed = closed
	_cached_lp = lp
	_cached_rp = rp

func _draw() -> void:
	var sz: Vector2 = size if size.x > 10.0 and size.y > 10.0 else PANEL_SIZE
	if _panel_sb == null:
		_panel_sb = StyleBoxFlat.new()
		_panel_sb.bg_color = Color(0.04, 0.11, 0.18, 0.78)
		_panel_sb.border_color = Color(0.32, 0.72, 0.86, 0.75)
		_panel_sb.set_border_width_all(1)
		_panel_sb.set_corner_radius_all(10)
	draw_style_box(_panel_sb, Rect2(Vector2.ZERO, sz))

	var font: Font = get_theme_default_font()
	var title_str: String = course.display_name.to_upper() if (course != null and not course.display_name.is_empty()) else "THE THAMES"
	draw_string(font, Vector2(0.0, 17.0), title_str, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 13, Color(0.95, 0.98, 1.0))
	draw_line(Vector2(10.0, HEADER_H), Vector2(sz.x - 10.0, HEADER_H), Color(0.32, 0.72, 0.86, 0.45), 1.0)

	if _centre.size() < 2:
		return
	if _cached_ribbon.is_empty():
		_rebuild_static_cache()

	# River ribbon: cached static bank outline & bright turquoise water.
	var lp: PackedVector2Array = _cached_lp
	var rp: PackedVector2Array = _cached_rp
	var ribbon: PackedVector2Array = _cached_ribbon
	var closed: PackedVector2Array = _cached_closed
	draw_colored_polygon(ribbon, Color(0.16, 0.78, 0.86, 0.92))
	draw_polyline(closed, Color(0.02, 0.06, 0.09, 0.95), 3.0, true)
	draw_polyline(_map_poly(_centre), Color(0.70, 0.98, 1.0, 0.35), 1.0, true)

	# Section split ticks (gold)
	for b: float in _section_boundaries():
		var i: int = _index_for_s(b)
		draw_line(lp[i], rp[i], Color(1.0, 0.82, 0.22, 1.0), 2.5)

	# Thames bridge landmarks (Barnes Railway Bridge & Hammersmith Bridge)
	if river != null and river.has_method(&"get_bridge_positions_s"):
		var b_pos: PackedFloat32Array = river.call(&"get_bridge_positions_s")
		var b_names: Array[String] = ["BARNES", "HAMMERSMITH"]
		for bi: int in range(mini(b_pos.size(), b_names.size())):
			var b_idx: int = _index_for_s(b_pos[bi])
			draw_line(lp[b_idx], rp[b_idx], Color(0.95, 0.80, 0.25, 0.95), 3.0)
			var mid_b: Vector2 = (lp[b_idx] + rp[b_idx]) * 0.5
			var lbl_x: float = clampf(mid_b.x - 36.0, 6.0, sz.x - 78.0)
			draw_string(font, Vector2(lbl_x, mid_b.y - 5.0), b_names[bi], HORIZONTAL_ALIGNMENT_LEFT, 76.0, 9, Color(0.96, 0.93, 0.72, 0.95))

	# Start dot (green)
	draw_circle(_offset + (_centre[0] - _origin) * _scale, 4.5, Color(0.25, 0.95, 0.40))
	draw_arc(_offset + (_centre[0] - _origin) * _scale, 4.5, 0.0, TAU, 16, Color(0.02, 0.10, 0.05), 1.2)

	# Finish: checkered bar across the river
	var last: int = _centre.size() - 1
	var fa: Vector2 = lp[last]
	var fb: Vector2 = rp[last]
	var cells: int = 6
	var dir: Vector2 = (fb - fa)
	var nrm: Vector2 = dir.normalized().orthogonal() * 2.2
	for k: int in range(cells):
		var p0: Vector2 = fa + dir * float(k) / float(cells)
		var p1: Vector2 = fa + dir * float(k + 1) / float(cells)
		var c_a: Color = Color.WHITE if k % 2 == 0 else Color(0.04, 0.04, 0.04)
		var c_b: Color = Color(0.04, 0.04, 0.04) if k % 2 == 0 else Color.WHITE
		draw_colored_polygon(PackedVector2Array([p0 - nrm, p1 - nrm, p1, p0]), c_a)
		draw_colored_polygon(PackedVector2Array([p0, p1, p1 + nrm, p0 + nrm]), c_b)

	# Tidal Bore Wave: bright cyan/white wave bar across the river
	if _bore_s >= 0.0 and river != null:
		var l3: Vector3 = river.point_at(_bore_s, -1.0)
		var r3: Vector3 = river.point_at(_bore_s, 1.0)
		var bl: Vector2 = world_to_map(l3)
		var br: Vector2 = world_to_map(r3)
		draw_line(bl, br, Color(0.35, 0.95, 1.0, 0.55), 6.0)
		draw_line(bl, br, Color(1.0, 1.0, 1.0, 0.98), 2.4)

	# v0.4.0 Humpback Whale markers: pulsing sky-blue ring + whale fluke icon + WHALE tag
	for w_var: Variant in _whales:
		var wd: Dictionary = w_var
		var wpos: Vector3 = wd.get("pos", Vector3.ZERO)
		var wm: Vector2 = world_to_map(wpos)
		var wpulse: float = 0.5 + 0.5 * sin(_pulse_t * 9.0)
		draw_circle(wm, 8.5 + 3.0 * wpulse, Color(0.22, 0.78, 1.0, 0.30))
		draw_arc(wm, 7.2, 0.0, TAU, 20, Color(0.32, 0.88, 1.0, 0.95), 2.0, true)
		draw_circle(wm, 5.2, Color(0.14, 0.34, 0.58, 1.0))
		# Tiny white tail fluke accent
		draw_line(wm + Vector2(-4.0, -1.0), wm + Vector2(4.0, -1.0), Color(0.92, 0.98, 1.0), 1.8)
		draw_string(font, wm + Vector2(8.0, 3.0), "WHALE", HORIZONTAL_ALIGNMENT_LEFT, 48.0, 9, Color(0.55, 0.94, 1.0))

	# v0.4.0 Shark Attack markers: urgent pulsing red ring + sharp dorsal fin + SHARK tag
	for sh_var: Variant in _sharks:
		var shd: Dictionary = sh_var
		var shpos: Vector3 = shd.get("pos", Vector3.ZERO)
		var shm: Vector2 = world_to_map(shpos)
		var spulse: float = 0.5 + 0.5 * sin(_pulse_t * 14.0)
		draw_circle(shm, 9.0 + 3.8 * spulse, Color(1.0, 0.16, 0.14, 0.38))
		draw_arc(shm, 7.5, 0.0, TAU, 20, Color(1.0, 0.24, 0.20, 0.98), 2.2, true)
		# Iconic red-rimmed triangular shark dorsal fin!
		var fin_poly: PackedVector2Array = PackedVector2Array([
			shm + Vector2(-5.0, 4.0),
			shm + Vector2(1.5, -6.0),
			shm + Vector2(5.0, 4.0),
		])
		draw_colored_polygon(fin_poly, Color(1.0, 0.20, 0.18))
		draw_polyline(fin_poly, Color.WHITE, 1.2, true)
		draw_string(font, shm + Vector2(8.5, 3.0), "SHARK", HORIZONTAL_ALIGNMENT_LEFT, 48.0, 9, Color(1.0, 0.42, 0.38))

	# Active Hook lines: bright yellow line from hooker to target
	var by_id: Dictionary = {}
	for rh: Variant in _racers:
		by_id[int((rh as Dictionary).get("peer_id", 0))] = rh
	for rh2: Variant in _racers:
		var dh: Dictionary = rh2
		var tgt: int = int(dh.get("hook_target", 0))
		if tgt > 0 and by_id.has(tgt):
			var a_p: Vector2 = world_to_map(dh.get("position", Vector3.ZERO))
			var b_p: Vector2 = world_to_map((by_id[tgt] as Dictionary).get("position", Vector3.ZERO))
			draw_line(a_p, b_p, Color(0.05, 0.05, 0.02, 0.8), 4.0)
			draw_line(a_p, b_p, Color(1.0, 0.92, 0.15, 1.0), 2.0)

	# Racers: rivals first, local players on top.
	var ordered: Array = []
	for r: Variant in _racers:
		if not bool((r as Dictionary).get("local", false)):
			ordered.append(r)
	for r2: Variant in _racers:
		if bool((r2 as Dictionary).get("local", false)):
			ordered.append(r2)
	for rv: Variant in ordered:
		var d: Dictionary = rv
		var pid: int = int(d.get("peer_id", 1))
		var pos: Vector3 = d.get("position", Vector3.ZERO)
		var mp: Vector2 = world_to_map(pos)
		var local: bool = bool(d.get("local", false))
		var capsized: bool = bool(d.get("capsized", false))
		var col: Color = RACER_COLORS[(maxi(pid, 1) - 1) % RACER_COLORS.size()]
		if capsized:
			var pulse: float = 0.5 + 0.5 * sin(_pulse_t * 10.0)
			col = Color(1.0, 0.15 + 0.25 * pulse, 0.12)
			draw_circle(mp, (9.0 if local else 7.0) + 3.0 * pulse, Color(1.0, 0.2, 0.15, 0.35))
		var radius: float = 6.5 if local else 4.5
		draw_circle(mp, radius + 1.4, Color(0.02, 0.05, 0.08, 0.9))
		draw_circle(mp, radius, col)
		# Active Anchor: dark iron anchor ring with orange outline around the anchored racer
		if bool(d.get("anchored", false)):
			draw_arc(mp, radius + 4.2, 0.0, TAU, 20, Color(0.10, 0.10, 0.12, 1.0), 3.4, true)
			draw_arc(mp, radius + 4.2, 0.0, TAU, 20, Color(1.0, 0.52, 0.10, 1.0), 1.6, true)
			var ab: Vector2 = mp + Vector2(0.0, radius + 4.2)
			draw_line(ab + Vector2(-3.5, 1.5), ab + Vector2(3.5, 1.5), Color(1.0, 0.52, 0.10), 1.6)
		if local:
			draw_arc(mp, radius + 2.4, 0.0, TAU, 24, Color.WHITE, 1.8, true)
			var yaw: float = float(d.get("yaw", 0.0))
			var fwd3: Vector3 = VesselSimulation.forward_of(yaw)
			var fd: Vector2 = Vector2(fwd3.x, fwd3.z).normalized()
			var tip: Vector2 = mp + fd * (radius + 9.0)
			var side: Vector2 = fd.orthogonal() * 4.0
			var base: Vector2 = mp + fd * (radius + 2.5)
			draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color.WHITE)
			var label: String = str(d.get("label", ""))
			if _show_badges and not label.is_empty():
				draw_string(font, mp + Vector2(radius + 5.0, -radius - 2.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
