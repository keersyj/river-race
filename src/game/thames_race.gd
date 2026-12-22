## Keersy River Race — Playable Sprint 0 Thames Race (Solo, 2P Split-Screen, LAN Host/Join).
class_name ThamesRace
extends Node3D

const MAIN_MENU_PATH: String = "res://scenes/main_menu.tscn"
const START_S: float = 12.0
const GRID_LATERALS: Array[float] = [0.0, -4.2, 4.2, -2.1, 2.1, -6.0, 6.0, 0.0]

# --- Core simulation / course ---
var river: ThamesRiverFlowField = null
var course: CourseConfig = null
var wakes: RiverWakeField = null
var river_mesh: ThamesRiverMesh = null

var play_mode: RaceLaunchConfig.PlayMode = RaceLaunchConfig.PlayMode.SOLO
var sim_tick: int = 0
var race_elapsed: float = 0.0

# --- Local (Solo / Split-Screen) state keyed by peer_id (1, 2, 3...) ---
var states: Dictionary = {}       # int -> VesselState
var stats_map: Dictionary = {}    # int -> VesselStats
var vessel_ids: Dictionary = {}   # int -> String
var racer_names: Dictionary = {}  # int -> String
var is_ai: Dictionary = {}        # int -> bool
var visuals: Dictionary = {}      # int -> VesselVisual
var section_splits: Dictionary = {} # int -> Dictionary {1: float, 2: float}

# --- LAN ---
var net_session: RaceNetSession = null
var _lan_status_text: String = ""

# --- Cameras & split screen ---
var _cam_p1: Camera3D = null
var _cam_p2: Camera3D = null
var _split_root: VBoxContainer = null
var _vp1: SubViewport = null
var _vp2: SubViewport = null

# --- HUD ---
var _hud_layer: CanvasLayer = null
var _hud_p1: Dictionary = {}
var _hud_p2: Dictionary = {}
var _lan_banner: Label = null
var _finish_overlay: Control = null
var _finish_summary_label: Label = null
var _finish_shown: bool = false

# --- Demo / screenshot autopilot flag (off during normal play) ---
var autopilot_p1: bool = false

# --- Split-screen Left/Right modifier key tracking ---
var _lshift_held: bool = false
var _rshift_held: bool = false
var _rctrl_held: bool = false

func _ready() -> void:
	play_mode = RaceLaunchConfig.play_mode
	QualitySettings.apply_preset(get_viewport(), RaceLaunchConfig.quality_preset)

	river = ThamesRiverFlowField.new()
	course = river.make_course_config()
	wakes = RiverWakeField.new()

	_setup_environment()

	river_mesh = ThamesRiverMesh.new()
	river_mesh.name = "ThamesRiverMesh"
	add_child(river_mesh)
	river_mesh.build(river)

	match play_mode:
		RaceLaunchConfig.PlayMode.SOLO:
			_setup_solo()
		RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
			_setup_split_screen()
		RaceLaunchConfig.PlayMode.LAN_HOST:
			_setup_lan_host()
		RaceLaunchConfig.PlayMode.LAN_JOIN:
			_setup_lan_join()

	_setup_cameras_and_hud()
	_sync_visuals_and_cameras(1.0)

func _exit_tree() -> void:
	if net_session != null:
		net_session.disconnect_session()

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.keycode == KEY_SHIFT:
			if kev.location == KEY_LOCATION_RIGHT:
				_rshift_held = kev.pressed
			else:
				_lshift_held = kev.pressed
		elif kev.keycode == KEY_CTRL and kev.location == KEY_LOCATION_RIGHT:
			_rctrl_held = kev.pressed

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		_return_to_menu()

# ==============================================================================
# Environment & Lighting
# ==============================================================================

func _setup_environment() -> void:
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.56, 0.88)
	sky_mat.sky_horizon_color = Color(0.72, 0.87, 0.96)
	sky_mat.ground_bottom_color = Color(0.18, 0.30, 0.20)
	sky_mat.ground_horizon_color = Color(0.55, 0.72, 0.64)
	sky_mat.sun_angle_max = 28.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.88, 0.95)
	env.fog_density = 0.0012

	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	sun.shadow_enabled = RaceLaunchConfig.quality_preset != QualitySettings.Preset.LOW
	add_child(sun)

# ==============================================================================
# Mode setup
# ==============================================================================

func _start_yaw_at(s: float) -> float:
	var t: Vector3 = river.tangent_at_s(s)
	return atan2(-t.x, -t.z)

func _spawn_local_racer(peer_id: int, vid: String, display_label: String, slot_idx: int, ai_flag: bool) -> void:
	var lat_m: float = GRID_LATERALS[slot_idx % GRID_LATERALS.size()]
	var hw: float = maxf(river.half_width_at_s(START_S), 6.0)
	var signed_lat: float = clampf(lat_m / hw, -0.65, 0.65)
	var pos: Vector3 = river.point_at(START_S, signed_lat)
	var yaw: float = _start_yaw_at(START_S)

	var v_stats: VesselStats = VesselRoster.get_stats(vid)
	if v_stats == null:
		v_stats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
		vid = VesselRoster.LOG_FLUME

	var st: VesselState = VesselSimulation.make_initial_state(peer_id, pos, yaw, river)
	states[peer_id] = st
	stats_map[peer_id] = v_stats
	vessel_ids[peer_id] = vid
	racer_names[peer_id] = display_label
	is_ai[peer_id] = ai_flag
	section_splits[peer_id] = {}
	_ensure_visual(peer_id, vid)

func _remaining_vessels(exclude: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for vid: String in VesselRoster.STARTER_IDS:
		if not exclude.has(vid):
			out.append(vid)
	if out.is_empty():
		out.append(VesselRoster.KAYAK)
	return out

func _setup_solo() -> void:
	var p1_vid: String = RaceLaunchConfig.p1_vessel_id
	_spawn_local_racer(1, p1_vid, "You", 0, false)
	var others: Array[String] = _remaining_vessels([p1_vid])
	_spawn_local_racer(2, others[0], "Bot A", 1, true)
	var bot2_vid: String = others[1] if others.size() > 1 else VesselRoster.KAYAK
	_spawn_local_racer(3, bot2_vid, "Bot B", 2, true)

func _setup_split_screen() -> void:
	var p1_vid: String = RaceLaunchConfig.p1_vessel_id
	var p2_vid: String = RaceLaunchConfig.p2_vessel_id
	_spawn_local_racer(1, p1_vid, "Player 1", 1, false)
	_spawn_local_racer(2, p2_vid, "Player 2", 2, false)
	var others: Array[String] = _remaining_vessels([p1_vid, p2_vid])
	_spawn_local_racer(3, others[0], "Bot", 0, true)

func _create_net_session() -> void:
	net_session = RaceNetSession.new()
	net_session.name = "RaceNetSession"
	net_session.course_hash = river.course_hash()
	net_session.auto_tick = false
	net_session.sim_step_fn = _net_sim_step
	net_session.local_input_fn = _sample_p1_input
	net_session.peer_joined.connect(_on_net_peer_joined)
	net_session.peer_left.connect(_on_net_peer_left)
	net_session.handshake_completed.connect(_on_net_handshake)
	add_child(net_session)

func _setup_lan_host() -> void:
	_create_net_session()
	var err: Error = net_session.host_lan(RaceLaunchConfig.lan_port, GameConfig.MAX_PLAYERS)
	var ips: PackedStringArray = RaceLaunchConfig.get_local_lan_ips()
	if err != OK:
		_lan_status_text = "LAN Host failed (port %d error %d)" % [RaceLaunchConfig.lan_port, err]
		return
	var p1_vid: String = RaceLaunchConfig.p1_vessel_id
	var p1_stats: VesselStats = VesselRoster.get_stats(p1_vid)
	var pos: Vector3 = river.point_at(START_S, 0.0)
	var yaw: float = _start_yaw_at(START_S)
	net_session.add_vessel(1, p1_stats, pos)
	var st: VesselState = VesselSimulation.make_initial_state(1, pos, yaw, river)
	net_session.states[1] = st
	net_session.render_states[1] = st.duplicate_state()
	vessel_ids[1] = p1_vid
	racer_names[1] = "Host (You)"
	section_splits[1] = {}
	_ensure_visual(1, p1_vid)
	_lan_status_text = "HOSTING LAN  •  IP: %s  •  Port: %d  •  Waiting for racers..." % [", ".join(ips), RaceLaunchConfig.lan_port]

func _setup_lan_join() -> void:
	_create_net_session()
	var err: Error = net_session.join_lan(RaceLaunchConfig.lan_ip, RaceLaunchConfig.lan_port)
	if err != OK:
		_lan_status_text = "Failed to connect to %s:%d (error %d)" % [RaceLaunchConfig.lan_ip, RaceLaunchConfig.lan_port, err]
	else:
		_lan_status_text = "Connecting to %s:%d..." % [RaceLaunchConfig.lan_ip, RaceLaunchConfig.lan_port]

func _net_sim_step(st: VesselState, inp: VesselInput, _tick: int) -> VesselState:
	var v_stats: VesselStats = net_session.stats.get(st.peer_id, VesselRoster.get_stats(VesselRoster.LOG_FLUME))
	var nxt: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes, course, GameConfig.TICK_DT)
	wakes.record(nxt, v_stats)
	return nxt

func _on_net_peer_joined(peer_id: int) -> void:
	if net_session.is_host():
		var slot: int = maxi(net_session.states.size() - 1, 1)
		var vid: String = VesselRoster.STARTER_IDS[slot % VesselRoster.STARTER_IDS.size()]
		var v_stats: VesselStats = VesselRoster.get_stats(vid)
		var lat_m: float = GRID_LATERALS[slot % GRID_LATERALS.size()]
		var hw: float = maxf(river.half_width_at_s(START_S), 6.0)
		var pos: Vector3 = river.point_at(START_S, clampf(lat_m / hw, -0.65, 0.65))
		var yaw: float = _start_yaw_at(START_S)
		var st: VesselState = VesselSimulation.make_initial_state(peer_id, pos, yaw, river)
		net_session.states[peer_id] = st
		net_session.stats[peer_id] = v_stats
		vessel_ids[peer_id] = vid
		racer_names[peer_id] = "Peer %d" % peer_id
		section_splits[peer_id] = {}
		_ensure_visual(peer_id, vid)
		var ips: PackedStringArray = RaceLaunchConfig.get_local_lan_ips()
		_lan_status_text = "HOSTING LAN  •  IP: %s:%d  •  %d racer(s) on water" % [", ".join(ips), RaceLaunchConfig.lan_port, net_session.states.size()]
	else:
		var vid2: String = RaceLaunchConfig.p1_vessel_id if peer_id == net_session.local_peer_id else VesselRoster.STARTER_IDS[peer_id % VesselRoster.STARTER_IDS.size()]
		vessel_ids[peer_id] = vid2
		racer_names[peer_id] = "You" if peer_id == net_session.local_peer_id else ("Host" if peer_id == 1 else "Peer %d" % peer_id)
		section_splits[peer_id] = {}
		_ensure_visual(peer_id, vid2)

func _on_net_peer_left(peer_id: int) -> void:
	if visuals.has(peer_id):
		var v: VesselVisual = visuals[peer_id]
		v.queue_free()
		visuals.erase(peer_id)

func _on_net_handshake(accepted: bool, reason: String) -> void:
	if accepted:
		_lan_status_text = "Connected to %s:%d" % [RaceLaunchConfig.lan_ip, RaceLaunchConfig.lan_port]
		for pid: int in net_session.states.keys():
			if not visuals.has(pid):
				var vid: String = RaceLaunchConfig.p1_vessel_id if pid == net_session.local_peer_id else VesselRoster.STARTER_IDS[pid % VesselRoster.STARTER_IDS.size()]
				vessel_ids[pid] = vid
				section_splits[pid] = {}
				_ensure_visual(pid, vid)
	else:
		_lan_status_text = "LAN Handshake failed: %s" % reason

func _ensure_visual(peer_id: int, vid: String) -> void:
	if visuals.has(peer_id):
		return
	var vis: VesselVisual = VesselVisual.new()
	vis.name = "Vessel_%d" % peer_id
	add_child(vis)
	vis.setup(vid)
	vis.set_particle_scale(QualitySettings.particle_scale_for(RaceLaunchConfig.quality_preset))
	visuals[peer_id] = vis

# ==============================================================================
# Cameras & HUD
# ==============================================================================

func _setup_cameras_and_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HUDLayer"
	add_child(_hud_layer)

	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		_split_root = VBoxContainer.new()
		_split_root.set_anchors_preset(Control.PRESET_FULL_RECT)
		_split_root.add_theme_constant_override(&"separation", 3)
		_hud_layer.add_child(_split_root)

		var shared_world: World3D = get_viewport().world_3d

		# Top half — P1
		var c1: SubViewportContainer = SubViewportContainer.new()
		c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c1.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c1.stretch = true
		_split_root.add_child(c1)

		_vp1 = SubViewport.new()
		_vp1.world_3d = shared_world
		_vp1.handle_input_locally = false
		_vp1.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		c1.add_child(_vp1)

		_cam_p1 = Camera3D.new()
		_cam_p1.fov = 68.0
		_cam_p1.far = 900.0
		_vp1.add_child(_cam_p1)
		_cam_p1.current = true

		# Bottom half — P2
		var c2: SubViewportContainer = SubViewportContainer.new()
		c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c2.stretch = true
		_split_root.add_child(c2)

		_vp2 = SubViewport.new()
		_vp2.world_3d = shared_world
		_vp2.handle_input_locally = false
		_vp2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		c2.add_child(_vp2)

		_cam_p2 = Camera3D.new()
		_cam_p2.fov = 68.0
		_cam_p2.far = 900.0
		_vp2.add_child(_cam_p2)
		_cam_p2.current = true

		# Compact HUDs anchored to top half & bottom half
		_hud_p1 = _build_player_hud("P1", 0.0, 0.5)
		_hud_p2 = _build_player_hud("P2", 0.5, 1.0)
	else:
		_cam_p1 = Camera3D.new()
		_cam_p1.name = "ChaseCamera"
		_cam_p1.fov = 68.0
		_cam_p1.far = 900.0
		add_child(_cam_p1)
		_cam_p1.current = true
		_hud_p1 = _build_player_hud("", 0.0, 1.0)

	# LAN status banner
	if play_mode == RaceLaunchConfig.PlayMode.LAN_HOST or play_mode == RaceLaunchConfig.PlayMode.LAN_JOIN:
		_lan_banner = Label.new()
		_lan_banner.anchor_left = 0.2
		_lan_banner.anchor_right = 0.8
		_lan_banner.anchor_top = 0.0
		_lan_banner.offset_top = 10
		_lan_banner.offset_bottom = 36
		_lan_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lan_banner.add_theme_font_size_override(&"font_size", 14)
		_lan_banner.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.65))
		_hud_layer.add_child(_lan_banner)

	_build_finish_overlay()

func _hud_box_style(bg: Color = Color(0.05, 0.13, 0.20, 0.78)) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.32, 0.72, 0.86, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _build_player_hud(tag: String, top_anchor: float, bottom_anchor: float) -> Dictionary:
	var root: Control = Control.new()
	root.anchor_left = 0.0
	root.anchor_right = 1.0
	root.anchor_top = top_anchor
	root.anchor_bottom = bottom_anchor
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	# Top-left: Position + Section + Timer + Splits
	var tl_panel: PanelContainer = PanelContainer.new()
	tl_panel.anchor_left = 0.0
	tl_panel.anchor_top = 0.0
	tl_panel.offset_left = 16
	tl_panel.offset_top = 14
	tl_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(tl_panel)

	var tl_v: VBoxContainer = VBoxContainer.new()
	tl_v.add_theme_constant_override(&"separation", 2)
	tl_panel.add_child(tl_v)

	var pos_lbl: Label = Label.new()
	pos_lbl.text = "%s1st / 3" % (tag + "  " if not tag.is_empty() else "")
	pos_lbl.add_theme_font_size_override(&"font_size", 24)
	pos_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.92, 0.42))
	tl_v.add_child(pos_lbl)

	var sec_lbl: Label = Label.new()
	sec_lbl.text = "Section 1 / 3  •  00:00.00"
	sec_lbl.add_theme_font_size_override(&"font_size", 15)
	sec_lbl.add_theme_color_override(&"font_color", Color(0.92, 0.98, 1.0))
	tl_v.add_child(sec_lbl)

	var split_lbl: Label = Label.new()
	split_lbl.text = "The Thames  •  0 / 1800 m"
	split_lbl.add_theme_font_size_override(&"font_size", 13)
	split_lbl.add_theme_color_override(&"font_color", Color(0.72, 0.89, 0.96))
	tl_v.add_child(split_lbl)

	# Top-right: FPS + Ping + Esc hint
	var tr_panel: PanelContainer = PanelContainer.new()
	tr_panel.anchor_left = 1.0
	tr_panel.anchor_right = 1.0
	tr_panel.anchor_top = 0.0
	tr_panel.offset_left = -210
	tr_panel.offset_right = -16
	tr_panel.offset_top = 14
	tr_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(tr_panel)

	var perf_lbl: Label = Label.new()
	perf_lbl.text = "60 FPS  •  Esc: Menu"
	perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	perf_lbl.add_theme_font_size_override(&"font_size", 13)
	perf_lbl.add_theme_color_override(&"font_color", Color(0.82, 0.94, 0.98))
	tr_panel.add_child(perf_lbl)

	# Bottom-right: Speed + Stability/Tilt bar
	var br_panel: PanelContainer = PanelContainer.new()
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -250
	br_panel.offset_right = -16
	br_panel.offset_top = -98
	br_panel.offset_bottom = -14
	br_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(br_panel)

	var br_v: VBoxContainer = VBoxContainer.new()
	br_v.add_theme_constant_override(&"separation", 4)
	br_panel.add_child(br_v)

	var speed_lbl: Label = Label.new()
	speed_lbl.text = "0 km/h  (0.0 m/s)"
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_lbl.add_theme_font_size_override(&"font_size", 22)
	speed_lbl.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0))
	br_v.add_child(speed_lbl)

	var tilt_lbl: Label = Label.new()
	tilt_lbl.text = "Balance / Tilt"
	tilt_lbl.add_theme_font_size_override(&"font_size", 12)
	tilt_lbl.add_theme_color_override(&"font_color", Color(0.78, 0.92, 0.98))
	br_v.add_child(tilt_lbl)

	var tilt_bar: ProgressBar = ProgressBar.new()
	tilt_bar.min_value = 0.0
	tilt_bar.max_value = 1.0
	tilt_bar.step = 0.01
	tilt_bar.show_percentage = false
	tilt_bar.custom_minimum_size = Vector2(0, 14)
	var tb_bg: StyleBoxFlat = StyleBoxFlat.new()
	tb_bg.bg_color = Color(0.10, 0.18, 0.24, 1.0)
	tb_bg.set_corner_radius_all(5)
	var tb_fill: StyleBoxFlat = StyleBoxFlat.new()
	tb_fill.bg_color = Color(0.20, 0.85, 0.45, 1.0)
	tb_fill.set_corner_radius_all(5)
	tilt_bar.add_theme_stylebox_override(&"background", tb_bg)
	tilt_bar.add_theme_stylebox_override(&"fill", tb_fill)
	br_v.add_child(tilt_bar)

	# Centre capsize banner
	var cap_panel: PanelContainer = PanelContainer.new()
	cap_panel.anchor_left = 0.25
	cap_panel.anchor_right = 0.75
	cap_panel.anchor_top = 0.35
	cap_panel.anchor_bottom = 0.52
	cap_panel.visible = false
	cap_panel.add_theme_stylebox_override(&"panel", _hud_box_style(Color(0.68, 0.14, 0.10, 0.90)))
	root.add_child(cap_panel)

	var cap_lbl: Label = Label.new()
	cap_lbl.text = "CAPSIZED! Climbing back on..."
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap_lbl.add_theme_font_size_override(&"font_size", 24)
	cap_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.82))
	cap_panel.add_child(cap_lbl)

	return {
		"pos": pos_lbl,
		"sec": sec_lbl,
		"split": split_lbl,
		"perf": perf_lbl,
		"speed": speed_lbl,
		"tilt_bar": tilt_bar,
		"tilt_fill": tb_fill,
		"cap_panel": cap_panel,
		"cap_lbl": cap_lbl,
	}

func _build_finish_overlay() -> void:
	_finish_overlay = ColorRect.new()
	_finish_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.color = Color(0.03, 0.10, 0.16, 0.76)
	_finish_overlay.visible = false
	_hud_layer.add_child(_finish_overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	card.add_theme_stylebox_override(&"panel", _hud_box_style(Color(0.06, 0.18, 0.28, 0.96)))
	center.add_child(card)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 14)
	card.add_child(v)

	var hdr: Label = Label.new()
	hdr.text = "FINISH!  THE THAMES COMPLETE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override(&"font_size", 28)
	hdr.add_theme_color_override(&"font_color", Color(1.0, 0.92, 0.42))
	v.add_child(hdr)

	_finish_summary_label = Label.new()
	_finish_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finish_summary_label.add_theme_font_size_override(&"font_size", 17)
	_finish_summary_label.add_theme_color_override(&"font_color", Color(0.92, 0.98, 1.0))
	v.add_child(_finish_summary_label)

	var btns: HBoxContainer = HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override(&"separation", 14)
	v.add_child(btns)

	var again: Button = Button.new()
	again.text = "Race Again"
	again.custom_minimum_size = Vector2(160, 44)
	again.pressed.connect(_race_again)
	btns.add_child(again)

	var menu: Button = Button.new()
	menu.text = "Main Menu"
	menu.custom_minimum_size = Vector2(160, 44)
	menu.pressed.connect(_return_to_menu)
	btns.add_child(menu)

# ==============================================================================
# Input Sampling (Solo, Split-Screen P1/P2, AI)
# ==============================================================================

func _sample_p1_input(tick: int) -> VesselInput:
	if autopilot_p1:
		var st: VesselState = _get_active_states().get(1, null)
		if st != null:
			return _compute_ai_input(st, tick, 0.0, 0.92)
		return VesselInput.create(tick, 1.0, 0.0, 0.0, false)

	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		var thr: float = (1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0)
		var str_v: float = (1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0)
		var lean_v: float = (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0)
		var drift_v: bool = _lshift_held
		var hop_v: bool = Input.is_physical_key_pressed(KEY_SPACE)
		var boost_v: bool = Input.is_physical_key_pressed(KEY_F)
		return VesselInput.create(tick, thr, str_v, lean_v, boost_v, drift_v, hop_v)

	return VesselInput.from_input_map(tick)

func _sample_p2_input(tick: int) -> VesselInput:
	var thr: float = (1.0 if Input.is_physical_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_DOWN) else 0.0)
	var str_v: float = (1.0 if Input.is_physical_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_LEFT) else 0.0)
	var lean_v: float = (1.0 if Input.is_physical_key_pressed(KEY_APOSTROPHE) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_COMMA) else 0.0)
	var drift_v: bool = _rshift_held
	var hop_v: bool = Input.is_physical_key_pressed(KEY_SLASH) or Input.is_physical_key_pressed(KEY_PERIOD)
	var boost_v: bool = Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER) or _rctrl_held
	return VesselInput.create(tick, thr, str_v, lean_v, boost_v, drift_v, hop_v)

func _compute_ai_input(st: VesselState, tick: int, lane_bias: float, pace: float) -> VesselInput:
	var look_s: float = clampf(st.progress_s + 22.0, 0.0, river.get_length() + 10.0)
	var weave: float = sin(float(tick) * 0.02 + float(st.peer_id) * 2.1) * 0.22
	var target_lat: float = clampf(lane_bias + weave, -0.58, 0.58)
	var target_pos: Vector3 = river.point_at(look_s, target_lat)
	var to_target: Vector3 = target_pos - st.position
	to_target.y = 0.0
	var desired_yaw: float = atan2(-to_target.x, -to_target.z)
	var yaw_err: float = wrapf(desired_yaw - st.yaw, -PI, PI)
	# Positive steer turns right (decreases yaw); negative steer turns left (increases yaw)
	var steer: float = clampf(-yaw_err * 1.9, -1.0, 1.0)
	var drift_on: bool = absf(yaw_err) > 0.55 and st.speed > 7.5
	var boost_on: bool = absf(yaw_err) < 0.15 and ((tick + st.peer_id * 97) % 240) < 35
	var lean: float = clampf(-st.roll * 1.2, -1.0, 1.0)
	return VesselInput.create(tick, pace, steer, lean, boost_on, drift_on, false)

# ==============================================================================
# 60 Hz Simulation Step
# ==============================================================================

func _physics_process(_delta: float) -> void:
	step_simulation_tick()

func step_simulation_tick() -> void:
	if net_session != null:
		net_session.step_tick()
		sim_tick = net_session.server_tick
		race_elapsed = float(sim_tick) * GameConfig.TICK_DT
		wakes.prune(sim_tick)
		_record_splits(net_session.render_states)
		_check_finish(net_session.render_states)
	else:
		_step_local_tick()

func _step_local_tick() -> void:
	var ids: Array = states.keys()
	ids.sort()
	# 1. Step every vessel deterministically
	for id: int in ids:
		var st: VesselState = states[id]
		var v_stats: VesselStats = stats_map[id]
		var inp: VesselInput = null
		if is_ai.get(id, false):
			var bias: float = -0.25 if id == 2 else 0.25
			var pace: float = 0.89 if id == 2 else 0.93
			inp = _compute_ai_input(st, sim_tick, bias, pace)
		elif id == 1:
			inp = _sample_p1_input(sim_tick)
		else:
			inp = _sample_p2_input(sim_tick)
		var nxt: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes, course, GameConfig.TICK_DT)
		states[id] = nxt
		wakes.record(nxt, v_stats)

	# 2. Resolve pairwise boat-to-boat bumps
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			var a_id: int = ids[i]
			var b_id: int = ids[j]
			var evs: Array[BumpEvent] = BumpResolver.resolve(states[a_id], stats_map[a_id], states[b_id], stats_map[b_id], sim_tick + 1)
			for ev: BumpEvent in evs:
				if states.has(ev.peer_id):
					BumpResolver.apply(states[ev.peer_id], ev)

	sim_tick += 1
	race_elapsed = float(sim_tick) * GameConfig.TICK_DT
	wakes.prune(sim_tick)
	_record_splits(states)
	_check_finish(states)

func _record_splits(active: Dictionary) -> void:
	for pid: int in active.keys():
		var st: VesselState = active[pid]
		if not section_splits.has(pid):
			section_splits[pid] = {}
		var sp: Dictionary = section_splits[pid]
		if st.section >= 2 and not sp.has(1):
			sp[1] = race_elapsed
		if st.section >= 3 and not sp.has(2):
			sp[2] = race_elapsed

func _check_finish(active: Dictionary) -> void:
	if _finish_shown:
		return
	var local_id: int = net_session.local_peer_id if net_session != null else 1
	var p1: VesselState = active.get(local_id, null)
	if p1 != null and p1.finished:
		_finish_shown = true
		var rank: int = _rank_of(local_id, active)
		var sp: Dictionary = section_splits.get(local_id, {})
		var s1_str: String = _fmt_time(float(sp[1])) if sp.has(1) else "--"
		var s2_str: String = _fmt_time(float(sp[2])) if sp.has(2) else "--"
		_finish_summary_label.text = "Position: %s of %d
Total Time: %s
Section 1 Split: %s   •   Section 2 Split: %s" % [
			_ordinal(rank), active.size(), _fmt_time(p1.finish_time), s1_str, s2_str
		]
		_finish_overlay.visible = true

# ==============================================================================
# Frame Update: Visuals, Cameras, HUD
# ==============================================================================

func _process(delta: float) -> void:
	_sync_visuals_and_cameras(clampf(delta * 9.0, 0.0, 1.0))
	_update_hud()

func _get_active_states() -> Dictionary:
	if net_session != null:
		return net_session.render_states if not net_session.render_states.is_empty() else net_session.states
	return states

func _sync_visuals_and_cameras(cam_lerp: float) -> void:
	var active: Dictionary = _get_active_states()
	for pid: int in active.keys():
		if not visuals.has(pid):
			var vid: String = vessel_ids.get(pid, VesselRoster.STARTER_IDS[pid % VesselRoster.STARTER_IDS.size()])
			_ensure_visual(pid, vid)
		var vis: VesselVisual = visuals[pid]
		vis.apply_state(active[pid], river)

	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	if _cam_p1 != null and active.has(p1_id):
		_update_chase_camera(_cam_p1, active[p1_id], cam_lerp)
	if _cam_p2 != null and active.has(2):
		_update_chase_camera(_cam_p2, active[2], cam_lerp)

func _update_chase_camera(cam: Camera3D, st: VesselState, t: float) -> void:
	var fwd: Vector3 = VesselSimulation.forward_of(st.yaw)
	var desired_pos: Vector3 = st.position - fwd * 9.0 + Vector3(0.0, 4.2, 0.0)
	var look_target: Vector3 = st.position + fwd * 11.0 + Vector3(0.0, 1.0, 0.0)
	if t >= 0.99 or cam.global_position.length_squared() < 0.001:
		cam.global_position = desired_pos
	else:
		cam.global_position = cam.global_position.lerp(desired_pos, t)
	if cam.global_position.distance_squared_to(look_target) > 0.01:
		cam.look_at(look_target, Vector3.UP)

func _update_hud() -> void:
	var active: Dictionary = _get_active_states()
	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	if active.has(p1_id) and not _hud_p1.is_empty():
		_update_single_hud(_hud_p1, p1_id, active[p1_id], active, "P1" if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN else "")
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and active.has(2) and not _hud_p2.is_empty():
		_update_single_hud(_hud_p2, 2, active[2], active, "P2")
	if _lan_banner != null:
		_lan_banner.text = _lan_status_text

func _update_single_hud(hud: Dictionary, pid: int, st: VesselState, active: Dictionary, tag: String) -> void:
	var rank: int = _rank_of(pid, active)
	var prefix: String = (tag + "  ") if not tag.is_empty() else ""
	(hud["pos"] as Label).text = "%s%s / %d" % [prefix, _ordinal(rank), maxi(active.size(), 1)]
	(hud["sec"] as Label).text = "Section %d / %d  •  %s" % [st.section, course.section_count, _fmt_time(race_elapsed)]

	var sp: Dictionary = section_splits.get(pid, {})
	var split_txt: String = "%d / %d m" % [int(clampf(st.progress_s, 0.0, course.course_length_m)), int(course.course_length_m)]
	if sp.has(1):
		split_txt += "  •  S1 %s" % _fmt_time(float(sp[1]))
	if sp.has(2):
		split_txt += "  •  S2 %s" % _fmt_time(float(sp[2]))
	(hud["split"] as Label).text = split_txt

	var fps: int = Engine.get_frames_per_second()
	if net_session != null:
		(hud["perf"] as Label).text = "%d FPS  •  Ping %.0f ms  •  Esc" % [fps, net_session.get_ping_ms()]
	else:
		(hud["perf"] as Label).text = "%d FPS  •  Esc: Menu" % fps

	var kmh: float = st.speed * 3.6
	(hud["speed"] as Label).text = "%.0f km/h  (%.1f m/s)" % [kmh, st.speed]

	var v_stats: VesselStats = (net_session.stats.get(pid, null) if net_session != null else stats_map.get(pid, null))
	if v_stats == null:
		v_stats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var tilt: float = VesselSimulation.tilt_fraction(st, v_stats)
	(hud["tilt_bar"] as ProgressBar).value = clampf(tilt, 0.0, 1.0)
	var fill: StyleBoxFlat = hud["tilt_fill"]
	if st.capsized or tilt >= 0.8:
		fill.bg_color = Color(0.95, 0.24, 0.20, 1.0)
	elif tilt >= 0.5:
		fill.bg_color = Color(0.96, 0.64, 0.16, 1.0)
	else:
		fill.bg_color = Color(0.20, 0.85, 0.45, 1.0)

	var cap_panel: PanelContainer = hud["cap_panel"]
	cap_panel.visible = st.capsized
	if st.capsized:
		(hud["cap_lbl"] as Label).text = "CAPSIZED! Climbing back on... %.1fs" % maxf(st.capsize_timer, 0.0)

func _rank_of(pid: int, active: Dictionary) -> int:
	if not active.has(pid):
		return 1
	var my_s: float = (active[pid] as VesselState).progress_s
	var rank: int = 1
	for other_id: int in active.keys():
		if other_id != pid and (active[other_id] as VesselState).progress_s > my_s:
			rank += 1
	return rank

static func _ordinal(n: int) -> String:
	match n:
		1: return "1st"
		2: return "2nd"
		3: return "3rd"
		_: return "%dth" % n

static func _fmt_time(sec: float) -> String:
	var m: int = int(sec / 60.0)
	var s: float = sec - float(m) * 60.0
	return "%02d:%05.2f" % [m, s]

func _race_again() -> void:
	get_tree().reload_current_scene()

func _return_to_menu() -> void:
	if net_session != null:
		net_session.disconnect_session()
	get_tree().change_scene_to_file(MAIN_MENU_PATH)
