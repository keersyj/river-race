## Keersy River Race v0.4.4 — reusable Fullscreen toggle button.
##
## Draws a crisp vector four-corner icon in _draw() (never relies on font glyphs, which can
## render as tofu boxes in Godot's default Web font):
##   - windowed:   outward L-brackets  = "Enter Fullscreen"
##   - fullscreen: inward  L-brackets  = "Exit Fullscreen"
##
## Web: toggles the browser Fullscreen API on document.documentElement (fallback #canvas) through a
## small JS helper called synchronously from the button press (a real user gesture, which browsers
## require). Desktop: toggles DisplayServer window mode FULLSCREEN <-> WINDOWED.
class_name FullscreenToggleButton
extends Button

## Emitted after a toggle attempt. now_fullscreen is the best-known state right after the call.
signal fullscreen_toggled(now_fullscreen: bool)
## Emitted when fullscreen is not available in this browser (e.g. iPhone Safari).
signal fullscreen_unsupported()

const POLL_INTERVAL_SEC: float = 0.25
const UNSUPPORTED_HINT: String = "Tip: Share → Add to Home Screen for fullscreen"

## JS: returns 1 if fullscreen, 0 if not, -1 if the Fullscreen API is unsupported.
const JS_STATE: String = "(function(){try{var d=document;var e=d.documentElement||{};var c=d.getElementById('canvas')||{};var supported=!!(e.requestFullscreen||e.webkitRequestFullscreen||e.msRequestFullscreen||c.requestFullscreen||c.webkitRequestFullscreen);if(!supported){return -1;}return (d.fullscreenElement||d.webkitFullscreenElement||d.msFullscreenElement)?1:0;}catch(err){return -1;}})()"

## JS: toggles fullscreen. Returns 1 if now (requested) fullscreen, 0 if exited, -1 if unsupported.
const JS_TOGGLE: String = "(function(){try{var d=document;var e=d.documentElement;var c=d.getElementById('canvas');var fs=d.fullscreenElement||d.webkitFullscreenElement||d.msFullscreenElement;if(fs){var ex=d.exitFullscreen||d.webkitExitFullscreen||d.msExitFullscreen;if(ex){var pe=ex.call(d);if(pe&&pe.catch){pe.catch(function(){});}}return 0;}var t=e;var req=t&&(t.requestFullscreen||t.webkitRequestFullscreen||t.msRequestFullscreen);if(!req&&c){t=c;req=c.requestFullscreen||c.webkitRequestFullscreen||c.msRequestFullscreen;}if(!req){return -1;}try{var p=req.call(t);if(p&&p.catch){p.catch(function(){if(t!==c&&c){try{var r2=(c.requestFullscreen||c.webkitRequestFullscreen);if(r2){var p2=r2.call(c);if(p2&&p2.catch){p2.catch(function(){});}}}catch(e2){}}});}}catch(e3){if(c&&c!==t){var r3=(c.requestFullscreen||c.webkitRequestFullscreen);if(r3){r3.call(c);}else{return -1;}}else{return -1;}}try{var mob=/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent||'')||(window.matchMedia&&window.matchMedia('(pointer: coarse)').matches);if(mob&&screen.orientation&&screen.orientation.lock){var po=screen.orientation.lock('landscape');if(po&&po.catch){po.catch(function(){});}}}catch(e4){}return 1;}catch(err){return -1;}})()"

var _fullscreen: bool = false
var _poll_accum: float = 0.0
var _hint_label: Label = null
var _hint_timer: float = 0.0
## Test hook: counts toggles performed.
var toggle_count: int = 0

func _init() -> void:
	name = "FullscreenToggleButton"
	text = ""
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(44, 36)
	tooltip_text = "Fullscreen"

func _ready() -> void:
	_apply_styles()
	pressed.connect(_on_pressed)
	_refresh_state(true)
	set_process(true)

func _apply_styles() -> void:
	var normal: StyleBoxFlat = _sb(Color(0.06, 0.16, 0.25, 0.88), Color(0.36, 0.76, 0.92, 0.85))
	var hover: StyleBoxFlat = _sb(Color(0.12, 0.32, 0.46, 0.95), Color(0.62, 0.92, 1.0, 1.0))
	var pressed_sb: StyleBoxFlat = _sb(Color(0.20, 0.48, 0.62, 1.0), Color(1.0, 0.92, 0.45, 1.0))
	add_theme_stylebox_override(&"normal", normal)
	add_theme_stylebox_override(&"hover", hover)
	add_theme_stylebox_override(&"pressed", pressed_sb)
	add_theme_stylebox_override(&"hover_pressed", pressed_sb)
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	add_theme_stylebox_override(&"disabled", normal)

func _sb(bg: Color, border: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(4)
	return sb

func _process(delta: float) -> void:
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL_SEC:
		_poll_accum = 0.0
		_refresh_state(false)
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_label != null:
			_hint_label.modulate.a = clampf(_hint_timer / 0.6, 0.0, 1.0)
			if _hint_timer <= 0.0:
				_hint_label.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_RESIZED or what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_inside_tree():
			_refresh_state(false)

func is_web() -> bool:
	return OS.has_feature("web")

## Current fullscreen state (queries the platform).
func query_fullscreen() -> bool:
	if is_web():
		var v: Variant = JavaScriptBridge.eval(JS_STATE, true)
		return _to_int(v) == 1
	var mode: int = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func is_fullscreen() -> bool:
	return _fullscreen

func is_supported() -> bool:
	if is_web():
		var v: Variant = JavaScriptBridge.eval(JS_STATE, true)
		return _to_int(v) >= 0
	return true

static func _to_int(v: Variant) -> int:
	if v is float or v is int:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return int(v)
	return 0

func _platform_state_unavailable() -> bool:
	return not is_web() and DisplayServer.get_name() == "headless"

func _refresh_state(force: bool) -> void:
	if _platform_state_unavailable():
		return
	var fs: bool = query_fullscreen()
	if fs != _fullscreen or force:
		_fullscreen = fs
		tooltip_text = "Exit Fullscreen" if fs else "Fullscreen"
		queue_redraw()

## Toggle fullscreen. Must be called from a user gesture on Web (Button.pressed qualifies).
func toggle_fullscreen() -> bool:
	toggle_count += 1
	if is_web():
		var v: Variant = JavaScriptBridge.eval(JS_TOGGLE, true)
		var r: int = _to_int(v)
		if r < 0:
			_show_unsupported_hint()
			fullscreen_unsupported.emit()
			return false
		_fullscreen = r == 1
	else:
		# Headless has no real window (mode never changes), so trust the tracked state there.
		var currently: bool = _fullscreen if _platform_state_unavailable() else query_fullscreen()
		if currently:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			_fullscreen = false
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			_fullscreen = true if _platform_state_unavailable() else query_fullscreen()
	tooltip_text = "Exit Fullscreen" if _fullscreen else "Fullscreen"
	queue_redraw()
	fullscreen_toggled.emit(_fullscreen)
	return _fullscreen

func _on_pressed() -> void:
	toggle_fullscreen()

func _show_unsupported_hint() -> void:
	tooltip_text = UNSUPPORTED_HINT
	if _hint_label == null:
		_hint_label = Label.new()
		_hint_label.name = "FullscreenHint"
		_hint_label.text = UNSUPPORTED_HINT
		_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint_label.add_theme_font_size_override(&"font_size", 18)
		_hint_label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.6))
		_hint_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.06, 0.10, 0.95))
		_hint_label.add_theme_constant_override(&"outline_size", 6)
		_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(_hint_label)
	_hint_label.reset_size()
	var w: float = maxf(_hint_label.get_minimum_size().x, 360.0)
	_hint_label.size = Vector2(w, 28)
	_hint_label.position = Vector2(size.x - w, size.y + 6.0)
	_hint_label.visible = true
	_hint_label.modulate.a = 1.0
	_hint_timer = 4.0

func _draw() -> void:
	var s: Vector2 = size
	var m: float = minf(s.x, s.y)
	var pad: float = m * 0.24
	var arm: float = m * 0.22
	var w: float = maxf(2.5, m * 0.085)
	var col: Color = Color(1.0, 0.94, 0.55) if _fullscreen else Color(0.93, 0.98, 1.0)
	if is_hovered() or button_pressed:
		col = Color(1.0, 1.0, 1.0)
	var l: float = pad
	var t: float = pad
	var r: float = s.x - pad
	var b: float = s.y - pad
	if not _fullscreen:
		# Outward brackets: corner sits at the outer edge, arms point inward.
		_bracket(Vector2(l, t), Vector2(1, 0), Vector2(0, 1), arm, w, col)
		_bracket(Vector2(r, t), Vector2(-1, 0), Vector2(0, 1), arm, w, col)
		_bracket(Vector2(r, b), Vector2(-1, 0), Vector2(0, -1), arm, w, col)
		_bracket(Vector2(l, b), Vector2(1, 0), Vector2(0, -1), arm, w, col)
	else:
		# Inward brackets: corner sits inside, arms point outward toward the edges.
		var ix: float = l + arm * 0.95
		var iy: float = t + arm * 0.95
		var rx: float = r - arm * 0.95
		var by: float = b - arm * 0.95
		_bracket(Vector2(ix, iy), Vector2(-1, 0), Vector2(0, -1), arm, w, col)
		_bracket(Vector2(rx, iy), Vector2(1, 0), Vector2(0, -1), arm, w, col)
		_bracket(Vector2(rx, by), Vector2(1, 0), Vector2(0, 1), arm, w, col)
		_bracket(Vector2(ix, by), Vector2(-1, 0), Vector2(0, 1), arm, w, col)

func _bracket(corner: Vector2, dx: Vector2, dy: Vector2, arm: float, w: float, col: Color) -> void:
	var h: float = w * 0.5
	# Extend each arm by h so the corner joint is square and solid.
	draw_line(corner - dx * h, corner + dx * arm, col, w, true)
	draw_line(corner - dy * h, corner + dy * arm, col, w, true)
