## Keersy River Race v0.3.0 Android / Web — on-screen multi-touch controls.
## Auto-shown on Web builds and touchscreen devices; desktop users can switch it on with the
## small "Touch: ON/OFF" button in the race HUD (or on the Main Menu).
##
## Left thumb:  ◀ LEFT / ▶ RIGHT steering, AUTO paddle toggle (ON by default), ■ STOP / BRAKE.
## Right thumb: BOOST (hold), JUMP / DIVE (tap = hop, hold on landing = dive, tap mid-air = Backflip),
##              TRICK (Spin mid-air / Drift on water), ITEM (use power-up).
## UNHOOK appears and pulses while Hooked / Anchored; holding it stops paddling and holds Clear.
## CAM (small, top-right under the minimap) cycles Chase / Pilot POV / Wide.
##
## Multi-touch: every finger is tracked by its InputEventScreenTouch index, so Left + Boost + Jump
## work together. Emulated mouse events from touches are ignored so nothing is double-counted;
## a real mouse can press the buttons too (handy for desktop testing).
class_name TouchControlsOverlay
extends Control

enum Btn { NONE, LEFT, RIGHT, AUTO, STOP, BOOST, JUMP, TRICK, ITEM, UNHOOK, CAM, TOGGLE }

const MOUSE_ID: int = -100
const HIT_PAD: float = 10.0

## Session-wide user override from the Touch ON/OFF toggle: -1 = automatic, 0 = off, 1 = on.
static var user_override: int = -1

## True on Web builds / touchscreen devices, unless the player toggled it.
static func should_show_by_default() -> bool:
	if user_override >= 0:
		return user_override == 1
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()

static func set_user_enabled(on: bool) -> void:
	user_override = 1 if on else 0

## True when auto-paddle should start enabled (touch-first platforms).
static func auto_paddle_default() -> bool:
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available() or user_override == 1

## Whether the overlay's buttons are currently active/visible.
var controls_enabled: bool = false
## Auto-paddle: the boat paddles forward unless STOP is held.
var auto_paddle: bool = true
## Compact layout (split-screen: only the top half belongs to P1).
var compact: bool = false

# Held state
var left_held: bool = false
var right_held: bool = false
var stop_held: bool = false
var boost_held: bool = false
var jump_held: bool = false
var trick_held: bool = false
var unhook_held: bool = false
# Latched "just pressed" edges (consumed by the simulation sampler)
var _jump_edge: bool = false
var _item_edge: bool = false
var _cam_edge: bool = false
var _toggle_edge: bool = false

## Set by the race each frame: P1 currently has a Hook or Anchor attached.
var attachment_active: bool = false

## touch index (or MOUSE_ID) -> Btn
var _pointers: Dictionary = {}
var _rects: Dictionary = {}   # Btn -> Rect2
var _pulse_t: float = 0.0
var toggle_button_visible: bool = true

func _ready() -> void:
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	auto_paddle = auto_paddle_default()
	set_controls_enabled(should_show_by_default())
	set_process(true)

## Controls parented directly to a CanvasLayer are not always auto-sized, so match the viewport.
func _fit_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	_layout()
	queue_redraw()

func set_controls_enabled(on: bool) -> void:
	controls_enabled = on
	if not on:
		_release_all()
	queue_redraw()

func toggle_controls() -> bool:
	set_controls_enabled(not controls_enabled)
	set_user_enabled(controls_enabled)
	if controls_enabled and not auto_paddle:
		auto_paddle = true
	return controls_enabled

func _release_all() -> void:
	_pointers.clear()
	_refresh_held()

# ------------------------------------------------------------------------------
# Layout
# ------------------------------------------------------------------------------

func _layout() -> void:
	_rects.clear()
	var vs: Vector2 = size
	if vs.x < 10.0 or vs.y < 10.0:
		vs = get_viewport_rect().size
	var s: float = clampf(minf(vs.x / 1280.0, vs.y / 720.0), 0.55, 1.4)
	if compact:
		s *= 0.72
	var m: float = 18.0 * s
	var big: float = 104.0 * s
	var mid: float = 86.0 * s
	var gap: float = 14.0 * s
	var bottom: float = vs.y - m

	# Left cluster: ◀ ▶ on the bottom row, AUTO + STOP above.
	var lx: float = m
	_rects[Btn.LEFT] = Rect2(lx, bottom - big, big, big)
	_rects[Btn.RIGHT] = Rect2(lx + big + gap, bottom - big, big, big)
	var top_h: float = 62.0 * s
	var row_w: float = big * 2.0 + gap
	_rects[Btn.AUTO] = Rect2(lx, bottom - big - gap - top_h, row_w * 0.5 - gap * 0.5, top_h)
	_rects[Btn.STOP] = Rect2(lx + row_w * 0.5 + gap * 0.5, bottom - big - gap - top_h, row_w * 0.5 - gap * 0.5, top_h)

	# Right cluster: JUMP big at bottom-right corner, BOOST left of it, TRICK / ITEM above.
	var rx_r: float = vs.x - m
	var jump_sz: float = 118.0 * s
	_rects[Btn.JUMP] = Rect2(rx_r - jump_sz, bottom - jump_sz, jump_sz, jump_sz)
	_rects[Btn.BOOST] = Rect2(rx_r - jump_sz - gap - big, bottom - big, big, big)
	var up_h: float = 70.0 * s
	var up_w: float = 100.0 * s
	var up_y: float = bottom - jump_sz - gap - up_h
	_rects[Btn.TRICK] = Rect2(rx_r - up_w, up_y, up_w, up_h)
	_rects[Btn.ITEM] = Rect2(rx_r - up_w - gap - up_w, up_y, up_w, up_h)

	# UNHOOK: centre-bottom, only meaningful while attached.
	var uh_w: float = 230.0 * s
	var uh_h: float = 76.0 * s
	_rects[Btn.UNHOOK] = Rect2(vs.x * 0.5 - uh_w * 0.5, bottom - uh_h - (70.0 * s if not compact else 0.0), uh_w, uh_h)

	# CAM: top-right, tucked just left of the corner minimap column.
	var cam_w: float = 84.0 * s
	var cam_h: float = 44.0 * s
	_rects[Btn.CAM] = Rect2(vs.x - 206.0 - cam_w - 12.0 * s, 62.0 * s, cam_w, cam_h)

	# Touch ON/OFF toggle: small, top-left under the HUD timer panel.
	var tg_w: float = 104.0 * s
	var tg_h: float = 32.0 * s
	_rects[Btn.TOGGLE] = Rect2(m, 150.0 * s if not compact else 96.0 * s, tg_w, tg_h)

func button_rect(b: int) -> Rect2:
	if _rects.is_empty():
		_layout()
	return _rects.get(b, Rect2())

func _button_at(p: Vector2) -> int:
	if _rects.is_empty():
		_layout()
	# Toggle first (always available).
	var order: Array = [Btn.TOGGLE]
	if controls_enabled:
		order.append_array([Btn.LEFT, Btn.RIGHT, Btn.AUTO, Btn.STOP, Btn.BOOST, Btn.JUMP, Btn.TRICK, Btn.ITEM, Btn.CAM])
		if attachment_active or unhook_held:
			order.append(Btn.UNHOOK)
	for b: int in order:
		var r: Rect2 = _rects[b]
		if r.grow(HIT_PAD).has_point(p):
			return b
	return Btn.NONE

# ------------------------------------------------------------------------------
# Pointer tracking (multi-touch)
# ------------------------------------------------------------------------------

func _press_pointer(id: int, p: Vector2) -> bool:
	var b: int = _button_at(p)
	if b == Btn.NONE:
		return false
	_pointers[id] = b
	_on_button_down(b)
	_refresh_held()
	return true

func _move_pointer(id: int, p: Vector2) -> void:
	if not _pointers.has(id):
		return
	var cur: int = _pointers[id]
	# Steering: sliding a thumb between ◀ and ▶ switches direction.
	if cur == Btn.LEFT or cur == Btn.RIGHT:
		var nb: int = _button_at(p)
		if nb == Btn.LEFT or nb == Btn.RIGHT:
			_pointers[id] = nb
			_refresh_held()

func _release_pointer(id: int) -> void:
	if _pointers.has(id):
		_pointers.erase(id)
		_refresh_held()

func _on_button_down(b: int) -> void:
	match b:
		Btn.JUMP:
			_jump_edge = true
		Btn.ITEM:
			_item_edge = true
		Btn.CAM:
			_cam_edge = true
		Btn.AUTO:
			auto_paddle = not auto_paddle
		Btn.TOGGLE:
			toggle_controls()
			_toggle_edge = true

func _refresh_held() -> void:
	left_held = false
	right_held = false
	stop_held = false
	boost_held = false
	jump_held = false
	trick_held = false
	unhook_held = false
	for id: int in _pointers.keys():
		match int(_pointers[id]):
			Btn.LEFT: left_held = true
			Btn.RIGHT: right_held = true
			Btn.AUTO: pass
			Btn.STOP: stop_held = true
			Btn.BOOST: boost_held = true
			Btn.JUMP: jump_held = true
			Btn.TRICK: trick_held = true
			Btn.UNHOOK: unhook_held = true
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event as InputEventScreenTouch
		if t.pressed:
			if _press_pointer(t.index, _to_local(t.position)):
				get_viewport().set_input_as_handled()
		else:
			_release_pointer(t.index)
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event as InputEventScreenDrag
		_move_pointer(d.index, _to_local(d.position))
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _press_pointer(MOUSE_ID, _to_local(mb.position)):
				get_viewport().set_input_as_handled()
		else:
			_release_pointer(MOUSE_ID)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_move_pointer(MOUSE_ID, _to_local(mm.position))

## Converts a viewport-space event position into this Control's local space.
func _to_local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
		queue_redraw()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()

func _process(delta: float) -> void:
	_pulse_t += delta
	if controls_enabled and (attachment_active or unhook_held):
		queue_redraw()

# ------------------------------------------------------------------------------
# Test / programmatic API (also used by headless tests)
# ------------------------------------------------------------------------------

func simulate_press(b: int, id: int = 0) -> void:
	if _rects.is_empty():
		_layout()
	_pointers[id] = b
	_on_button_down(b)
	_refresh_held()

func simulate_release(id: int = 0) -> void:
	_release_pointer(id)

# ------------------------------------------------------------------------------
# Output merged into P1 input by the race
# ------------------------------------------------------------------------------

func is_active() -> bool:
	return controls_enabled

## Throttle contribution: STOP held -> full brake; auto-paddle -> full paddle; else 0 (no opinion).
func get_throttle() -> float:
	if not controls_enabled:
		return 0.0
	if unhook_held:
		return 0.0 if not stop_held else -1.0
	if stop_held:
		return -1.0
	if auto_paddle:
		return 1.0
	return 0.0

func get_steer() -> float:
	if not controls_enabled:
		return 0.0
	return (1.0 if right_held else 0.0) - (1.0 if left_held else 0.0)

func is_boost_held() -> bool:
	return controls_enabled and boost_held

func is_trick_held() -> bool:
	return controls_enabled and trick_held

func is_jump_held() -> bool:
	return controls_enabled and jump_held

func is_unhook_held() -> bool:
	return controls_enabled and unhook_held

func consume_jump_edge() -> bool:
	var e: bool = _jump_edge and controls_enabled
	_jump_edge = false
	return e

func consume_item_edge() -> bool:
	var e: bool = _item_edge and controls_enabled
	_item_edge = false
	return e

func consume_cam_edge() -> bool:
	var e: bool = _cam_edge and controls_enabled
	_cam_edge = false
	return e

# ------------------------------------------------------------------------------
# Drawing
# ------------------------------------------------------------------------------

func _draw() -> void:
	if _rects.is_empty():
		_layout()
	var font: Font = ThemeDB.fallback_font
	if toggle_button_visible:
		var tr: Rect2 = _rects[Btn.TOGGLE]
		_draw_pill(tr, Color(0.05, 0.12, 0.18, 0.55), Color(0.7, 0.85, 0.95, 0.55), false)
		_draw_label(font, tr, "Touch: ON" if controls_enabled else "Touch: OFF", 14, Color(0.9, 0.96, 1.0, 0.85))
	if not controls_enabled:
		return
	_draw_round_button(Btn.LEFT, "LEFT", Color(0.20, 0.55, 0.85), left_held, 26)
	_draw_round_button(Btn.RIGHT, "RIGHT", Color(0.20, 0.55, 0.85), right_held, 26)
	var auto_r: Rect2 = _rects[Btn.AUTO]
	_draw_pill(auto_r, Color(0.12, 0.55, 0.40, 0.72) if auto_paddle else Color(0.15, 0.25, 0.32, 0.62), Color(0.55, 0.95, 0.78, 0.85), false)
	_draw_label(font, auto_r, "AUTO: ON" if auto_paddle else "AUTO OFF", 18, Color(1, 1, 1, 0.95))
	var st_r: Rect2 = _rects[Btn.STOP]
	_draw_pill(st_r, Color(0.75, 0.22, 0.20, 0.85) if stop_held else Color(0.55, 0.18, 0.18, 0.62), Color(1.0, 0.62, 0.55, 0.85), false)
	_draw_label(font, st_r, "STOP", 18, Color(1, 1, 1, 0.95))

	_draw_round_button(Btn.BOOST, "BOOST", Color(0.95, 0.62, 0.12), boost_held, 22)
	_draw_round_button(Btn.JUMP, "JUMP\nDIVE", Color(0.16, 0.70, 0.78), jump_held, 22)
	_draw_pill(_rects[Btn.TRICK], Color(0.55, 0.32, 0.82, 0.85 if trick_held else 0.62), Color(0.82, 0.68, 1.0, 0.9), trick_held)
	_draw_label(font, _rects[Btn.TRICK], "TRICK", 20, Color(1, 1, 1, 0.95))
	_draw_pill(_rects[Btn.ITEM], Color(0.85, 0.30, 0.52, 0.62), Color(1.0, 0.68, 0.82, 0.9), false)
	_draw_label(font, _rects[Btn.ITEM], "ITEM", 20, Color(1, 1, 1, 0.95))
	_draw_pill(_rects[Btn.CAM], Color(0.08, 0.16, 0.24, 0.62), Color(0.65, 0.85, 0.95, 0.8), false)
	_draw_label(font, _rects[Btn.CAM], "CAM", 17, Color(1, 1, 1, 0.92))

	if attachment_active or unhook_held:
		var ur: Rect2 = _rects[Btn.UNHOOK]
		var pulse: float = 0.5 + 0.5 * sin(_pulse_t * 7.0)
		var grow: float = 4.0 * pulse if not unhook_held else 0.0
		var col: Color = Color(1.0, 0.78, 0.15, 0.70 + 0.25 * pulse) if not unhook_held else Color(0.95, 0.55, 0.10, 0.95)
		_draw_pill(ur.grow(grow), col, Color(1.0, 0.98, 0.75, 0.95), true)
		_draw_label(font, ur, "HOLD TO UNHOOK" if not unhook_held else "CLEARING…", 22, Color(0.12, 0.08, 0.02, 1.0))

func _draw_round_button(b: int, text: String, col: Color, held: bool, font_size: int) -> void:
	var r: Rect2 = _rects[b]
	var c: Vector2 = r.get_center()
	var rad: float = minf(r.size.x, r.size.y) * 0.5
	var fill: Color = col
	fill.a = 0.88 if held else 0.58
	draw_circle(c, rad, fill)
	draw_arc(c, rad - 2.0, 0.0, TAU, 48, Color(1, 1, 1, 0.85 if held else 0.6), 3.0, true)
	_draw_label(ThemeDB.fallback_font, r, text, font_size, Color(1, 1, 1, 0.97))

func _draw_pill(r: Rect2, fill: Color, border: Color, thick: bool) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(3 if thick else 2)
	sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.35))
	draw_style_box(sb, r)

func _draw_label(font: Font, r: Rect2, text: String, font_size: int, col: Color) -> void:
	var lines: PackedStringArray = text.split("\n")
	var lh: float = font.get_height(font_size)
	var total: float = lh * float(lines.size())
	var y: float = r.position.y + (r.size.y - total) * 0.5 + font.get_ascent(font_size)
	for ln: String in lines:
		var w: float = font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2(r.position.x + (r.size.x - w) * 0.5, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
		y += lh

