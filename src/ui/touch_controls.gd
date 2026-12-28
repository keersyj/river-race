## Keersy River Race v0.5.0 — Always-Visible Circle Controller + Mobile Touch Action Controls.
##
## Circle controller (bottom-left) is visible on BOTH keyboard (desktop) and mobile:
##   - Shows faint concentric rings at 1/3 and 2/3 effort so effort levels are immediately readable.
##   - Keyboard (WASD / Arrows): pointer steps 1/3 per tap or moves smoothly 0 -> full in 1 s on hold,
##     staying where left until moved back.
##   - Mobile touch: pointer follows the thumb inside the circle while held and returns to centre on release.
##   - When energy is empty (exhausted), effort is capped at 1/3 and the 1/3 ring highlights in amber/red.
##
## Right-side action buttons (JUMP/DIVE, TRICK, FLIP, ITEM, CAM, UNHOOK) show when Touch Controls are ON.
class_name TouchControlsOverlay
extends Control

enum Btn { NONE, STICK, JUMP, TRICK, ITEM, UNHOOK, CAM, TOGGLE, FLIP }

const MOUSE_ID: int = -100
const HIT_PAD: float = 12.0
const STICK_DEADZONE_X: float = 0.06
const EFFORT_ONE_THIRD: float = 1.0 / 3.0
const EFFORT_TWO_THIRDS: float = 2.0 / 3.0

## Session-wide user override from the Touch ON/OFF toggle: -1 = automatic, 0 = off, 1 = on.
static var user_override: int = -1

static func should_show_by_default() -> bool:
	if user_override >= 0:
		return user_override == 1
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()

static func set_user_enabled(on: bool) -> void:
	user_override = 1 if on else 0

static func auto_paddle_default() -> bool:
	return false

var controls_enabled: bool = false
var auto_paddle: bool = false
var compact: bool = false

# Derived live state from thumbstick + buttons
var left_held: bool = false
var right_held: bool = false
var stop_held: bool = false
var boost_held: bool = false
var jump_held: bool = false
var trick_held: bool = false
var unhook_held: bool = false

var _stick_center: Vector2 = Vector2(133.0, 593.0)
var _stick_radius: float = 100.0
var _stick_vec: Vector2 = Vector2.ZERO       # screen-space (-1..1), +y = down, length <= 1
var _stick_pointer_id: int = -9999

# v0.5.0 display state synced from CircleControllerState (x=steer, y=+fwd/-back)
var _display_ptr: Vector2 = Vector2.ZERO
var _display_exhausted: bool = false
var _p2_visible: bool = false
var _p2_stick_center: Vector2 = Vector2(96.0, 620.0)
var _p2_display_ptr: Vector2 = Vector2.ZERO
var _p2_display_exhausted: bool = false

# Latched "just pressed" edges (consumed by the simulation sampler)
var _jump_edge: bool = false
var _flip_edge: bool = false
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
	return controls_enabled

func _release_all() -> void:
	_pointers.clear()
	_stick_pointer_id = -9999
	_stick_vec = Vector2.ZERO
	_refresh_held()

## v0.5.0: Syncs P1's displayed circle pointer (x=steer, y=+fwd/-back) and exhausted cap.
## Diff-checked so idle frames trigger zero redraws.
func set_display_pointer(ptr: Vector2, is_exhausted: bool) -> void:
	var qx: int = int(round(ptr.x * 100.0))
	var qy: int = int(round(ptr.y * 100.0))
	var sig: String = "%d,%d,%d" % [qx, qy, 1 if is_exhausted else 0]
	if sig == _last_draw_sig:
		return
	_last_draw_sig = sig
	_display_ptr = ptr
	_display_exhausted = is_exhausted
	queue_redraw()

## v0.5.0: Optional P2 circle controller display in split-screen.
func set_p2_display_pointer(ptr: Vector2, is_exhausted: bool, show_p2: bool = true) -> void:
	var changed: bool = (_p2_visible != show_p2) or (_p2_display_exhausted != is_exhausted) or (_p2_display_ptr.distance_to(ptr) > 0.008)
	_p2_visible = show_p2
	_p2_display_ptr = ptr
	_p2_display_exhausted = is_exhausted
	if changed:
		queue_redraw()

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

func is_stick_touched() -> bool:
	return _stick_pointer_id != -9999

## Returns the touch stick in CircleControllerState coordinates: x=steer (-1..+1), y=+forward/-back (-1..+1).
func get_stick_control_vector() -> Vector2:
	if _stick_pointer_id == -9999:
		return Vector2.ZERO
	var v: Vector2 = Vector2(_stick_vec.x, -_stick_vec.y)
	if v.length_squared() > 1.0:
		v = v.normalized()
	return v

# ------------------------------------------------------------------------------
# Layout — Circle Controller (bottom-left) + Right-Side Action Buttons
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

	# Bottom-left Circle Controller (~100 px radius at 720p; compact ~58 px in split-screen)
	if compact:
		_stick_radius = clampf(base_h * 0.16, 48.0, 66.0)
		_stick_center = Vector2(18.0 + _stick_radius, bottom - _stick_radius - 2.0)
		_p2_stick_center = Vector2(18.0 + _stick_radius, vs.y - 12.0 * s - _stick_radius - 2.0)
	else:
		_stick_radius = clampf(base_h * 0.140, 82.0 * s, 118.0 * s)
		_stick_center = Vector2(m + _stick_radius + 10.0 * s, bottom - _stick_radius - 4.0 * s)
		_p2_stick_center = _stick_center
	_rects[Btn.STICK] = Rect2(_stick_center - Vector2(_stick_radius, _stick_radius), Vector2(_stick_radius * 2.0, _stick_radius * 2.0))

	# Right thumb: large comfortable action buttons arced around JUMP/DIVE
	var rx_r: float = vs.x - m
	var jump_sz: float = 158.0 * s
	_rects[Btn.JUMP] = Rect2(rx_r - jump_sz, bottom - jump_sz, jump_sz, jump_sz)

	var act_w: float = 136.0 * s
	var act_h: float = 92.0 * s
	_rects[Btn.ITEM] = Rect2(rx_r - jump_sz - gap - act_w, bottom - act_h - 14.0 * s, act_w, act_h)
	_rects[Btn.TRICK] = Rect2(rx_r - act_w, bottom - jump_sz - gap - act_h, act_w, act_h)

	# UNHOOK: pulsing centre-bottom button when Hooked / Anchored
	var uh_w: float = 276.0 * s
	var uh_h: float = 90.0 * s
	_rects[Btn.UNHOOK] = Rect2(vs.x * 0.5 - uh_w * 0.5, bottom - uh_h - (54.0 * s if not compact else 0.0), uh_w, uh_h)

	# Dedicated FLIP pill to the left of TRICK (above ITEM)
	var flip_w: float = 104.0 * s
	var flip_h: float = 70.0 * s
	_rects[Btn.FLIP] = Rect2(rx_r - act_w - gap - flip_w, bottom - jump_sz - gap - act_h + (act_h - flip_h) * 0.5, flip_w, flip_h)

	# CAM: top-right button left of minimap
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
# Pointer tracking (multi-touch + continuous analog circle tracking)
# ------------------------------------------------------------------------------

func _update_stick_from_pos(p: Vector2) -> void:
	var raw: Vector2 = (p - _stick_center) / maxf(_stick_radius, 1.0)
	if raw.length() > 1.0:
		raw = raw.normalized()
	_stick_vec = raw
	_display_ptr = Vector2(_stick_vec.x, -_stick_vec.y)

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
		_update_stick_from_pos(p)
		_refresh_held()

func _release_pointer(id: int) -> void:
	if id == _stick_pointer_id:
		_stick_pointer_id = -9999
		_stick_vec = Vector2.ZERO
		_display_ptr = Vector2.ZERO
	if _pointers.has(id):
		_pointers.erase(id)
	_refresh_held()

func _on_button_down(b: int) -> void:
	match b:
		Btn.JUMP: _jump_edge = true
		Btn.ITEM: _item_edge = true
		Btn.FLIP: _flip_edge = true
		Btn.CAM: _cam_edge = true
		Btn.TOGGLE:
			toggle_controls()
			_toggle_edge = true

func _refresh_held() -> void:
	left_held = _stick_vec.x < -STICK_DEADZONE_X
	right_held = _stick_vec.x > STICK_DEADZONE_X
	boost_held = false
	stop_held = _stick_vec.y > 0.20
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
	if not controls_enabled or unhook_held:
		return 0.0
	return clampf(-_stick_vec.y, -1.0, 1.0)

func get_steer() -> float:
	if not controls_enabled:
		return 0.0
	var ax: float = absf(_stick_vec.x)
	if ax <= STICK_DEADZONE_X:
		return 0.0
	var mag: float = clampf((ax - STICK_DEADZONE_X) / (1.0 - STICK_DEADZONE_X), 0.0, 1.0)
	return signf(_stick_vec.x) * mag

func is_boost_held() -> bool:
	return false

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
# Drawing — Always-Visible Circle Controller + Optional Right-Side Action Buttons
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

	# 1. Always-visible Circle Controller (P1, plus P2 in split-screen)
	_draw_circle_controller(_stick_center, _stick_radius, _display_ptr, _display_exhausted, font, s, "P1" if _p2_visible else "")
	if _p2_visible and compact:
		_draw_circle_controller(_p2_stick_center, _stick_radius, _p2_display_ptr, _p2_display_exhausted, font, s, "P2")

	if not controls_enabled:
		return

	# 2. Right Thumb: Large JUMP/DIVE circle + TRICK + ITEM + FLIP pills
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

func _draw_circle_controller(c: Vector2, r: float, ptr: Vector2, exhausted: bool, font: Font, s: float, badge: String) -> void:
	# Dark translucent circular backing
	draw_circle(c, r, Color(0.04, 0.11, 0.19, 0.44))

	# If exhausted, tint the outer locked-out zone (1/3..1.0) so the 1/3 cap is unmistakably visible
	if exhausted:
		draw_arc(c, r * 0.67, 0.0, TAU, 48, Color(0.96, 0.28, 0.18, 0.16), r * 0.66, true)

	# Faint crosshairs
	var cross_col: Color = Color(0.78, 0.94, 1.0, 0.16)
	draw_line(c + Vector2(-r * 0.92, 0.0), c + Vector2(r * 0.92, 0.0), cross_col, 1.2 * s, true)
	draw_line(c + Vector2(0.0, -r * 0.92), c + Vector2(0.0, r * 0.92), cross_col, 1.2 * s, true)

	# Outer rim + faint 1/3 and 2/3 effort rings
	var rim_col: Color = Color(0.98, 0.42, 0.26, 0.62) if exhausted else Color(0.84, 0.96, 1.0, 0.46)
	draw_arc(c, r, 0.0, TAU, 56, rim_col, 2.4 * s, true)
	var ring23_col: Color = Color(0.96, 0.45, 0.30, 0.18) if exhausted else Color(0.84, 0.96, 1.0, 0.24)
	draw_arc(c, r * EFFORT_TWO_THIRDS, 0.0, TAU, 44, ring23_col, 1.5 * s, true)
	var ring13_col: Color = Color(1.0, 0.48, 0.20, 0.94) if exhausted else Color(0.45, 0.96, 0.78, 0.32)
	var ring13_w: float = 3.0 * s if exhausted else 1.6 * s
	draw_arc(c, r * EFFORT_ONE_THIRD, 0.0, TAU, 36, ring13_col, ring13_w, true)

	# Directional hints
	var lbl_sz: int = maxi(int(10.0 * s), 9)
	_draw_centered_text(font, c + Vector2(0.0, -r * 0.80), "CAP 1/3" if exhausted else "FWD", lbl_sz, Color(1.0, 0.56, 0.34, 0.94) if exhausted else Color(0.88, 0.97, 1.0, 0.52))
	_draw_centered_text(font, c + Vector2(0.0, r * 0.86), "REV", lbl_sz, Color(0.88, 0.97, 1.0, 0.42))
	if not badge.is_empty():
		_draw_centered_text(font, c + Vector2(-r * 0.68, -r * 0.68), badge, lbl_sz, Color(0.95, 0.98, 1.0, 0.85))

	# Convert ptr (x=steer, y=+fwd) to screen offset (x=steer, y=-fwd)
	# v0.5.1: axes are independent. Do not pull the pointer inside the circle, so a keyboard
	# (full steer, full throttle) pointer stays at the selected throttle level.
	var raw_scr: Vector2 = Vector2(clampf(ptr.x, -1.0, 1.0), -clampf(ptr.y, -1.0, 1.0))
	var eff_scr: Vector2 = raw_scr
	# Exhaustion caps only the throttle axis; steering stays where it is set.
	if exhausted and absf(eff_scr.y) > EFFORT_ONE_THIRD:
		eff_scr.y = signf(eff_scr.y) * EFFORT_ONE_THIRD

	var effort: float = absf(eff_scr.y)
	var knob_fill: Color
	var knob_ring: Color
	if exhausted:
		knob_fill = Color(0.98, 0.38, 0.22, 0.78)
		knob_ring = Color(1.0, 0.82, 0.66, 0.96)
	elif effort > EFFORT_TWO_THIRDS + 0.02:
		knob_fill = Color(1.0, 0.72, 0.14, 0.78)
		knob_ring = Color(1.0, 0.95, 0.64, 0.98)
	elif effort > EFFORT_ONE_THIRD + 0.02:
		knob_fill = Color(0.24, 0.84, 1.0, 0.72)
		knob_ring = Color(0.88, 0.99, 1.0, 0.95)
	else:
		knob_fill = Color(0.22, 0.90, 0.66, 0.64)
		knob_ring = Color(0.82, 1.0, 0.92, 0.92)

	# Ghost target dot if user requested > 1/3 while exhausted
	# Ghost marks the set throttle while the solid knob shows the capped effective throttle.
	if exhausted and absf(raw_scr.y) > EFFORT_ONE_THIRD + 0.04:
		var ghost_pos: Vector2 = c + raw_scr * r
		draw_line(c + eff_scr * r, ghost_pos, Color(1.0, 0.55, 0.36, 0.62), 1.8 * s, true)
		draw_circle(ghost_pos, r * 0.09, Color(1.0, 0.55, 0.36, 0.55))
		draw_arc(ghost_pos, r * 0.11, 0.0, TAU, 20, Color(1.0, 0.78, 0.62, 0.9), 1.8 * s, true)

	# Vector stem + active pointer knob
	var knob_pos: Vector2 = c + eff_scr * r
	if effort > 0.03:
		draw_line(c, knob_pos, knob_ring * Color(1, 1, 1, 0.72), 2.6 * s, true)
	draw_circle(c, 3.0 * s, Color(0.90, 0.98, 1.0, 0.55))
	var knob_r: float = maxf(r * 0.16, 10.0 * s)
	draw_circle(knob_pos, knob_r, knob_fill)
	draw_arc(knob_pos, knob_r, 0.0, TAU, 28, knob_ring, 2.4 * s, true)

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
