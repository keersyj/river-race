## Keersy River Race — Sprint 0 Playtest Main Menu (The Thames).
extends Control

const RACE_SCENE_PATH: String = "res://scenes/thames_race.tscn"

const VESSEL_BLURBS: Dictionary = {
	VesselRoster.LOG_FLUME: "Heavy & rock-steady. Shrugs off waves and shoves lighter rivals aside.",
	VesselRoster.RUBBER_DUCK: "Bouncy all-rounder. Forgiving balance with snappy cornering.",
	VesselRoster.KAYAK: "Fastest & sharpest on the Thames. Watch your tilt through tight bends!",
}

const VESSEL_ACCENTS: Dictionary = {
	VesselRoster.LOG_FLUME: Color(0.72, 0.44, 0.22),
	VesselRoster.RUBBER_DUCK: Color(0.95, 0.78, 0.12),
	VesselRoster.KAYAK: Color(0.92, 0.32, 0.20),
}

var _course_id: String = RaceLaunchConfig.course_id
var _course_buttons: Dictionary = {}
var _course_desc_label: Label = null
var _p1_vessel_id: String = RaceLaunchConfig.p1_vessel_id
var _p2_vessel_id: String = RaceLaunchConfig.p2_vessel_id
var _quality_preset: QualitySettings.Preset = RaceLaunchConfig.ensure_default_quality()

var _vessel_buttons: Dictionary = {}
var _p2_option: OptionButton = null
var _quality_option: OptionButton = null
var _camera_option: OptionButton = null
var _ip_input: LineEdit = null
var _lan_ip_label: Label = null
var _status_label: Label = null

var _vessel_name_label: Label = null
var _vessel_blurb_label: Label = null
var _stat_bars: Dictionary = {}
var _stat_values: Dictionary = {}

# --- v0.3.6 race launch / loading screen ---
const LAUNCH_STATUS_TEXT: String = "Building 3D river, scenery & water shaders..."
var _is_launching: bool = false
var _launch_overlay: CanvasLayer = null
var _launch_mode_label: Label = null
var _launch_vessel_label: Label = null
var _launch_status_label: Label = null
var _launch_bar: ProgressBar = null
var _launch_dots: Array[Label] = []
var _launch_buttons: Array[Button] = []
var _launch_time: float = 0.0

# --- v0.3.7 mobile / small-screen layout ---
const GAME_VERSION: String = "v0.5.5"
## -1 = auto detect, 0 = force desktop layout, 1 = force mobile layout (tests / QA screenshots).
static var _compact_mobile_override: int = -1
var _mobile_ui: bool = false
var _mobile_root: Control = null
var _mobile_mp_toggle: Button = null
var _mobile_mp_drawer: Control = null
var _mobile_legend: Control = null
var _desktop_legend: Control = null
var _mobile_course_titles: Dictionary = {}
var _mobile_course_subs: Dictionary = {}
var _mobile_vessel_names: Dictionary = {}
var _mobile_vessel_traits: Dictionary = {}

const MOBILE_COURSE_SUBS: Dictionary = {
	RaceLaunchConfig.COURSE_THAMES: "Bridges & Harrods",
	RaceLaunchConfig.COURSE_ZAMBEZI: "Waterfalls & Whirlpools",
	RaceLaunchConfig.COURSE_MOUNTAIN: "Rocks, Eddies & Waves",
}
const MOBILE_VESSEL_TRAITS: Dictionary = {
	VesselRoster.LOG_FLUME: "Heavy & steady\nStrong bumps",
	VesselRoster.RUBBER_DUCK: "Bouncy & agile\nQuick turns",
	VesselRoster.KAYAK: "Nimble & swift\nHigh jumps",
}

static func set_compact_mobile_override(mode: int) -> void:
	_compact_mobile_override = clampi(mode, -1, 1)

static func get_compact_mobile_override() -> int:
	return _compact_mobile_override

## True on phones / tablets / touch browsers where the desktop menu would be unreadably small.
func is_compact_mobile_ui() -> bool:
	if _compact_mobile_override >= 0:
		return _compact_mobile_override == 1
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile"):
		return true
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("web"):
		var js: String = "(function(){try{var coarse=!!(window.matchMedia&&window.matchMedia('(pointer: coarse)').matches);var small=Math.min(window.screen.width||9999,window.screen.height||9999)<=500;var ua=/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent||'');return coarse||small||ua;}catch(e){return false;}})()"
		var v: Variant = JavaScriptBridge.eval(js, true)
		if v is bool and v:
			return true
		if str(v).to_lower() == "true":
			return true
	return false

func is_mobile_layout_active() -> bool:
	return _mobile_ui

var _bold_font: FontVariation = null
func _bold() -> FontVariation:
	if _bold_font == null:
		_bold_font = FontVariation.new()
		_bold_font.base_font = ThemeDB.fallback_font
		_bold_font.variation_embolden = 0.75
	return _bold_font

func _mk_label(txt: String, size_px: int, col: Color, bold: bool = true, center: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.add_theme_font_size_override(&"font_size", size_px)
	l.add_theme_color_override(&"font_color", col)
	if bold:
		l.add_theme_font_override(&"font", _bold())
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _ready() -> void:
	QualitySettings.apply_preset(get_viewport(), _quality_preset)
	_mobile_ui = is_compact_mobile_ui()
	if _mobile_ui:
		_build_mobile_ui()
	else:
		_build_ui()
	var ver_badge: Label = Label.new()
	ver_badge.name = "VersionCornerBadge"
	ver_badge.text = GAME_VERSION
	ver_badge.anchor_left = 1.0
	ver_badge.anchor_right = 1.0
	ver_badge.anchor_top = 0.0
	ver_badge.anchor_bottom = 0.0
	ver_badge.offset_left = -92.0
	ver_badge.offset_right = -12.0
	ver_badge.offset_top = 10.0
	ver_badge.offset_bottom = 34.0
	ver_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_badge.add_theme_font_size_override(&"font_size", 15)
	ver_badge.add_theme_color_override(&"font_color", Color(0.95, 0.96, 0.72, 0.92))
	add_child(ver_badge)
	if _mobile_ui:
		# Mobile: crisp 20 px bold badge in the top-right of the compact header row.
		ver_badge.offset_left = -150.0
		ver_badge.offset_right = -26.0
		ver_badge.offset_top = 14.0
		ver_badge.offset_bottom = 56.0
		ver_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ver_badge.add_theme_font_size_override(&"font_size", 20)
		ver_badge.add_theme_font_override(&"font", _bold())
		ver_badge.add_theme_color_override(&"font_color", Color(0.98, 0.94, 0.62, 1.0))
	_build_fullscreen_button()
	_build_launch_overlay()
	_select_course(_course_id)

## v0.4.4: Fullscreen toggle in the top-right corner, just left of the version badge.
func _build_fullscreen_button() -> void:
	var fs_btn: FullscreenToggleButton = FullscreenToggleButton.new()
	fs_btn.anchor_left = 1.0
	fs_btn.anchor_right = 1.0
	fs_btn.anchor_top = 0.0
	fs_btn.anchor_bottom = 0.0
	var badge: Label = get_node_or_null("VersionCornerBadge") as Label
	if _mobile_ui:
		# ~84x80 logical px = 45x43 CSS px on an 844x390 landscape phone; sits in the compact header row.
		fs_btn.offset_right = -16.0
		fs_btn.offset_left = -16.0 - 84.0
		fs_btn.offset_top = 4.0
		fs_btn.offset_bottom = 4.0 + 80.0
		if badge != null:
			badge.offset_right = -112.0
			badge.offset_left = -236.0
	else:
		fs_btn.offset_right = -12.0
		fs_btn.offset_left = -12.0 - 50.0
		fs_btn.offset_top = 8.0
		fs_btn.offset_bottom = 8.0 + 40.0
		if badge != null:
			badge.offset_right = -72.0
			badge.offset_left = -152.0
			badge.offset_top = 14.0
			badge.offset_bottom = 42.0
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(fs_btn)
	move_child(fs_btn, get_child_count() - 1)
	_select_vessel(_p1_vessel_id)

func _process(delta: float) -> void:
	if _launch_overlay == null or not _launch_overlay.visible:
		return
	_launch_time += delta
	# v0.3.10: determinate staged bar; starts at 15% "Opening course...".
	if _launch_bar != null:
		_launch_bar.value = 15.0
	# Water-wave dots bobbing in sequence.
	for i: int in range(_launch_dots.size()):
		var d: Label = _launch_dots[i]
		var w: float = 0.5 + 0.5 * sin(_launch_time * 5.0 - float(i) * 0.9)
		d.modulate.a = 0.30 + 0.70 * w
		d.position.y = -5.0 * w

func _build_launch_overlay() -> void:
	_launch_overlay = CanvasLayer.new()
	_launch_overlay.name = "LaunchOverlay"
	_launch_overlay.layer = 50
	_launch_overlay.visible = false
	add_child(_launch_overlay)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "LaunchBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.15, 0.24, 1.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_launch_overlay.add_child(backdrop)

	var top_band: ColorRect = ColorRect.new()
	top_band.anchor_left = 0.0
	top_band.anchor_top = 0.0
	top_band.anchor_right = 1.0
	top_band.anchor_bottom = 0.30
	top_band.color = Color(0.08, 0.36, 0.50, 0.55)
	top_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(top_band)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.name = "LaunchCard"
	card.custom_minimum_size = Vector2(760 if _mobile_ui else 640, 0)
	card.add_theme_stylebox_override(&"panel", _panel_style(Color(0.06, 0.16, 0.25, 0.97), Color(0.30, 0.66, 0.82, 0.95), 16, 3))
	center.add_child(card)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 12)
	card.add_child(v)

	var title: Label = Label.new()
	title.name = "LaunchTitle"
	title.text = "KEERSY RIVER RACE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 42)
	if _mobile_ui:
		title.add_theme_font_override(&"font", _bold())
	title.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.80))
	v.add_child(title)

	_launch_mode_label = Label.new()
	_launch_mode_label.name = "LaunchModeLabel"
	_launch_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_launch_mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_launch_mode_label.add_theme_font_size_override(&"font_size", 28 if _mobile_ui else 24)
	_launch_mode_label.add_theme_color_override(&"font_color", Color(0.98, 0.86, 0.42))
	v.add_child(_launch_mode_label)

	_launch_vessel_label = Label.new()
	_launch_vessel_label.name = "LaunchVesselLabel"
	_launch_vessel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_launch_vessel_label.add_theme_font_size_override(&"font_size", 24 if _mobile_ui else 19)
	_launch_vessel_label.add_theme_color_override(&"font_color", Color(0.84, 0.94, 0.99))
	v.add_child(_launch_vessel_label)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	v.add_child(spacer)

	# Animated water-wave dots
	var dots_center: CenterContainer = CenterContainer.new()
	v.add_child(dots_center)
	var dots_row: HBoxContainer = HBoxContainer.new()
	dots_row.name = "LaunchDots"
	dots_row.add_theme_constant_override(&"separation", 12)
	dots_center.add_child(dots_row)
	var dot_cols: Array[Color] = [Color(0.45, 0.90, 1.0), Color(0.62, 0.95, 1.0), Color(0.80, 0.98, 1.0), Color(0.62, 0.95, 1.0), Color(0.45, 0.90, 1.0)]
	for i: int in range(dot_cols.size()):
		var d: Label = Label.new()
		d.text = "●"
		d.custom_minimum_size = Vector2(16, 30)
		d.add_theme_font_size_override(&"font_size", 22)
		d.add_theme_color_override(&"font_color", dot_cols[i])
		dots_row.add_child(d)
		_launch_dots.append(d)

	_launch_bar = ProgressBar.new()
	_launch_bar.name = "LaunchProgressBar"
	_launch_bar.min_value = 0.0
	_launch_bar.max_value = 100.0
	_launch_bar.value = 15.0
	_launch_bar.show_percentage = false
	_launch_bar.custom_minimum_size = Vector2(0, 22 if _mobile_ui else 18)
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.04, 0.11, 0.18, 1.0)
	bg_sb.border_color = Color(0.22, 0.50, 0.66, 0.9)
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(9)
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.30, 0.84, 0.66, 1.0)
	fill_sb.set_corner_radius_all(9)
	_launch_bar.add_theme_stylebox_override(&"background", bg_sb)
	_launch_bar.add_theme_stylebox_override(&"fill", fill_sb)
	v.add_child(_launch_bar)

	_launch_status_label = Label.new()
	_launch_status_label.name = "LaunchStatusLabel"
	_launch_status_label.text = LAUNCH_STATUS_TEXT
	_launch_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_launch_status_label.add_theme_font_size_override(&"font_size", 20 if _mobile_ui else 17)
	_launch_status_label.add_theme_color_override(&"font_color", Color(0.90, 0.97, 1.0))
	v.add_child(_launch_status_label)

	var hint: Label = Label.new()
	hint.text = "The first launch can take a few seconds while the river is built — please wait."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override(&"font_size", 18 if _mobile_ui else 13)
	hint.add_theme_color_override(&"font_color", Color(0.70, 0.84, 0.92))
	v.add_child(hint)

## Shows the full-screen launch / loading overlay and fills in the chosen mode, course & vessel.
## Returns false if a launch is already in progress (double-tap guard).
func show_launch_screen(mode_label: String) -> bool:
	if _launch_overlay == null:
		_build_launch_overlay()
	var already: bool = _is_launching
	_is_launching = true
	var course_name: String = RaceLaunchConfig.course_display_name(_course_id)
	if _course_id == RaceLaunchConfig.COURSE_THAMES:
		course_name = "The Thames"
	_launch_mode_label.text = "Launching %s — %s" % [mode_label, course_name]
	var v1: String = str(VesselRoster.get_ratings(_p1_vessel_id).get("display_name", _p1_vessel_id))
	if mode_label.contains("Split"):
		var v2: String = str(VesselRoster.get_ratings(_p2_vessel_id).get("display_name", _p2_vessel_id))
		_launch_vessel_label.text = "Vessels: %s (P1)  •  %s (P2)" % [v1, v2]
	else:
		_launch_vessel_label.text = "Vessel: %s" % v1
	_launch_status_label.text = "Opening course..."
	if _launch_bar != null:
		_launch_bar.value = 15.0
	_launch_time = 0.0
	_launch_overlay.visible = true
	_set_launch_buttons_disabled(true)
	return not already

func _set_launch_buttons_disabled(disabled: bool) -> void:
	for b: Button in _launch_buttons:
		if is_instance_valid(b):
			b.disabled = disabled
	if not disabled and OS.has_feature("web"):
		# Keep desktop-only LAN buttons disabled in the browser.
		for b: Button in _launch_buttons:
			if is_instance_valid(b) and (b.text.begins_with("Host LAN") or b.text == "Join LAN"):
				b.disabled = true

const LaunchOverlayAnim: GDScript = preload("res://src/ui/launch_overlay_anim.gd")

## v0.3.8: move the visible launch overlay to the SceneTree root so it survives the scene change
## and keeps animating (with stage text) while the race scene builds itself over several frames.
func _hand_off_launch_overlay() -> void:
	if _launch_overlay == null or not is_instance_valid(_launch_overlay):
		return
	var tree: SceneTree = get_tree()
	var stale: Node = tree.root.get_node_or_null("LaunchOverlay")
	if stale != null and stale != _launch_overlay:
		stale.name = "LaunchOverlayOld"
		stale.queue_free()
	_launch_overlay.set_script(LaunchOverlayAnim)
	_launch_overlay.layer = 120
	remove_child(_launch_overlay)
	tree.root.add_child(_launch_overlay)
	_launch_overlay.visible = true
	_launch_overlay = null

func hide_launch_screen() -> void:
	_is_launching = false
	if _launch_overlay != null:
		_launch_overlay.visible = false
	_set_launch_buttons_disabled(false)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		get_tree().quit()

func _panel_style(bg: Color, border: Color, radius: int = 12, border_w: int = 2) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb

func _button_style(bg: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _style_button(btn: Button, bg: Color, hover: Color, border: Color, font_size: int = 17) -> void:
	btn.add_theme_stylebox_override(&"normal", _button_style(bg, border))
	btn.add_theme_stylebox_override(&"hover", _button_style(hover, border.lightened(0.25)))
	btn.add_theme_stylebox_override(&"pressed", _button_style(bg.darkened(0.15), border))
	btn.add_theme_stylebox_override(&"focus", _button_style(hover, Color(1.0, 0.92, 0.45)))
	btn.add_theme_font_size_override(&"font_size", font_size)
	btn.add_theme_color_override(&"font_color", Color(0.98, 0.99, 1.0))

func _build_ui() -> void:
	# River-blue background
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.22, 0.34, 1.0)
	add_child(bg)

	# Subtle sunlit upper band
	var top_band: ColorRect = ColorRect.new()
	top_band.anchor_left = 0.0
	top_band.anchor_top = 0.0
	top_band.anchor_right = 1.0
	top_band.anchor_bottom = 0.22
	top_band.color = Color(0.08, 0.36, 0.50, 0.72)
	add_child(top_band)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override(&"margin_left", 34)
	margin.add_theme_constant_override(&"margin_right", 34)
	margin.add_theme_constant_override(&"margin_top", 22)
	margin.add_theme_constant_override(&"margin_bottom", 18)
	# Scrollable so the menu stays usable on short landscape phone screens (Android browser).
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var root_v: VBoxContainer = VBoxContainer.new()
	root_v.add_theme_constant_override(&"separation", 14)
	margin.add_child(root_v)

	# --- Header ---
	var header: VBoxContainer = VBoxContainer.new()
	header.add_theme_constant_override(&"separation", 4)
	root_v.add_child(header)

	var title: Label = Label.new()
	title.text = "KEERSY RIVER RACE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 42)
	title.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.80))
	header.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.text = "v0.5.5  •  Mountain Torrent, Circle Controller & Energy  •  Thames, Zambezi & Alpine Gorge  •  60 Hz Physics"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override(&"font_size", 16)
	subtitle.add_theme_color_override(&"font_color", Color(0.76, 0.93, 0.99))
	header.add_child(subtitle)

	# --- Main 2-column content ---
	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override(&"separation", 22)
	root_v.add_child(cols)

	# LEFT CARD: Vessel Picker + 4 Key Attributes
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.05
	left_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.06, 0.16, 0.25, 0.94), Color(0.22, 0.56, 0.72, 0.85)))
	cols.add_child(left_panel)

	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.add_theme_constant_override(&"separation", 12)
	left_panel.add_child(left_v)

	var v_hdr: Label = Label.new()
	v_hdr.text = "1. CHOOSE YOUR VESSEL"
	v_hdr.add_theme_font_size_override(&"font_size", 19)
	v_hdr.add_theme_color_override(&"font_color", Color(0.98, 0.86, 0.42))
	left_v.add_child(v_hdr)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override(&"separation", 10)
	left_v.add_child(btn_row)

	for vid: String in VesselRoster.STARTER_IDS:
		var r: Dictionary = VesselRoster.get_ratings(vid)
		var b: Button = Button.new()
		b.text = str(r["display_name"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(_select_vessel.bind(vid))
		btn_row.add_child(b)
		_vessel_buttons[vid] = b

	_vessel_name_label = Label.new()
	_vessel_name_label.add_theme_font_size_override(&"font_size", 24)
	_vessel_name_label.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0))
	left_v.add_child(_vessel_name_label)

	_vessel_blurb_label = Label.new()
	_vessel_blurb_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vessel_blurb_label.add_theme_font_size_override(&"font_size", 14)
	_vessel_blurb_label.add_theme_color_override(&"font_color", Color(0.78, 0.90, 0.96))
	left_v.add_child(_vessel_blurb_label)

	# 4 key attribute stat bars
	var stats_meta: Array[Array] = [
		["stability", "Stability (Capsize Resistance)", Color(0.24, 0.82, 0.56)],
		["speed", "Straight-Line Speed", Color(0.25, 0.72, 0.98)],
		["manoeuvrability", "Manoeuvrability", Color(0.98, 0.76, 0.22)],
		["mass", "Mass (Bump & Ram Weight)", Color(0.94, 0.44, 0.30)],
		["jump_height", "Jump Height (Hop & Dive Depth)", Color(0.45, 0.90, 1.00)],
	]
	for item: Array in stats_meta:
		var key: String = item[0]
		var label_txt: String = item[1]
		var bar_col: Color = item[2]

		var row_v: VBoxContainer = VBoxContainer.new()
		row_v.add_theme_constant_override(&"separation", 3)
		left_v.add_child(row_v)

		var top_h: HBoxContainer = HBoxContainer.new()
		row_v.add_child(top_h)

		var lbl: Label = Label.new()
		lbl.text = label_txt
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 14)
		lbl.add_theme_color_override(&"font_color", Color(0.92, 0.96, 1.0))
		top_h.add_child(lbl)

		var val_lbl: Label = Label.new()
		val_lbl.text = "0.0 / 5"
		val_lbl.add_theme_font_size_override(&"font_size", 14)
		val_lbl.add_theme_color_override(&"font_color", bar_col.lightened(0.2))
		top_h.add_child(val_lbl)
		_stat_values[key] = val_lbl

		var pb: ProgressBar = ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 5.0
		pb.step = 0.1
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 16)
		var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.10, 0.22, 0.32, 1.0)
		bg_sb.set_corner_radius_all(6)
		var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
		fill_sb.bg_color = bar_col
		fill_sb.set_corner_radius_all(6)
		pb.add_theme_stylebox_override(&"background", bg_sb)
		pb.add_theme_stylebox_override(&"fill", fill_sb)
		row_v.add_child(pb)
		_stat_bars[key] = pb

	# Split-screen P2 vessel picker row
	var p2_row: HBoxContainer = HBoxContainer.new()
	p2_row.add_theme_constant_override(&"separation", 10)
	left_v.add_child(p2_row)

	var p2_lbl: Label = Label.new()
	p2_lbl.text = "Split-Screen Player 2 Vessel:"
	p2_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p2_lbl.add_theme_font_size_override(&"font_size", 14)
	p2_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.94, 0.98))
	p2_row.add_child(p2_lbl)

	_p2_option = OptionButton.new()
	_p2_option.custom_minimum_size = Vector2(180, 34)
	for i: int in range(VesselRoster.STARTER_IDS.size()):
		var vid2: String = VesselRoster.STARTER_IDS[i]
		var r2: Dictionary = VesselRoster.get_ratings(vid2)
		_p2_option.add_item(str(r2["display_name"]), i)
		if vid2 == _p2_vessel_id:
			_p2_option.select(i)
	_p2_option.item_selected.connect(_on_p2_vessel_selected)
	p2_row.add_child(_p2_option)

	# RIGHT CARD: Play Modes + Quality + LAN
	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.95
	right_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.06, 0.16, 0.25, 0.94), Color(0.22, 0.56, 0.72, 0.85)))
	cols.add_child(right_panel)

	var right_v: VBoxContainer = VBoxContainer.new()
	right_v.add_theme_constant_override(&"separation", 12)
	right_panel.add_child(right_v)

	var c_hdr: Label = Label.new()
	c_hdr.text = "2. CHOOSE COURSE"
	c_hdr.add_theme_font_size_override(&"font_size", 18)
	c_hdr.add_theme_color_override(&"font_color", Color(0.98, 0.86, 0.42))
	right_v.add_child(c_hdr)

	var c_row: HBoxContainer = HBoxContainer.new()
	c_row.add_theme_constant_override(&"separation", 10)
	right_v.add_child(c_row)

	for cid: String in [RaceLaunchConfig.COURSE_THAMES, RaceLaunchConfig.COURSE_ZAMBEZI, RaceLaunchConfig.COURSE_MOUNTAIN]:
		var cb: Button = Button.new()
		cb.text = RaceLaunchConfig.course_display_name(cid)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 38)
		cb.pressed.connect(_select_course.bind(cid))
		c_row.add_child(cb)
		_course_buttons[cid] = cb

	_course_desc_label = Label.new()
	_course_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_course_desc_label.add_theme_font_size_override(&"font_size", 13)
	_course_desc_label.add_theme_color_override(&"font_color", Color(0.76, 0.92, 0.98))
	right_v.add_child(_course_desc_label)

	var m_hdr: Label = Label.new()
	m_hdr.text = "3. PLAY MODE"
	m_hdr.add_theme_font_size_override(&"font_size", 18)
	m_hdr.add_theme_color_override(&"font_color", Color(0.98, 0.86, 0.42))
	right_v.add_child(m_hdr)

	var solo_btn: Button = Button.new()
	solo_btn.text = "Solo Race  (vs 2 AI Bots)"
	solo_btn.custom_minimum_size = Vector2(0, 48)
	_style_button(solo_btn, Color(0.11, 0.56, 0.42), Color(0.15, 0.68, 0.50), Color(0.45, 0.94, 0.74), 19)
	_launch_buttons.append(solo_btn)
	solo_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.SOLO))
	right_v.add_child(solo_btn)

	var split_btn: Button = Button.new()
	split_btn.text = "2-Player Split-Screen  (Same PC)"
	split_btn.custom_minimum_size = Vector2(0, 46)
	_style_button(split_btn, Color(0.14, 0.44, 0.70), Color(0.18, 0.54, 0.82), Color(0.48, 0.82, 0.98), 18)
	_launch_buttons.append(split_btn)
	split_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.SPLIT_SCREEN))
	right_v.add_child(split_btn)

	# LAN box
	# Touch controls toggle (desktop users can try the Android / Web on-screen buttons).
	var touch_btn: Button = Button.new()
	touch_btn.custom_minimum_size = Vector2(0, 36)
	_style_button(touch_btn, Color(0.12, 0.26, 0.36), Color(0.18, 0.36, 0.48), Color(0.40, 0.66, 0.80), 14)
	touch_btn.text = _touch_toggle_text()
	touch_btn.pressed.connect(func() -> void:
		TouchControlsOverlay.set_user_enabled(not TouchControlsOverlay.should_show_by_default())
		touch_btn.text = _touch_toggle_text())
	right_v.add_child(touch_btn)

	var is_web: bool = OS.has_feature("web")
	var lan_sep: HSeparator = HSeparator.new()
	right_v.add_child(lan_sep)

	var lan_hdr: Label = Label.new()
	lan_hdr.text = "LAN MULTIPLAYER  (UDP Port %d)" % GameConfig.DEFAULT_PORT
	if is_web:
		lan_hdr.text = "LAN MULTIPLAYER  (Desktop only — Solo works in browser)"
		lan_hdr.add_theme_color_override(&"font_color", Color(0.70, 0.78, 0.84))
	lan_hdr.add_theme_font_size_override(&"font_size", 15)
	lan_hdr.add_theme_color_override(&"font_color", Color(0.76, 0.92, 0.98))
	right_v.add_child(lan_hdr)

	var ips: PackedStringArray = RaceLaunchConfig.get_local_lan_ips()
	_lan_ip_label = Label.new()
	_lan_ip_label.text = "Your LAN IP: %s" % ", ".join(ips)
	_lan_ip_label.add_theme_font_size_override(&"font_size", 14)
	_lan_ip_label.add_theme_color_override(&"font_color", Color(0.98, 0.90, 0.56))
	right_v.add_child(_lan_ip_label)

	var host_btn: Button = Button.new()
	host_btn.text = "Host LAN Race  (Port %d)" % GameConfig.DEFAULT_PORT
	host_btn.custom_minimum_size = Vector2(0, 42)
	_style_button(host_btn, Color(0.56, 0.36, 0.14), Color(0.68, 0.46, 0.18), Color(0.96, 0.74, 0.38), 16)
	_launch_buttons.append(host_btn)
	host_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.LAN_HOST))
	right_v.add_child(host_btn)
	if is_web:
		host_btn.disabled = true
		host_btn.text = "Host LAN Race  (Desktop only)"

	var join_row: HBoxContainer = HBoxContainer.new()
	join_row.add_theme_constant_override(&"separation", 8)
	right_v.add_child(join_row)

	_ip_input = LineEdit.new()
	_ip_input.text = RaceLaunchConfig.lan_ip
	_ip_input.placeholder_text = "Host IP (e.g. 192.168.1.42)"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_input.custom_minimum_size = Vector2(0, 40)
	join_row.add_child(_ip_input)

	var join_btn: Button = Button.new()
	join_btn.text = "Join LAN"
	join_btn.custom_minimum_size = Vector2(124, 40)
	_style_button(join_btn, Color(0.24, 0.38, 0.56), Color(0.32, 0.48, 0.68), Color(0.60, 0.80, 0.96), 16)
	_launch_buttons.append(join_btn)
	join_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.LAN_JOIN))
	join_row.add_child(join_btn)
	if is_web:
		join_btn.disabled = true
		_ip_input.editable = false
		_lan_ip_label.text = "LAN play needs the Windows download; Solo and Split-Screen work here."
		_lan_ip_label.add_theme_font_size_override(&"font_size", 12)

	# Quality preset selector
	var q_sep: HSeparator = HSeparator.new()
	right_v.add_child(q_sep)

	var q_row: HBoxContainer = HBoxContainer.new()
	q_row.add_theme_constant_override(&"separation", 10)
	right_v.add_child(q_row)

	var q_lbl: Label = Label.new()
	q_lbl.text = "Graphics Quality:"
	q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_lbl.add_theme_font_size_override(&"font_size", 15)
	q_lbl.add_theme_color_override(&"font_color", Color(0.90, 0.96, 1.0))
	q_row.add_child(q_lbl)

	_quality_option = OptionButton.new()
	_quality_option.custom_minimum_size = Vector2(230, 36)
	_quality_option.add_item("Low  (60 FPS — Older PCs)", QualitySettings.Preset.LOW)
	_quality_option.add_item("Medium  (Balanced 60 FPS)", QualitySettings.Preset.MEDIUM)
	_quality_option.add_item("High  (120 FPS — NVIDIA GPU)", QualitySettings.Preset.HIGH)
	_quality_option.select(int(_quality_preset))
	_quality_option.item_selected.connect(_on_quality_selected)
	q_row.add_child(_quality_option)

	# v0.2.1 default camera view selector
	var cam_row: HBoxContainer = HBoxContainer.new()
	cam_row.add_theme_constant_override(&"separation", 10)
	right_v.add_child(cam_row)

	var cam_lbl: Label = Label.new()
	cam_lbl.text = "Camera View:"
	cam_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_lbl.add_theme_font_size_override(&"font_size", 15)
	cam_lbl.add_theme_color_override(&"font_color", Color(0.90, 0.96, 1.0))
	cam_row.add_child(cam_lbl)

	_camera_option = OptionButton.new()
	_camera_option.custom_minimum_size = Vector2(230, 36)
	_camera_option.add_item("Chase  (Behind Boat)", RaceLaunchConfig.CameraMode.CHASE)
	_camera_option.add_item("Pilot POV  (First-Person)", RaceLaunchConfig.CameraMode.PILOT_POV)
	_camera_option.add_item("Wide  (High & Far)", RaceLaunchConfig.CameraMode.WIDE)
	_camera_option.select(int(RaceLaunchConfig.camera_mode))
	_camera_option.item_selected.connect(_on_camera_selected)
	cam_row.add_child(_camera_option)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override(&"font_size", 13)
	_status_label.add_theme_color_override(&"font_color", Color(1.0, 0.65, 0.55))
	right_v.add_child(_status_label)

	# --- Bottom Controls Legend ---
	var legend_panel: PanelContainer = PanelContainer.new()
	legend_panel.name = "DesktopKeyboardLegend"
	_desktop_legend = legend_panel
	legend_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.04, 0.12, 0.19, 0.92), Color(0.18, 0.44, 0.58, 0.75), 10, 1))
	root_v.add_child(legend_panel)

	var legend_v: VBoxContainer = VBoxContainer.new()
	legend_v.add_theme_constant_override(&"separation", 4)
	legend_panel.add_child(legend_v)

	var p1_ctrl: Label = Label.new()
	p1_ctrl.text = "P1: WASD/Arrows (Left/Right steer while held; Up/Down step throttle 1/3, 2/3, full) • Shift Drift/Spin • Space Hop / Hold Dive • B Backflip • Q/E Lean • Tab/X Item • Hold R Clear Anchor • V/C View"
	p1_ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p1_ctrl.add_theme_font_size_override(&"font_size", 13)
	p1_ctrl.add_theme_color_override(&"font_color", Color(0.90, 0.97, 1.0))
	legend_v.add_child(p1_ctrl)

	var p2_ctrl: Label = Label.new()
	p2_ctrl.text = "P2 SPLIT: Arrows or I/J/K/L (steer while held; throttle steps 1/3) • RShift Drift/Spin • . Hop / Hold Dive • ; Backflip • ,/' Lean • / Item • Hold Backspace Clear • M View"

	var pad_ctrl: Label = Label.new()
	pad_ctrl.text = "GAMEPAD: Left Stick Circle Controller (steering costs no energy) • A Hop / Hold Dive • R3 Backflip • B Drift/Spin • LB/RB Lean • LT or Y Item • L3 Clear Anchor  |  Darker Blue Water = Stronger Current"
	pad_ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_ctrl.add_theme_font_size_override(&"font_size", 12)
	pad_ctrl.add_theme_color_override(&"font_color", Color(0.98, 0.88, 0.60))
	legend_v.add_child(pad_ctrl)
	p2_ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p2_ctrl.add_theme_font_size_override(&"font_size", 13)
	p2_ctrl.add_theme_color_override(&"font_color", Color(0.74, 0.90, 0.98))
	legend_v.add_child(p2_ctrl)

func _select_course(cid: String) -> void:
	_course_id = cid
	RaceLaunchConfig.course_id = cid
	if _course_desc_label != null:
		if cid == RaceLaunchConfig.COURSE_ZAMBEZI:
			_course_desc_label.text = "Zambezi Gorge: Tight canyon S-bends, 2 huge waterfalls, 4 spinning whirlpools & surging whitewater rapids!"
		elif cid == RaceLaunchConfig.COURSE_MOUNTAIN:
			_course_desc_label.text = "Mountain Torrent: Steep, narrow alpine gorge with boulder gardens, a fallen tree, trapping eddies & capsizing standing waves!"
		else:
			_course_desc_label.text = "The Thames: Classic London bends, bridge narrows, fast outer currents & rolling Tidal Bore Wave."
	if _mobile_ui:
		_restyle_mobile_selection()
		return
	for k: String in _course_buttons.keys():
		var cb: Button = _course_buttons[k]
		if k == cid:
			var col: Color = Color(0.76, 0.36, 0.16) if k == RaceLaunchConfig.COURSE_ZAMBEZI else (Color(0.16, 0.50, 0.44) if k == RaceLaunchConfig.COURSE_MOUNTAIN else Color(0.14, 0.52, 0.68))
			_style_button(cb, col.darkened(0.10), col, Color(1.0, 0.95, 0.60), 15)
		else:
			_style_button(cb, Color(0.10, 0.24, 0.35), Color(0.16, 0.34, 0.48), Color(0.28, 0.52, 0.66), 14)

func _select_vessel(vessel_id: String) -> void:
	if not VesselRoster.has_vessel(vessel_id):
		return
	_p1_vessel_id = vessel_id
	RaceLaunchConfig.p1_vessel_id = vessel_id
	var r: Dictionary = VesselRoster.get_ratings(vessel_id)
	if _vessel_name_label != null:
		_vessel_name_label.text = str(r["display_name"])
	if _vessel_blurb_label != null:
		_vessel_blurb_label.text = str(VESSEL_BLURBS.get(vessel_id, ""))
	for key: String in ["stability", "speed", "manoeuvrability", "mass", "jump_height"]:
		if not _stat_bars.has(key):
			continue
		var val: float = float(r.get(key, 0.0))
		(_stat_bars[key] as ProgressBar).value = val
		(_stat_values[key] as Label).text = "%.1f / 5" % val

	if _mobile_ui:
		_restyle_mobile_selection()
		return

	for vid: String in _vessel_buttons.keys():
		var b: Button = _vessel_buttons[vid]
		var accent: Color = VESSEL_ACCENTS.get(vid, Color(0.3, 0.6, 0.8))
		if vid == vessel_id:
			_style_button(b, accent.darkened(0.15), accent, Color(1.0, 0.95, 0.60), 16)
		else:
			_style_button(b, Color(0.10, 0.24, 0.35), Color(0.16, 0.34, 0.48), Color(0.28, 0.52, 0.66), 15)

func _on_p2_vessel_selected(idx: int) -> void:
	if idx >= 0 and idx < VesselRoster.STARTER_IDS.size():
		_p2_vessel_id = VesselRoster.STARTER_IDS[idx]
		RaceLaunchConfig.p2_vessel_id = _p2_vessel_id

func _on_camera_selected(idx: int) -> void:
	RaceLaunchConfig.camera_mode = clampi(idx, 0, 2) as RaceLaunchConfig.CameraMode

func _on_quality_selected(idx: int) -> void:
	_quality_preset = idx as QualitySettings.Preset
	RaceLaunchConfig.quality_preset = _quality_preset
	RaceLaunchConfig.quality_user_selected = true
	QualitySettings.apply_preset(get_viewport(), _quality_preset)

func _touch_toggle_text() -> String:
	var on: bool = TouchControlsOverlay.should_show_by_default()
	return "Touch Controls: ON  (on-screen buttons in race)" if on else "Touch Controls: OFF  (tap to try on-screen buttons)"

func _launch_mode(mode: RaceLaunchConfig.PlayMode) -> void:
	if _is_launching:
		return
	if OS.has_feature("web") and (mode == RaceLaunchConfig.PlayMode.LAN_HOST or mode == RaceLaunchConfig.PlayMode.LAN_JOIN):
		_status_label.text = "LAN multiplayer is desktop only — Solo works in the browser."
		return
	if mode == RaceLaunchConfig.PlayMode.LAN_JOIN:
		var ip_txt: String = _ip_input.text.strip_edges()
		if ip_txt.is_empty():
			_status_label.text = "Please enter the host's LAN IP address first."
			return
		RaceLaunchConfig.lan_ip = ip_txt
	RaceLaunchConfig.play_mode = mode
	RaceLaunchConfig.course_id = _course_id
	RaceLaunchConfig.p1_vessel_id = _p1_vessel_id
	RaceLaunchConfig.p2_vessel_id = _p2_vessel_id
	RaceLaunchConfig.quality_preset = _quality_preset
	show_launch_screen(_mode_label(mode))
	# Let the browser (WebGL2 / mobile Chrome) composite & paint the launch screen
	# BEFORE the synchronous 3D river build & shader compile blocks the main thread.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_hand_off_launch_overlay()
	var err: Error = get_tree().change_scene_to_file(RACE_SCENE_PATH)
	if err != OK:
		hide_launch_screen()
		_status_label.text = "Failed to load race scene (error %d)." % err

func _mode_label(mode: RaceLaunchConfig.PlayMode) -> String:
	match mode:
		RaceLaunchConfig.PlayMode.SPLIT_SCREEN: return "2-Player Split-Screen"
		RaceLaunchConfig.PlayMode.LAN_HOST: return "LAN Host Race"
		RaceLaunchConfig.PlayMode.LAN_JOIN: return "LAN Join Race"
		_: return "Solo Race"

# =============================================================================
# v0.3.7 — Dedicated large-font, thumb-friendly MOBILE / small-screen Main Menu
# =============================================================================

func _mobile_card_style(bg: Color, border: Color, radius: int = 16, border_w: int = 3, pad_v: int = 8) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

func _style_mobile_card(btn: Button, bg: Color, border: Color, selected: bool) -> void:
	var bw: int = 5 if selected else 3
	var bcol: Color = Color(1.0, 0.92, 0.40) if selected else border
	btn.add_theme_stylebox_override(&"normal", _mobile_card_style(bg, bcol, 16, bw))
	btn.add_theme_stylebox_override(&"hover", _mobile_card_style(bg.lightened(0.08), bcol.lightened(0.15), 16, bw))
	btn.add_theme_stylebox_override(&"pressed", _mobile_card_style(bg.darkened(0.12), bcol, 16, bw))
	btn.add_theme_stylebox_override(&"focus", _mobile_card_style(bg.lightened(0.05), Color(1.0, 0.92, 0.40), 16, bw))
	btn.add_theme_stylebox_override(&"disabled", _mobile_card_style(bg.darkened(0.35), border.darkened(0.4), 16, bw))

func _style_mobile_button(btn: Button, bg: Color, border: Color, font_px: int) -> void:
	btn.add_theme_stylebox_override(&"normal", _mobile_card_style(bg, border, 16, 3, 6))
	btn.add_theme_stylebox_override(&"hover", _mobile_card_style(bg.lightened(0.08), border.lightened(0.15), 16, 3, 6))
	btn.add_theme_stylebox_override(&"pressed", _mobile_card_style(bg.darkened(0.12), border, 16, 3, 6))
	btn.add_theme_stylebox_override(&"focus", _mobile_card_style(bg.lightened(0.05), Color(1.0, 0.92, 0.40), 16, 4, 6))
	btn.add_theme_stylebox_override(&"disabled", _mobile_card_style(bg.darkened(0.4), border.darkened(0.45), 16, 3, 6))
	btn.add_theme_font_size_override(&"font_size", font_px)
	btn.add_theme_font_override(&"font", _bold())
	btn.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_disabled_color", Color(0.75, 0.80, 0.84))

func _mobile_stack(btn: Button, lines: Array) -> void:
	# Overlay a vertical stack of big labels on top of a (text-less) Button.
	var cc: CenterContainer = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(cc)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(vb)
	for l: Variant in lines:
		vb.add_child(l as Label)

func _build_mobile_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.22, 0.34, 1.0)
	add_child(bg)

	var top_band: ColorRect = ColorRect.new()
	top_band.anchor_left = 0.0
	top_band.anchor_top = 0.0
	top_band.anchor_right = 1.0
	top_band.anchor_bottom = 0.10
	top_band.color = Color(0.08, 0.36, 0.50, 0.72)
	add_child(top_band)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "MobileMenuScroll"
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_mobile_root = scroll

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 22)
	margin.add_theme_constant_override(&"margin_right", 22)
	margin.add_theme_constant_override(&"margin_top", 10)
	margin.add_theme_constant_override(&"margin_bottom", 12)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var root_v: VBoxContainer = VBoxContainer.new()
	root_v.add_theme_constant_override(&"separation", 10)
	margin.add_child(root_v)

	# --- Compact single-row header: title left, version badge (corner badge) right ---
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "MobileHeader"
	header.custom_minimum_size = Vector2(0, 50)
	root_v.add_child(header)
	var title: Label = _mk_label("KEERSY RIVER RACE", 36, Color(1.0, 0.96, 0.80))
	title.name = "MobileTitle"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	# --- 2-column landscape body ---
	var cols: HBoxContainer = HBoxContainer.new()
	cols.name = "MobileColumns"
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override(&"separation", 18)
	root_v.add_child(cols)

	# LEFT (~62%): Course & Vessel
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.name = "MobileLeftPanel"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.63
	left_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.06, 0.16, 0.25, 0.94), Color(0.22, 0.56, 0.72, 0.85), 16, 2))
	cols.add_child(left_panel)
	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.add_theme_constant_override(&"separation", 8)
	left_panel.add_child(left_v)

	var c_hdr: Label = _mk_label("COURSE", 20, Color(0.98, 0.86, 0.42))
	c_hdr.name = "MobileCourseLabel"
	left_v.add_child(c_hdr)

	var c_row: HBoxContainer = HBoxContainer.new()
	c_row.add_theme_constant_override(&"separation", 14)
	left_v.add_child(c_row)
	for cid: String in [RaceLaunchConfig.COURSE_THAMES, RaceLaunchConfig.COURSE_ZAMBEZI, RaceLaunchConfig.COURSE_MOUNTAIN]:
		var cb: Button = Button.new()
		cb.name = "MobileCourse_" + cid
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 72)
		var ct: Label = _mk_label(RaceLaunchConfig.course_display_name(cid), 22, Color(1, 1, 1), true, true)
		var cs: Label = _mk_label(str(MOBILE_COURSE_SUBS.get(cid, "")), 16, Color(0.84, 0.95, 1.0), true, true)
		_mobile_stack(cb, [ct, cs])
		_mobile_course_titles[cid] = ct
		_mobile_course_subs[cid] = cs
		cb.pressed.connect(_select_course.bind(cid))
		c_row.add_child(cb)
		_course_buttons[cid] = cb

	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	left_v.add_child(gap)

	var v_hdr: Label = _mk_label("VESSEL", 20, Color(0.98, 0.86, 0.42))
	v_hdr.name = "MobileVesselLabel"
	left_v.add_child(v_hdr)

	var v_row: HBoxContainer = HBoxContainer.new()
	v_row.add_theme_constant_override(&"separation", 14)
	v_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(v_row)
	for vid: String in VesselRoster.STARTER_IDS:
		var r: Dictionary = VesselRoster.get_ratings(vid)
		var vb: Button = Button.new()
		vb.name = "MobileVessel_" + vid
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.custom_minimum_size = Vector2(0, 150)
		var accent: Color = VESSEL_ACCENTS.get(vid, Color(0.3, 0.6, 0.8))
		var stripe: ColorRect = ColorRect.new()
		stripe.anchor_left = 0.08
		stripe.anchor_right = 0.92
		stripe.anchor_top = 0.0
		stripe.anchor_bottom = 0.0
		stripe.offset_top = 12.0
		stripe.offset_bottom = 20.0
		stripe.color = accent
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(stripe)
		var vn: Label = _mk_label(str(r["display_name"]), 25, Color(1, 1, 1), true, true)
		var vt: Label = _mk_label(str(MOBILE_VESSEL_TRAITS.get(vid, "")), 19, Color(0.86, 0.95, 1.0), true, true)
		_mobile_stack(vb, [vn, vt])
		_mobile_vessel_names[vid] = vn
		_mobile_vessel_traits[vid] = vt
		vb.pressed.connect(_select_vessel.bind(vid))
		v_row.add_child(vb)
		_vessel_buttons[vid] = vb

	# RIGHT (~38%): Big action panel
	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.name = "MobileRightPanel"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	right_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.06, 0.16, 0.25, 0.94), Color(0.22, 0.56, 0.72, 0.85), 16, 2))
	cols.add_child(right_panel)
	var right_scroll: ScrollContainer = ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)
	var right_v: VBoxContainer = VBoxContainer.new()
	right_v.add_theme_constant_override(&"separation", 12)
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right_v)

	var solo_btn: Button = Button.new()
	solo_btn.name = "MobilePlaySoloButton"
	solo_btn.text = "PLAY SOLO"
	solo_btn.custom_minimum_size = Vector2(0, 118)
	_style_mobile_button(solo_btn, Color(0.10, 0.62, 0.42), Color(0.55, 1.0, 0.78), 34)
	solo_btn.add_theme_stylebox_override(&"normal", _mobile_card_style(Color(0.10, 0.62, 0.42), Color(0.55, 1.0, 0.78), 20, 4, 6))
	_launch_buttons.append(solo_btn)
	solo_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.SOLO))
	right_v.add_child(solo_btn)

	_mobile_mp_toggle = Button.new()
	_mobile_mp_toggle.name = "MobileMultiplayerToggle"
	_mobile_mp_toggle.text = "Multiplayer / LAN  ▸"
	_mobile_mp_toggle.custom_minimum_size = Vector2(0, 62)
	_style_mobile_button(_mobile_mp_toggle, Color(0.14, 0.40, 0.62), Color(0.48, 0.82, 0.98), 23)
	_mobile_mp_toggle.pressed.connect(_toggle_mobile_multiplayer)
	right_v.add_child(_mobile_mp_toggle)

	var drawer: VBoxContainer = VBoxContainer.new()
	drawer.name = "MobileMultiplayerDrawer"
	drawer.add_theme_constant_override(&"separation", 10)
	drawer.visible = false
	right_v.add_child(drawer)
	_mobile_mp_drawer = drawer

	var split_btn: Button = Button.new()
	split_btn.name = "MobileSplitScreenButton"
	split_btn.text = "2-Player Split-Screen"
	split_btn.custom_minimum_size = Vector2(0, 60)
	_style_mobile_button(split_btn, Color(0.14, 0.44, 0.70), Color(0.48, 0.82, 0.98), 22)
	_launch_buttons.append(split_btn)
	split_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.SPLIT_SCREEN))
	drawer.add_child(split_btn)

	var p2_row: HBoxContainer = HBoxContainer.new()
	p2_row.add_theme_constant_override(&"separation", 10)
	drawer.add_child(p2_row)
	var p2_lbl: Label = _mk_label("P2 Vessel:", 20, Color(0.86, 0.95, 1.0))
	p2_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p2_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p2_row.add_child(p2_lbl)
	_p2_option = OptionButton.new()
	_p2_option.custom_minimum_size = Vector2(210, 54)
	_p2_option.add_theme_font_size_override(&"font_size", 21)
	_p2_option.add_theme_font_override(&"font", _bold())
	for i: int in range(VesselRoster.STARTER_IDS.size()):
		var vid2: String = VesselRoster.STARTER_IDS[i]
		_p2_option.add_item(str(VesselRoster.get_ratings(vid2)["display_name"]), i)
		if vid2 == _p2_vessel_id:
			_p2_option.select(i)
	_p2_option.item_selected.connect(_on_p2_vessel_selected)
	_p2_option.get_popup().add_theme_font_size_override(&"font_size", 21)
	p2_row.add_child(_p2_option)

	var is_web: bool = OS.has_feature("web")
	var host_btn: Button = Button.new()
	host_btn.name = "MobileHostLanButton"
	host_btn.text = "Host LAN Race"
	host_btn.custom_minimum_size = Vector2(0, 58)
	_style_mobile_button(host_btn, Color(0.56, 0.36, 0.14), Color(0.96, 0.74, 0.38), 22)
	_launch_buttons.append(host_btn)
	host_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.LAN_HOST))
	drawer.add_child(host_btn)

	var join_row: HBoxContainer = HBoxContainer.new()
	join_row.add_theme_constant_override(&"separation", 10)
	drawer.add_child(join_row)
	_ip_input = LineEdit.new()
	_ip_input.text = RaceLaunchConfig.lan_ip
	_ip_input.placeholder_text = "Host IP (e.g. 192.168.1.42)"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_input.custom_minimum_size = Vector2(0, 56)
	_ip_input.add_theme_font_size_override(&"font_size", 21)
	join_row.add_child(_ip_input)
	var join_btn: Button = Button.new()
	join_btn.name = "MobileJoinLanButton"
	join_btn.text = "Join LAN"
	join_btn.custom_minimum_size = Vector2(150, 56)
	_style_mobile_button(join_btn, Color(0.24, 0.38, 0.56), Color(0.60, 0.80, 0.96), 22)
	_launch_buttons.append(join_btn)
	join_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.LAN_JOIN))
	join_row.add_child(join_btn)

	var ips: PackedStringArray = RaceLaunchConfig.get_local_lan_ips()
	_lan_ip_label = _mk_label("Your LAN IP: %s" % ", ".join(ips), 18, Color(0.98, 0.90, 0.56))
	_lan_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drawer.add_child(_lan_ip_label)
	if is_web:
		host_btn.disabled = true
		host_btn.text = "Host LAN (Windows app only)"
		join_btn.disabled = true
		_ip_input.editable = false
		_lan_ip_label.text = "LAN play needs the Windows download."

	_status_label = _mk_label("", 19, Color(1.0, 0.68, 0.58))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drawer.add_child(_status_label)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(spacer)

	# Compact touch controls hint (desktop keyboard legend is not built on mobile).
	var hint_panel: PanelContainer = PanelContainer.new()
	hint_panel.name = "MobileTouchHint"
	var hsb: StyleBoxFlat = _panel_style(Color(0.04, 0.12, 0.19, 0.92), Color(0.18, 0.44, 0.58, 0.75), 12, 1)
	hsb.content_margin_top = 8
	hsb.content_margin_bottom = 8
	hsb.content_margin_left = 12
	hsb.content_margin_right = 12
	hint_panel.add_theme_stylebox_override(&"panel", hsb)
	right_v.add_child(hint_panel)
	_mobile_legend = hint_panel
	var hint_v: VBoxContainer = VBoxContainer.new()
	hint_v.add_theme_constant_override(&"separation", 2)
	hint_panel.add_child(hint_v)
	hint_v.add_child(_mk_label("Left circle: Drag = Effort & Steer", 19, Color(0.92, 0.98, 1.0), true, true))
	hint_v.add_child(_mk_label("Right: Jump/Dive, Trick, Item", 19, Color(0.92, 0.98, 1.0), true, true))

func _toggle_mobile_multiplayer() -> void:
	if _mobile_mp_drawer == null:
		return
	set_mobile_multiplayer_open(not _mobile_mp_drawer.visible)

func set_mobile_multiplayer_open(open: bool) -> void:
	if _mobile_mp_drawer == null:
		return
	_mobile_mp_drawer.visible = open
	if _mobile_mp_toggle != null:
		_mobile_mp_toggle.text = "Multiplayer / LAN  ▾" if open else "Multiplayer / LAN  ▸"

func is_mobile_multiplayer_open() -> bool:
	return _mobile_mp_drawer != null and _mobile_mp_drawer.visible

func _restyle_mobile_selection() -> void:
	for k: String in _course_buttons.keys():
		var cb: Button = _course_buttons[k]
		var sel: bool = k == _course_id
		var col: Color = Color(0.76, 0.36, 0.16) if k == RaceLaunchConfig.COURSE_ZAMBEZI else (Color(0.16, 0.50, 0.44) if k == RaceLaunchConfig.COURSE_MOUNTAIN else Color(0.14, 0.52, 0.68))
		if sel:
			_style_mobile_card(cb, col, col.lightened(0.3), true)
		else:
			_style_mobile_card(cb, Color(0.10, 0.24, 0.35), Color(0.28, 0.52, 0.66), false)
		var t: Label = _mobile_course_titles.get(k, null)
		if t != null:
			t.add_theme_color_override(&"font_color", Color(1, 1, 1) if sel else Color(0.80, 0.88, 0.93))
			t.text = ("✓ " if sel else "") + RaceLaunchConfig.course_display_name(k)
	for vid: String in _vessel_buttons.keys():
		var b: Button = _vessel_buttons[vid]
		var vsel: bool = vid == _p1_vessel_id
		var accent: Color = VESSEL_ACCENTS.get(vid, Color(0.3, 0.6, 0.8))
		if vsel:
			_style_mobile_card(b, accent.darkened(0.45), accent, true)
		else:
			_style_mobile_card(b, Color(0.10, 0.24, 0.35), Color(0.28, 0.52, 0.66), false)
		var n: Label = _mobile_vessel_names.get(vid, null)
		if n != null:
			n.add_theme_color_override(&"font_color", Color(1, 1, 1) if vsel else Color(0.80, 0.88, 0.93))
			n.text = ("✓ " if vsel else "") + str(VesselRoster.get_ratings(vid).get("display_name", vid))
