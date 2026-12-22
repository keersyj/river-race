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
var _quality_preset: QualitySettings.Preset = RaceLaunchConfig.quality_preset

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

func _ready() -> void:
	QualitySettings.apply_preset(get_viewport(), _quality_preset)
	_build_ui()
	var ver_badge: Label = Label.new()
	ver_badge.name = "VersionCornerBadge"
	ver_badge.text = "v0.3.2"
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
	_select_course(_course_id)
	_select_vessel(_p1_vessel_id)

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
	subtitle.text = "v0.3.2  •  The Thames (Chiswick–Putney) & Zambezi Gorge  •  60 Hz Physics"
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

	for cid: String in [RaceLaunchConfig.COURSE_THAMES, RaceLaunchConfig.COURSE_ZAMBEZI]:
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
	solo_btn.pressed.connect(_launch_mode.bind(RaceLaunchConfig.PlayMode.SOLO))
	right_v.add_child(solo_btn)

	var split_btn: Button = Button.new()
	split_btn.text = "2-Player Split-Screen  (Same PC)"
	split_btn.custom_minimum_size = Vector2(0, 46)
	_style_button(split_btn, Color(0.14, 0.44, 0.70), Color(0.18, 0.54, 0.82), Color(0.48, 0.82, 0.98), 18)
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
	legend_panel.add_theme_stylebox_override(&"panel", _panel_style(Color(0.04, 0.12, 0.19, 0.92), Color(0.18, 0.44, 0.58, 0.75), 10, 1))
	root_v.add_child(legend_panel)

	var legend_v: VBoxContainer = VBoxContainer.new()
	legend_v.add_theme_constant_override(&"separation", 4)
	legend_panel.add_child(legend_v)

	var p1_ctrl: Label = Label.new()
	p1_ctrl.text = "P1: WASD Move • Shift Drift/Spin • Space Hop/Flip • Q/E Lean/Roll • F/RMB Boost • Tab/X Item • Stop+Hold R Clear Hook/Anchor • V/C Camera View"
	p1_ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p1_ctrl.add_theme_font_size_override(&"font_size", 13)
	p1_ctrl.add_theme_color_override(&"font_color", Color(0.90, 0.97, 1.0))
	legend_v.add_child(p1_ctrl)

	var p2_ctrl: Label = Label.new()
	p2_ctrl.text = "P2 SPLIT: Arrows or I/J/K/L Move • RShift Drift/Spin • . Hop/Flip • ,/' Lean/Roll • Enter/RCtrl Boost • / Item • Stop+Hold Backspace Clear • M Camera View"

	var pad_ctrl: Label = Label.new()
	pad_ctrl.text = "GAMEPAD: Left Stick Move • A Hop/Flip • B Drift/Spin • LB/RB Lean/Roll • RT or X Boost • LT or Y Item • L3 (click stick) Clear Hook/Anchor   |   Split: 1 pad = P2 (P1 keyboard), 2 pads = P1 + P2"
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
		else:
			_course_desc_label.text = "The Thames: Classic London bends, bridge narrows, fast outer currents & rolling Tidal Bore Wave."
	for k: String in _course_buttons.keys():
		var cb: Button = _course_buttons[k]
		if k == cid:
			var col: Color = Color(0.76, 0.36, 0.16) if k == RaceLaunchConfig.COURSE_ZAMBEZI else Color(0.14, 0.52, 0.68)
			_style_button(cb, col.darkened(0.10), col, Color(1.0, 0.95, 0.60), 15)
		else:
			_style_button(cb, Color(0.10, 0.24, 0.35), Color(0.16, 0.34, 0.48), Color(0.28, 0.52, 0.66), 14)

func _select_vessel(vessel_id: String) -> void:
	if not VesselRoster.has_vessel(vessel_id):
		return
	_p1_vessel_id = vessel_id
	RaceLaunchConfig.p1_vessel_id = vessel_id
	var r: Dictionary = VesselRoster.get_ratings(vessel_id)
	_vessel_name_label.text = str(r["display_name"])
	_vessel_blurb_label.text = str(VESSEL_BLURBS.get(vessel_id, ""))
	for key: String in ["stability", "speed", "manoeuvrability", "mass", "jump_height"]:
		var val: float = float(r.get(key, 0.0))
		(_stat_bars[key] as ProgressBar).value = val
		(_stat_values[key] as Label).text = "%.1f / 5" % val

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
	QualitySettings.apply_preset(get_viewport(), _quality_preset)

func _touch_toggle_text() -> String:
	var on: bool = TouchControlsOverlay.should_show_by_default()
	return "Touch Controls: ON  (on-screen buttons in race)" if on else "Touch Controls: OFF  (tap to try on-screen buttons)"

func _launch_mode(mode: RaceLaunchConfig.PlayMode) -> void:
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
	var err: Error = get_tree().change_scene_to_file(RACE_SCENE_PATH)
	if err != OK:
		_status_label.text = "Failed to load race scene (error %d)." % err
