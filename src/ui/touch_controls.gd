## Keersy River Race v0.3.1 Android / Web — circular thumbstick + large action touch controls.
## Auto-shown on Web builds and touchscreen devices; desktop users can switch it on with the
## "Touch: ON/OFF" button in the race HUD (or on the Main Menu).
##
## Left thumb:  Large lightly rendered circular thumbstick:
##                - Neutral (released / centre): smooth auto-paddle cruise (throttle = 1.0)
##                - Slide Left / Right: proportional analog steering (-1..+1)
##                - Slide Forward / Up: engages BOOST (warm gold rim glow)
##                - Slide Back / Down: STOP paddling / brake (soft red rim glow)
##                - Diagonals work naturally (e.g. up-left = steer left + boost)
## Right thumb: Large JUMP / DIVE button (tap = hop, hold on landing = dive; v0.4.1 never Backflips),
##              plus a dedicated FLIP button (Backflip mid-air),
##              large TRICK (Spin mid-air / Drift on water) and ITEM (use power-up) buttons.
## UNHOOK appears and pulses while Hooked / Anchored; holding it stops paddling and holds Clear.
## CAM cycles Chase / Pilot POV / Wide.
class_name TouchControlsOverlay
extends Control

enum Btn { NONE, STICK, JUMP, TRICK, ITEM, UNHOOK, CAM, TOGGLE, FLIP }

const MOUSE_ID: int = -100
const HIT_PAD: float = 12.0
const STICK_DEADZONE_X: float = 0.12
const STICK_BOOST_Y: float = -0.45
const STICK_STOP_Y: float = 0.40
const STICK_BRAKE_Y: float = 0.65

## Session-wide user override from the Touch ON/OFF toggle: -1 = automatic, 0 = off, 1 = on.
static var user_override: int = -1

static func should_show_by_default() -> bool:
	if user_override >= 0:
		return user_override == 1
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()

static func set_user_enabled(on: bool) -> void:
	user_override = 1 if on else 0

static func auto_paddle_default() -> bool:
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available() or user_override == 1

var controls_enabled: bool = false
var auto_paddle: bool = true
var compact: bool = false

# Derived live state from thumbstick + buttons
var left_held: bool = false
var right_held: bool = false
var stop_held: bool = false
var boost_held: bool = false
var jump_held: bool = false
var trick_held: bool = false
var unhook_held: bool = false

var _stick_center: Vector2 = Vector2(140.0, 560.0)
var _stick_radius: float = 112.0
var _stick_vec: Vector2 = Vector2.ZERO       # normalized (-1..1), length <= 1
var _stick_pointer_id: int = -9999

# Latched "just pressed" edges (consumed by the simulation sampler)
var _jump_edge: bool = false
var _flip_edge: bool = false   # v0.4.1 dedicated touch FLIP button
var _item_edge: bool = false
var _cam_edge: bool = false
var _toggle_edge: bool = false

## Set by the race each frame: P1 currently has a Hook or Anchor attached.
var attachment_active: bool = false

## touch index (or MOUSE_ID) -> Btn
var _pointers: Dictionary = {}
var _rects: Dictionary = {}   # Btn -> Rect2
var _pulse_t: float = 0.0
var _pulse_redraw_acc: float = 0.0
var _last_draw_sig: String = ""
var redraw_count: int = 0
var toggle_button_visible: bool = true

func _ready() -> void:
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	auto_paddle = auto_paddle_default()
	set_controls_enabled(should_show_by_default())
	set_process(true)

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
	_stick_pointer_id = -9999
	_stick_vec = Vector2.ZERO
	_refresh_held()

func get_stick_center() -> Vector2:
	if _rects.is_empty():
		_layout()
	return _stick_center

func get_stick_radius() -> float:
	if _rects.is_empty():
		_layout()
	return _stick_radius

func get_stick_vector() -> Vector2:
	return _stick_vec

# ------------------------------------------------------------------------------
# Layout — Large Circular Left Thumbstick + Generous Right-Side Action Buttons
# ------------------------------------------------------------------------------

func _layout() -> void:
	_rects.clear()
	var vs: Vector2 = size
	if vs.x < 10.0 or vs.y < 10.0:
		vs = Vector2(1280.0, 720.0)
	var base_h: float = vs.y * (0.5 if compact else 1.0)
	var s: float = clampf(minf(vs.x / 1280.0, base_h / 720.0), 0.65, 1.55)
	var m: float = 22.0 * s
	var gap: float = 16.0 * s
	var bottom: float = (vs.y * 0.5 - 12.0 * s) if compact else (vs.y - m)

	# Left thumb: large lightly rendered circular thumbstick (~24-28% of viewport height)
	_stick_radius = clampf(base_h * 0.165, 86.0 * s, 155.0 * s)
	_stick_center = Vector2(m + _stick_radius + 12.0 * s, bottom - _stick_radius - 6.0 * s)
	_rects[Btn.STICK] = Rect2(_stick_center - Vector2(_stick_radius, _stick_radius), Vector2(_stick_radius * 2.0, _stick_radius * 2.0))

	# Right thumb: much larger, comfortable action buttons arced around JUMP/DIVE!
	var rx_r: float = vs.x - m
	var jump_sz: float = 158.0 * s
	_rects[Btn.JUMP] = Rect2(rx_r - jump_sz, bottom - jump_sz, jump_sz, jump_sz)

	var act_w: float = 136.0 * s
	var act_h: float = 92.0 * s
	# ITEM sits comfortably to the left of JUMP/DIVE
	_rects[Btn.ITEM] = Rect2(rx_r - jump_sz - gap - act_w, bottom - act_h - 14.0 * s, act_w, act_h)
	# TRICK sits right above JUMP/DIVE
	_rects[Btn.TRICK] = Rect2(rx_r - act_w, bottom - jump_sz - gap - act_h, act_w, act_h)

	# UNHOOK: large pulsing centre-bottom button when Hooked / Anchored
	var uh_w: float = 276.0 * s
	var uh_h: float = 90.0 * s
	_rects[Btn.UNHOOK] = Rect2(vs.x * 0.5 - uh_w * 0.5, bottom - uh_h - (54.0 * s if not compact else 0.0), uh_w, uh_h)

	# v0.4.1 FLIP: dedicated Backflip pill to the left of TRICK (above ITEM), so JUMP/DIVE never flips.
	var flip_w: float = 104.0 * s
	var flip_h: float = 70.0 * s
	_rects[Btn.FLIP] = Rect2(rx_r - act_w - gap - flip_w, bottom - jump_sz - gap - act_h + (act_h - flip_h) * 0.5, flip_w, flip_h)

	# CAM: comfortably sized top-right button left of minimap
	var cam_w: float = 104.0 * s
	var cam_h: float = 52.0 * s
	_rects[Btn.CAM] = Rect2(vs.x - 208.0 - cam_w - 14.0 * s, 60.0 * s, cam_w, cam_h)

	# Touch ON/OFF toggle: top-left under the HUD timer panel
	var tg_w: float = 114.0 * s
	var tg_h: float = 36.0 * s
	_rects[Btn.TOGGLE] = Rect2(m, 152.0 * s if not compact else 96.0 * s, tg_w, tg_h)

func button_rect(b: int) -> Rect2:
	if _rects.is_empty():
		_layout()
	return _rects.get(b, Rect2())

func _button_at(p: Vector2) -> int:
	if _rects.is_empty():
		_layout()
	if toggle_button_visible and _rects.has(Btn.TOGGLE):
		if (_rects[Btn.TOGGLE] as Rect2).grow(HIT_PAD).has_point(p):
			return Btn.TOGGLE
	if not controls_enabled:
		return Btn.NONE
	# Check circular thumbstick with generous 18% outer grab pad
	if p.distance_to(_stick_center) <= _stick_radius * 1.18:
		return Btn.STICK
	var order: Array = [Btn.JUMP, Btn.TRICK, Btn.ITEM, Btn.CAM, Btn.FLIP]
	if attachment_active or unhook_held:
		order.append(Btn.UNHOOK)
	for b: int in order:
		var r: Rect2 = _rects[b]
		if r.grow(HIT_PAD).has_point(p):
			return b
	return Btn.NONE

# ------------------------------------------------------------------------------
# Pointer tracking (multi-touch + continuous analog thumbstick tracking)
# ------------------------------------------------------------------------------

func _update_stick_from_pos(p: Vector2) -> void:
	var raw: Vector2 = (p - _stick_center) / maxf(_stick_radius, 1.0)
	if raw.length() > 1.0:
		raw = raw.normalized()
	_stick_vec = raw

func _press_pointer(id: int, p: Vector2) -> bool:
	var b: int = _button_at(p)
	if b == Btn.NONE:
		return false
	_pointers[id] = b
	if b == Btn.STICK:
		_stick_pointer_id = id
		_update_stick_from_pos(p)
	else:
		_on_button_down(b)
	_refresh_held()
	return true

func _move_pointer(id: int, p: Vector2) -> void:
	if id == _stick_pointer_id:
		# Continue tracking thumbstick smoothly even if finger drags outside the circle!
		_update_stick_from_pos(p)
		_refresh_held()

func _release_pointer(id: int) -> void:
	if id == _stick_pointer_id:
		_stick_pointer_id = -9999
		_stick_vec = Vector2.ZERO
	if _pointers.has(id):
		_pointers.erase(id)
	_refresh_held()

func _on_button_down(b: int) -> void:
	match b:
		Btn.JUMP:
			_jump_edge = true
		Btn.ITEM:
			_item_edge = true
		Btn.FLIP:
			_flip_edge = true
		Btn.CAM:
			_cam_edge = true
		Btn.TOGGLE:
			toggle_controls()
			_toggle_edge = true

func _refresh_held() -> void:
	left_held = _stick_vec.x < -STICK_DEADZONE_X
	right_held = _stick_vec.x > STICK_DEADZONE_X
	boost_held = _stick_vec.y < STICK_BOOST_Y
	stop_held = _stick_vec.y > STICK_STOP_Y
	jump_held = false
	trick_held = false
	unhook_held = false
	for id: int in _pointers.keys():
		match int(_pointers[id]):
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
			if _pointers.has(t.index) or t.index == _stick_pointer_id:
				_release_pointer(t.index)
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event as InputEventScreenDrag
		if _pointers.has(d.index) or d.index == _stick_pointer_id:
			_move_pointer(d.index, _to_local(d.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		# Ignore emulated mouse events synthesized from real touches
		if mb.device == -1:
			return
		if mb.pressed:
			if _press_pointer(MOUSE_ID, _to_local(mb.position)):
				get_viewport().set_input_as_handled()
		else:
			if _pointers.has(MOUSE_ID) or MOUSE_ID == _stick_pointer_id:
				_release_pointer(MOUSE_ID)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device != -1 and (_pointers.has(MOUSE_ID) or MOUSE_ID == _stick_pointer_id):
			_move_pointer(MOUSE_ID, _to_local(mm.position))
			get_viewport().set_input_as_handled()

func _to_local(vp_pos: Vector2) -> Vector2:
	return vp_pos - global_position

func _process(delta: float) -> void:
	if controls_enabled and attachment_active:
		_pulse_t += delta * 6.0
		_pulse_redraw_acc += delta
		if _pulse_redraw_acc >= 0.066:
			_pulse_redraw_acc = 0.0
			queue_redraw()
	else:
		_pulse_redraw_acc = 0.0

# ------------------------------------------------------------------------------
# Public state accessors for thames_race.gd & tests
# ------------------------------------------------------------------------------

func is_active() -> bool:
	return controls_enabled

func get_throttle() -> float:
	if not controls_enabled:
		return 0.0
	if unhook_held:
		return 0.0
	if _stick_vec.y >= STICK_BRAKE_Y:
		return -1.0
	if _stick_vec.y > STICK_STOP_Y:
		return 0.0
	return 1.0 if auto_paddle else 0.0

func get_steer() -> float:
	if not controls_enabled:
		return 0.0
	var ax: float = absf(_stick_vec.x)
	if ax <= STICK_DEADZONE_X:
		return 0.0
	var mag: float = clampf((ax - STICK_DEADZONE_X) / (1.0 - STICK_DEADZONE_X), 0.0, 1.0)
	return signf(_stick_vec.x) * mag

func is_boost_held() -> bool:
	return controls_enabled and boost_held

func is_jump_held() -> bool:
	return controls_enabled and jump_held

func is_trick_held() -> bool:
	return controls_enabled and trick_held

func is_unhook_held() -> bool:
	return controls_enabled and unhook_held

func consume_jump_pressed() -> bool:
	var v: bool = _jump_edge
	_jump_edge = false
	return controls_enabled and v

func consume_item_pressed() -> bool:
	var v: bool = _item_edge
	_item_edge = false
	return controls_enabled and v

func consume_cam_pressed() -> bool:
	var v: bool = _cam_edge
	_cam_edge = false
	return controls_enabled and v

func consume_toggle_pressed() -> bool:
	var v: bool = _toggle_edge
	_toggle_edge = false
	return v

func consume_jump_edge() -> bool:
	return consume_jump_pressed()

## v0.4.1: dedicated FLIP button edge (Backflip mid-air). JUMP / DIVE never flips.
func consume_flip_edge() -> bool:
	var v: bool = _flip_edge
	_flip_edge = false
	return controls_enabled and v

func consume_item_edge() -> bool:
	return consume_item_pressed()

func consume_cam_edge() -> bool:
	return consume_cam_pressed()

func consume_toggle_edge() -> bool:
	return consume_toggle_pressed()

## Programmatic test helpers
func simulate_press(b: int, pointer_id: int = 1) -> void:
	if _rects.is_empty():
		_layout()
	if b == Btn.STICK:
		_press_pointer(pointer_id, _stick_center)
	elif _rects.has(b):
		_press_pointer(pointer_id, (_rects[b] as Rect2).get_center())

func simulate_stick(norm_vec: Vector2, pointer_id: int = 0) -> void:
	if _rects.is_empty():
		_layout()
	var clamped: Vector2 = norm_vec if norm_vec.length() <= 1.0 else norm_vec.normalized()
	var target: Vector2 = _stick_center + clamped * _stick_radius
	if _stick_pointer_id != pointer_id:
		_press_pointer(pointer_id, target)
	else:
		_move_pointer(pointer_id, target)

func simulate_release(pointer_id: int = 1) -> void:
	_release_pointer(pointer_id)

# ------------------------------------------------------------------------------
# Drawing — Lightly Rendered Translucent Thumbstick + Clean Large Buttons
# ------------------------------------------------------------------------------

func _draw() -> void:
	redraw_count += 1
	if _rects.is_empty():
		_layout()
	var font: Font = ThemeDB.fallback_font
	var s: float = clampf(minf(size.x / 1280.0, size.y / 720.0), 0.65, 1.55)

	if toggle_button_visible and _rects.has(Btn.TOGGLE):
		var tg_col: Color = Color(0.10, 0.42, 0.56, 0.72) if controls_enabled else Color(0.06, 0.14, 0.22, 0.58)
		_draw_pill(_rects[Btn.TOGGLE], tg_col, Color(0.75, 0.94, 1.0, 0.45), "Touch: ON" if controls_enabled else "Touch: OFF", font, int(13.0 * s))

	if not controls_enabled:
		return

	# 1. Left Thumb: Lightly rendered translucent circular thumbstick
	_draw_thumbstick(font, s)

	# 2. Right Thumb: Large JUMP/DIVE circle + TRICK + ITEM pills
	var jr: Rect2 = _rects[Btn.JUMP]
	var jc: Vector2 = jr.get_center()
	var jrad: float = jr.size.x * 0.5
	var j_fill: Color = Color(0.14, 0.76, 0.96, 0.72) if jump_held else Color(0.06, 0.36, 0.52, 0.38)
	var j_ring: Color = Color(0.90, 0.99, 1.0, 0.85) if jump_held else Color(0.72, 0.94, 1.0, 0.52)
	draw_circle(jc, jrad, j_fill)
	draw_arc(jc, jrad, 0.0, TAU, 48, j_ring, 3.0 * s, true)
	_draw_centered_text(font, jc + Vector2(0.0, -7.0 * s), "JUMP", int(22.0 * s), Color(0.98, 1.0, 1.0, 0.94))
	_draw_centered_text(font, jc + Vector2(0.0, 16.0 * s), "HOLD = DIVE", int(12.0 * s), Color(0.84, 0.97, 1.0, 0.82))

	_draw_pill(
		_rects[Btn.TRICK],
		Color(0.62, 0.30, 0.92, 0.72) if trick_held else Color(0.20, 0.12, 0.34, 0.38),
		Color(0.92, 0.82, 1.0, 0.65),
		"TRICK",
		font,
		int(20.0 * s)
	)
	_draw_pill(
		_rects[Btn.ITEM],
		Color(0.95, 0.68, 0.12, 0.72) if _pointers.values().has(Btn.ITEM) else Color(0.32, 0.24, 0.06, 0.38),
		Color(1.0, 0.90, 0.55, 0.65),
		"ITEM",
		font,
		int(20.0 * s)
	)

	# v0.4.1 dedicated FLIP pill
	if _rects.has(Btn.FLIP):
		var flip_down: bool = _pointers.values().has(Btn.FLIP)
		_draw_pill(
			_rects[Btn.FLIP],
			Color(0.98, 0.52, 0.22, 0.74) if flip_down else Color(0.36, 0.18, 0.06, 0.38),
			Color(1.0, 0.84, 0.62, 0.65),
			"FLIP",
			font,
			int(18.0 * s)
		)

	# 3. Pulsing UNHOOK button when Hooked / Anchored
	if attachment_active or unhook_held:
		var pulse: float = 0.5 + 0.5 * sin(_pulse_t)
		var uh_bg: Color = Color(0.96, 0.24, 0.16, 0.84) if unhook_held else Color(0.86, 0.20, 0.14, 0.52 + 0.26 * pulse)
		_draw_pill(_rects[Btn.UNHOOK], uh_bg, Color(1.0, 0.92, 0.45, 0.90), "CLEAR ANCHOR", font, int(20.0 * s))

	# 4. CAM button top-right
	_draw_pill(_rects[Btn.CAM], Color(0.06, 0.16, 0.26, 0.46), Color(0.75, 0.94, 1.0, 0.48), "CAM", font, int(15.0 * s))

func _draw_thumbstick(font: Font, s: float) -> void:
	var c: Vector2 = _stick_center
	var r: float = _stick_radius

	# Very light translucent base circle so the river shines cleanly underneath!
	draw_circle(c, r, Color(0.05, 0.16, 0.26, 0.22))
	draw_arc(c, r, 0.0, TAU, 56, Color(0.84, 0.96, 1.0, 0.34), 2.5 * s, true)
	draw_arc(c, r * 0.34, 0.0, TAU, 32, Color(0.84, 0.96, 1.0, 0.14), 1.5 * s, true)

	# Subtle directional cue labels inside the rim
	var boost_col: Color = Color(1.0, 0.86, 0.22, 0.96) if boost_held else Color(0.92, 0.98, 1.0, 0.46)
	var stop_col: Color = Color(1.0, 0.38, 0.34, 0.96) if stop_held else Color(0.92, 0.98, 1.0, 0.44)
	var left_col: Color = Color(0.45, 0.95, 1.0, 0.92) if left_held else Color(0.92, 0.98, 1.0, 0.38)
	var right_col: Color = Color(0.45, 0.95, 1.0, 0.92) if right_held else Color(0.92, 0.98, 1.0, 0.38)

	# Warm gold glow on top arc when BOOST engaged; soft red glow on bottom arc when STOP engaged
	if boost_held:
		draw_arc(c, r, -PI * 0.78, -PI * 0.22, 24, Color(1.0, 0.80, 0.16, 0.86), 6.0 * s, true)
	if stop_held:
		draw_arc(c, r, PI * 0.22, PI * 0.78, 24, Color(0.98, 0.28, 0.24, 0.86), 6.0 * s, true)

	_draw_centered_text(font, c + Vector2(0.0, -r * 0.74), "BOOST", int(13.0 * s), boost_col)
	_draw_centered_text(font, c + Vector2(0.0, r * 0.78), "STOP", int(13.0 * s), stop_col)
	_draw_centered_text(font, c + Vector2(-r * 0.76, 4.0 * s), "<", int(18.0 * s), left_col)
	_draw_centered_text(font, c + Vector2(r * 0.76, 4.0 * s), ">", int(18.0 * s), right_col)

	# Smooth moving inner thumb knob
	var knob_pos: Vector2 = c + _stick_vec * (r * 0.66)
	var knob_r: float = r * 0.32
	var knob_fill: Color = Color(0.82, 0.96, 1.0, 0.34)
	var knob_ring: Color = Color(0.94, 0.99, 1.0, 0.68)
	if boost_held:
		knob_fill = Color(1.0, 0.78, 0.16, 0.62)
		knob_ring = Color(1.0, 0.95, 0.60, 0.95)
	elif stop_held:
		knob_fill = Color(0.96, 0.28, 0.24, 0.58)
		knob_ring = Color(1.0, 0.75, 0.72, 0.92)
	elif _stick_pointer_id != -9999:
		knob_fill = Color(0.24, 0.84, 0.98, 0.48)
		knob_ring = Color(0.88, 0.99, 1.0, 0.90)
	draw_circle(knob_pos, knob_r, knob_fill)
	draw_arc(knob_pos, knob_r, 0.0, TAU, 36, knob_ring, 2.5 * s, true)

func _draw_pill(r: Rect2, fill: Color, border: Color, label: String, font: Font, font_size: int) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.28))
	draw_style_box(sb, r)
	_draw_centered_text(font, r.get_center() + Vector2(0.0, font_size * 0.32), label, font_size, Color(0.97, 0.99, 1.0, 0.94))

func _draw_centered_text(font: Font, pos: Vector2, text: String, font_size: int, col: Color) -> void:
	if font == null or text.is_empty():
		return
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(pos.x - tw * 0.5, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
