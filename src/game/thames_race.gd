## Keersy River Race v0.2.1 — Playable Thames Race (Solo, 2P Split-Screen, LAN Host/Join).
## Includes paddling animations, exhaustion/stamina boost bar, jump ramps + mid-air tricks,
## stronger visible currents, floating power-up buoys (Hook, Anchor, Speed/Manoeuvre/Mass boosts),
## floating spiked river mines, and stochastic attribute+angle boat-to-boat collisions!
class_name ThamesRace
extends Node3D

const MAIN_MENU_PATH: String = "res://scenes/main_menu.tscn"
const START_S: float = 12.0
const SPLIT_MINIMAP_SHIFT: float = 206.0
const GRID_LATERALS: Array[float] = [0.0, -4.2, 4.2, -2.1, 2.1, -6.0, 6.0, 0.0]

# --- Core simulation / course ---
var river: RiverFlowField = null
var course: CourseConfig = null
var wakes: RiverWakeField = null
var river_mesh: Node3D = null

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

# --- v0.2.0 World Props & Hook Rope Visuals ---
var buoy_cooldowns: Dictionary = {}   # buoy_index -> float seconds
var mine_cooldowns: Dictionary = {}   # mine_index -> float seconds
var _hook_ropes: Dictionary = {}      # hooker_peer_id -> MeshInstance3D
var _upset_popup_timer: float = 0.0
var _upset_popup_text: String = ""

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

# --- Split-screen Left/Right modifier & edge-trigger tracking ---
var _lshift_held: bool = false
var _rshift_held: bool = false
var _rctrl_held: bool = false
var _p1_hop_prev: bool = false
var _p2_hop_prev: bool = false
var _p1_item_prev: bool = false
var _p2_item_prev: bool = false

# --- v0.2.1 Minimap, camera views, gamepad edge tracking ---
var minimap: CourseMinimap = null
var cam_mode_p1: int = RaceLaunchConfig.CameraMode.CHASE
var cam_mode_p2: int = RaceLaunchConfig.CameraMode.CHASE
var _p1_view_prev: bool = false
var _p2_view_prev: bool = false
var _p1_joy_hop_prev: bool = false
var _p2_joy_hop_prev: bool = false
var _p1_joy_item_prev: bool = false
var _p2_joy_item_prev: bool = false
## v0.4.1 dedicated Backflip edges (B = P1, ; = P2, gamepad R3 click). Space / A / . never flip.
var _p1_flip_prev: bool = false
var _p2_flip_prev: bool = false
var _p1_joy_flip_prev: bool = false
var _p2_joy_flip_prev: bool = false
var _cam_roll_p1: float = 0.0
var _cam_roll_p2: float = 0.0
var _view_toast_p1: Label = null
var _view_toast_p2: Label = null
var _view_toast_p1_timer: float = 0.0
var _view_toast_p2_timer: float = 0.0
var _bore_warn_p1: Label = null
var _bore_warn_p2: Label = null

# --- v0.5.0 Circle Controller state (P1 + split-screen P2) ---
var _p1_circle: CircleControllerState = CircleControllerState.new()
var _p2_circle: CircleControllerState = CircleControllerState.new()
var _p1_touch_was_active: bool = false
var _p1_joy_was_active: bool = false
var _p2_joy_was_active: bool = false

# --- v0.3.0 / v0.5.0 Always-visible Circle Controller + optional mobile touch buttons ---
var touch_controls: TouchControlsOverlay = null
var _touch_layer: CanvasLayer = null
var _touch_layout_active: bool = false

# --- v0.3.1 Sound Effects & Dynamic Ambience ---
var sfx_manager: SfxManager = null
var _mute_btn: Button = null
var _prev_sfx_state: VesselState = null
var _paddle_sfx_cd: float = 0.0
var _carve_splash_cd: float = 0.0
var _pier_sfx_cd: float = 0.0
## v0.3.9: boat-bump SFX gate. On the Zambezi the player boat can ride alongside an AI boat and stay
## in hull contact for seconds; resolve() then returns small rubbing impulses every 1-2 ticks, so the
## boat_bump "BOING" (+ splash) played ~4 times a second = continuous "boing boing". Bump sounds now
## play only for a meaningful impact and at most once per BUMP_SFX_COOLDOWN seconds.
var _bump_sfx_cd: float = 0.0
const BUMP_SFX_COOLDOWN: float = 0.5
const BUMP_SFX_MIN_IMPULSE: float = 0.75
var _boost_sfx_cd: float = 0.0
var _whirlpool_sling_cd: float = 0.0
var _shallow_sfx_cd: float = 0.0
var _shallow_toast_cd: float = 0.0
var _bridge_announced: Dictionary = {}
var _start_cue_played: bool = false

# --- v0.4.0 Power-Up System Overhaul (active Cannonballs, Humpback Whales, Sharks) ---
var powerup_entities: Dictionary = PowerUpResolver.create_entities_state()

# --- v0.4.1 Thames river traffic: upriver rowing sculls + cruising narrowboats (deterministic) ---
var traffic: ThamesTraffic = null
var _traffic_nodes: Dictionary = {}      # obstacle_id -> Node3D
var _traffic_sfx_cd: float = 0.0
## v0.4.1 incoming Whale / Shark dive warning banners (one per local view)
var _threat_banner_p1: PanelContainer = null
var _threat_banner_p2: PanelContainer = null
var _threat_lbl_p1: Label = null
var _threat_lbl_p2: Label = null
var _threat_style_p1: StyleBoxFlat = null
var _threat_style_p2: StyleBoxFlat = null
var _threat_prev_p1: String = ""
var _threat_prev_p2: String = ""
const THREAT_WARN_RANGE_M: float = 55.0
var _cannonball_nodes: Dictionary = {}   # entity_id -> Node3D
var _whale_nodes: Dictionary = {}        # entity_id -> Node3D
var _shark_nodes: Dictionary = {}        # entity_id -> Node3D

## v0.3.8: false until the course, racers, audio and HUD are built. When the Main Menu hands over
## its launch overlay, the build is spread across frames so the overlay keeps animating.
var race_built: bool = false
var _staged_build: bool = false

func _ready() -> void:
	play_mode = RaceLaunchConfig.play_mode
	QualitySettings.apply_preset(get_viewport(), RaceLaunchConfig.quality_preset)
	if _launch_overlay_node() != null:
		_staged_build = true
		set_physics_process(false)
		set_process(false)
		_build_race_staged()
		return
	_build_course()
	_build_racers_and_hud()
	race_built = true

func _launch_overlay_node() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.root.get_node_or_null("LaunchOverlay")

## Shows a stage message on the launch overlay and lets the browser paint 2 frames.
func _launch_stage(text: String) -> void:
	await _launch_progress(-1.0, text)

## v0.3.9: staged determinate progress. Updates the bar + status label, then yields frames so
## mobile Chrome actually paints each stage before the next (possibly blocking) build step.
func _launch_progress(pct: float, text: String) -> void:
	var ov: Node = _launch_overlay_node()
	if ov != null:
		if pct >= 0.0 and ov.has_method(&"set_progress"):
			ov.call(&"set_progress", pct, text)
		elif ov.has_method(&"set_stage"):
			ov.call(&"set_stage", text)
	launch_progress_log.append(pct)
	await get_tree().process_frame
	await get_tree().process_frame
	# Hold each stage briefly so the bar visibly eases to the new chunk and the label can be read.
	if pct >= 0.0 and pct < 100.0:
		await get_tree().create_timer(LAUNCH_STAGE_MIN_S).timeout

## v0.3.9: progress values requested during the staged launch (tests check distinct stages).
var launch_progress_log: Array[float] = []
const LAUNCH_STAGE_MIN_S: float = 0.22

func _build_race_staged() -> void:
	await _launch_progress(20.0, "Loading course...")
	if not is_inside_tree():
		return
	await _launch_progress(35.0, "Building river current & flow field...")
	if not is_inside_tree():
		return
	_build_course_flow()
	await _launch_progress(60.0, "Shaping riverbanks, bridges & scenery...")
	if not is_inside_tree():
		return
	_build_course_mesh()
	await _launch_progress(80.0, "Launching vessels & pilots...")
	if not is_inside_tree():
		return
	_build_racers_and_hud()
	await _launch_progress(95.0, "Preparing water & sound...")
	if not is_inside_tree():
		return
	# Let the renderer compile shaders for a few frames while the overlay is still shown.
	for _i: int in range(3):
		await get_tree().process_frame
	await _launch_progress(100.0, "Ready! Dropping into the river...")
	# Brief beat at 100% (at least ~150 ms and a few drawn frames) before the river appears.
	var t_full: int = Time.get_ticks_msec()
	for _j: int in range(3):
		await get_tree().process_frame
	var left_ms: int = 150 - int(Time.get_ticks_msec() - t_full)
	if left_ms > 0:
		await get_tree().create_timer(float(left_ms) / 1000.0).timeout
	var ov: Node = _launch_overlay_node()
	if ov != null:
		ov.queue_free()
	race_built = true
	set_physics_process(true)
	set_process(true)

func _build_course() -> void:
	_build_course_flow()
	_build_course_mesh()

## v0.3.9: course build split into flow field and mesh so the launch bar can show a stage between.
func _build_course_flow() -> void:
	wakes = RiverWakeField.new()
	if RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_ZAMBEZI:
		river = ZambeziRiverFlowField.new()
		course = (river as ZambeziRiverFlowField).make_course_config()
	elif RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_MOUNTAIN:
		river = MountainRiverFlowField.new()
		course = (river as MountainRiverFlowField).make_course_config()
	else:
		river = ThamesRiverFlowField.new()
		course = (river as ThamesRiverFlowField).make_course_config()
	_setup_environment()

func _build_course_mesh() -> void:
	if river is ZambeziRiverFlowField:
		var zf: ZambeziRiverFlowField = river as ZambeziRiverFlowField
		var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
		zm.name = "ZambeziRiverMesh"
		add_child(zm)
		zm.build(zf)
		river_mesh = zm
	elif river is MountainRiverFlowField:
		var mf: MountainRiverFlowField = river as MountainRiverFlowField
		var mm: MountainRiverMesh = MountainRiverMesh.new()
		mm.name = "MountainRiverMesh"
		mm.build(mf)
		add_child(mm)
		river_mesh = mm
	else:
		var tf: ThamesRiverFlowField = river as ThamesRiverFlowField
		var tm: ThamesRiverMesh = ThamesRiverMesh.new()
		tm.name = "ThamesRiverMesh"
		# v0.3.8: build BEFORE entering the tree so the mesh is generated once (was built twice).
		tm.build(tf)
		add_child(tm)
		river_mesh = tm

func _build_racers_and_hud() -> void:
	match play_mode:
		RaceLaunchConfig.PlayMode.SOLO:
			_setup_solo()
		RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
			_setup_split_screen()
		RaceLaunchConfig.PlayMode.LAN_HOST:
			_setup_lan_host()
		RaceLaunchConfig.PlayMode.LAN_JOIN:
			_setup_lan_join()

	sfx_manager = SfxManager.new()
	sfx_manager.name = "SfxManager"
	add_child(sfx_manager)

	_setup_cameras_and_hud()
	_setup_traffic()
	_sync_visuals_and_cameras(1.0)

func _exit_tree() -> void:
	if net_session != null:
		net_session.disconnect_session()

func _input(event: InputEvent) -> void:
	if sfx_manager != null and (event is InputEventKey or event is InputEventScreenTouch or event is InputEventMouseButton):
		sfx_manager.unlock_audio()
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		# Use the physical key so Shift/Ctrl state never depends on layout or modifiers.
		var pk: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if pk == KEY_SHIFT:
			if kev.location == KEY_LOCATION_RIGHT:
				_rshift_held = kev.pressed
			elif kev.location == KEY_LOCATION_LEFT:
				_lshift_held = kev.pressed
			else:
				_lshift_held = kev.pressed
				_rshift_held = kev.pressed
		elif pk == KEY_CTRL and kev.location != KEY_LOCATION_LEFT:
			_rctrl_held = kev.pressed
		# Tab is P1's power-up key: swallow it so it never cycles UI focus.
		if pk == KEY_TAB and not _finish_shown:
			get_viewport().set_input_as_handled()
		# N toggles Audio Mute on desktop.
		if pk == KEY_N and kev.pressed and not kev.echo:
			_on_toggle_mute()

func _notification(what: int) -> void:
	# Never leave Shift/Ctrl "stuck" held if the window loses focus mid-press.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_lshift_held = false
		_rshift_held = false
		_rctrl_held = false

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
	var is_zambezi: bool = RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_ZAMBEZI
	var is_mountain: bool = RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_MOUNTAIN
	# v0.4.2+: Cohesive sunlit sky, ACES tonemap & smooth horizon depth fog.
	sky_mat.sky_top_color = Color(0.10, 0.36, 0.78) if is_zambezi else (Color(0.08, 0.34, 0.78) if is_mountain else Color(0.13, 0.42, 0.82))
	sky_mat.sky_horizon_color = Color(0.97, 0.78, 0.56) if is_zambezi else (Color(0.76, 0.88, 0.96) if is_mountain else Color(0.72, 0.84, 0.94))
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.16)
	sky_mat.ground_horizon_color = Color(0.64, 0.60, 0.50) if is_zambezi else Color(0.52, 0.68, 0.62)
	sky_mat.sun_angle_max = 26.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.56
	env.ambient_light_sky_contribution = 0.82
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.90, 0.80, 0.66) if is_zambezi else Color(0.72, 0.84, 0.94)
	env.fog_aerial_perspective = 0.40
	env.fog_depth_begin = 155.0
	env.fog_depth_end = 355.0
	env.fog_depth_curve = 1.45

	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.93, 0.80) if is_zambezi else (Color(1.0, 0.98, 0.93) if is_mountain else Color(1.0, 0.96, 0.88))
	sun.light_energy = 1.32 if is_zambezi else (1.24 if is_mountain else 1.18)
	sun.rotation_degrees = Vector3(-40.0, -34.0, 0.0)
	QualitySettings.configure_sun_shadows(sun, RaceLaunchConfig.quality_preset)
	add_child(sun)

# ==============================================================================
# Mode setup
# ==============================================================================

func _start_yaw_at(s: float) -> float:
	var t: Vector3 = river.call(&"tangent_at_s", s)
	return atan2(-t.x, -t.z)

func _spawn_local_racer(peer_id: int, vid: String, display_label: String, slot_idx: int, ai_flag: bool) -> void:
	var lat_m: float = GRID_LATERALS[slot_idx % GRID_LATERALS.size()]
	var hw: float = maxf(float(river.call(&"half_width_at_s", START_S)), 6.0)
	var signed_lat: float = clampf(lat_m / hw, -0.65, 0.65)
	var pos: Vector3 = river.call(&"point_at", START_S, signed_lat)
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
	net_session.post_step_fn = _net_post_step
	net_session.local_input_fn = _sample_p1_input
	net_session.peer_joined.connect(_on_net_peer_joined)
	net_session.peer_left.connect(_on_net_peer_left)
	net_session.handshake_completed.connect(_on_net_handshake)
	net_session.bump_occurred.connect(_on_bump_occurred)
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
	var pos: Vector3 = river.call(&"point_at", START_S, 0.0)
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

func _net_post_step(active_states: Dictionary, tick_inputs: Dictionary, _tick: int) -> void:
	PowerUpResolver.step_world(active_states, tick_inputs, net_session.stats, river, buoy_cooldowns, mine_cooldowns, GameConfig.TICK_DT, powerup_entities)
	_handle_powerup_events(net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1)
	_step_traffic(active_states, net_session.stats, _tick, net_session.local_peer_id if net_session.local_peer_id > 0 else 1)

func _on_bump_occurred(_tick: int, evs: Array[BumpEvent]) -> void:
	var local_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	var played_bump: bool = false
	for ev: BumpEvent in evs:
		if ev.is_upset:
			_upset_popup_timer = 1.8
			_upset_popup_text = "UPSET BUMP!"
		if sfx_manager != null and not played_bump and _bump_sfx_cd <= 0.0 and ev.impulse.length() >= BUMP_SFX_MIN_IMPULSE and (ev.peer_id == local_id or ev.other_peer_id == local_id):
			var heavy: bool = ev.is_upset or ev.impulse.length() > 4.5
			sfx_manager.play("boat_ram" if heavy else "boat_bump", 1.58 if heavy else 1.38)
			sfx_manager.play("splash_medium" if heavy else "splash_small", 1.15 if heavy else 0.92, true)
			played_bump = true
			_bump_sfx_cd = BUMP_SFX_COOLDOWN

func _on_net_peer_joined(peer_id: int) -> void:
	if net_session.is_host():
		var slot: int = maxi(net_session.states.size() - 1, 1)
		var vid: String = VesselRoster.STARTER_IDS[slot % VesselRoster.STARTER_IDS.size()]
		var v_stats: VesselStats = VesselRoster.get_stats(vid)
		var lat_m: float = GRID_LATERALS[slot % GRID_LATERALS.size()]
		var hw: float = maxf(float(river.call(&"half_width_at_s", START_S)), 6.0)
		var pos: Vector3 = river.call(&"point_at", START_S, clampf(lat_m / hw, -0.65, 0.65))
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
	vis.set_head_owner_peer(peer_id)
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

		var c1: SubViewportContainer = SubViewportContainer.new()
		c1.focus_mode = Control.FOCUS_NONE
		c1.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		_cam_p1.far = QualitySettings.camera_far_distance()
		_vp1.add_child(_cam_p1)
		_cam_p1.current = true

		var c2: SubViewportContainer = SubViewportContainer.new()
		c2.focus_mode = Control.FOCUS_NONE
		c2.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		_cam_p2.far = QualitySettings.camera_far_distance()
		_vp2.add_child(_cam_p2)
		_cam_p2.current = true

		_hud_p1 = _build_player_hud("P1", 0.0, 0.5, "R", "Tab/X")
		_hud_p2 = _build_player_hud("P2", 0.5, 1.0, "Backspace", "/")
	else:
		_cam_p1 = Camera3D.new()
		_cam_p1.name = "ChaseCamera"
		_cam_p1.fov = 68.0
		_cam_p1.far = QualitySettings.camera_far_distance()
		add_child(_cam_p1)
		_cam_p1.current = true
		_hud_p1 = _build_player_hud("", 0.0, 1.0, "R", "Tab/X")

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
	_setup_touch_controls()

	cam_mode_p1 = int(RaceLaunchConfig.camera_mode)
	cam_mode_p2 = int(RaceLaunchConfig.camera_mode)
	_build_minimap_and_overlays()
	_disable_hud_focus(_hud_layer)

func _hud_box_style(bg: Color = Color(0.05, 0.13, 0.20, 0.80)) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.32, 0.72, 0.86, 0.70)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_bar(fill_col: Color, height: int = 14) -> Array:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.01
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.18, 0.24, 1.0)
	bg.set_corner_radius_all(5)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override(&"background", bg)
	bar.add_theme_stylebox_override(&"fill", fill)
	return [bar, fill]

func _build_player_hud(tag: String, top_anchor: float, bottom_anchor: float, clear_key: String, item_key: String) -> Dictionary:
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
	tr_panel.offset_left = -220
	tr_panel.offset_right = -16
	tr_panel.offset_top = 14
	tr_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(tr_panel)
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and tag == "P2":
		# Make room for the shared minimap straddling the divider on the right.
		tr_panel.offset_left -= SPLIT_MINIMAP_SHIFT
		tr_panel.offset_right -= SPLIT_MINIMAP_SHIFT

	var tr_h: HBoxContainer = HBoxContainer.new()
	tr_h.add_theme_constant_override(&"separation", 8)
	tr_panel.add_child(tr_h)

	var perf_lbl: Label = Label.new()
	perf_lbl.text = "60 FPS  •  Esc: Menu"
	perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	perf_lbl.add_theme_font_size_override(&"font_size", 13)
	perf_lbl.add_theme_color_override(&"font_color", Color(0.82, 0.94, 0.98))
	tr_h.add_child(perf_lbl)

	if tag != "P2":
		var m_btn: Button = Button.new()
		m_btn.name = "MuteButton"
		m_btn.text = "SFX ON"
		m_btn.focus_mode = Control.FOCUS_NONE
		m_btn.add_theme_font_size_override(&"font_size", 12)
		m_btn.custom_minimum_size = Vector2(68, 24)
		m_btn.pressed.connect(_on_toggle_mute)
		tr_h.add_child(m_btn)
		_mute_btn = m_btn
		tr_panel.offset_left -= 76

		# v0.4.4: Fullscreen toggle (vector 4-corner icon).
		var fs_btn: FullscreenToggleButton = FullscreenToggleButton.new()
		if _fullscreen_button_mobile():
			# Phones render the 720-tall logical canvas at ~0.54x: a standalone 80x80 logical px
			# button (~43x43 CSS px) placed just left of the top-right bar, clear of the minimap.
			fs_btn.custom_minimum_size = Vector2(80, 80)
			fs_btn.anchor_left = 1.0
			fs_btn.anchor_right = 1.0
			fs_btn.anchor_top = 0.0
			fs_btn.anchor_bottom = 0.0
			# Also stay left of the touch-controls CAM pill (which spans ~326..222 logical px from the right edge).
			fs_btn.offset_right = minf(tr_panel.offset_left - 10.0, -336.0)
			fs_btn.offset_left = fs_btn.offset_right - 80.0
			fs_btn.offset_top = 12.0
			fs_btn.offset_bottom = 92.0
			root.add_child(fs_btn)
		else:
			# Desktop: inside the top-right bar, right next to SFX ON.
			fs_btn.custom_minimum_size = Vector2(46, 34)
			fs_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tr_h.add_child(fs_btn)
			tr_panel.offset_left -= 54

	# Bottom-left: v0.4.0 Two-Slot FIFO Power-Up Queue, placed clear of the v0.5.0 Circle Controller.
	var bl_panel: PanelContainer = PanelContainer.new()
	bl_panel.anchor_left = 0.0
	bl_panel.anchor_top = 1.0
	bl_panel.anchor_bottom = 1.0
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		bl_panel.offset_left = 148
		bl_panel.offset_right = 464
		bl_panel.offset_top = -124
		bl_panel.offset_bottom = -14
	else:
		bl_panel.offset_left = 16
		bl_panel.offset_right = 332
		bl_panel.offset_top = -366
		bl_panel.offset_bottom = -256
	bl_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(bl_panel)

	var bl_v: VBoxContainer = VBoxContainer.new()
	bl_v.add_theme_constant_override(&"separation", 4)
	bl_panel.add_child(bl_v)

	var item_hdr: Label = Label.new()
	item_hdr.text = "POWER-UPS  [%s]  (FIFO)" % item_key
	item_hdr.add_theme_font_size_override(&"font_size", 11)
	item_hdr.add_theme_color_override(&"font_color", Color(0.70, 0.90, 0.98))
	bl_v.add_child(item_hdr)

	var slots_row: HBoxContainer = HBoxContainer.new()
	slots_row.add_theme_constant_override(&"separation", 8)
	slots_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	bl_v.add_child(slots_row)

	# Slot 1 (Primary — BIGGER card, always used next!)
	var slot1_panel: PanelContainer = PanelContainer.new()
	slot1_panel.name = "PowerUpSlot1"
	slot1_panel.custom_minimum_size = Vector2(182, 58)
	var slot1_style: StyleBoxFlat = StyleBoxFlat.new()
	slot1_style.bg_color = Color(0.06, 0.14, 0.22, 0.92)
	slot1_style.border_color = Color(1.0, 0.88, 0.28, 0.90)
	slot1_style.set_border_width_all(2)
	slot1_style.set_corner_radius_all(8)
	slot1_style.set_content_margin_all(6)
	slot1_panel.add_theme_stylebox_override(&"panel", slot1_style)
	slots_row.add_child(slot1_panel)

	var s1_h: HBoxContainer = HBoxContainer.new()
	s1_h.add_theme_constant_override(&"separation", 6)
	slot1_panel.add_child(s1_h)

	var slot1_icon: PowerUpIcon = PowerUpIcon.new()
	slot1_icon.custom_minimum_size = Vector2(40, 40)
	s1_h.add_child(slot1_icon)

	var s1_v: VBoxContainer = VBoxContainer.new()
	s1_v.add_theme_constant_override(&"separation", 1)
	s1_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s1_h.add_child(s1_v)

	var s1_tag: Label = Label.new()
	s1_tag.text = "NEXT"
	s1_tag.add_theme_font_size_override(&"font_size", 10)
	s1_tag.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.42))
	s1_v.add_child(s1_tag)

	var item_lbl: Label = Label.new()
	item_lbl.text = "EMPTY"
	item_lbl.add_theme_font_size_override(&"font_size", 14)
	item_lbl.add_theme_color_override(&"font_color", Color(0.65, 0.78, 0.84))
	s1_v.add_child(item_lbl)

	# Slot 2 (Secondary — SMALLER card beside Slot 1, shifts into Slot 1 when fired!)
	var slot2_wrap: VBoxContainer = VBoxContainer.new()
	slot2_wrap.alignment = BoxContainer.ALIGNMENT_END
	slots_row.add_child(slot2_wrap)

	var slot2_panel: PanelContainer = PanelContainer.new()
	slot2_panel.name = "PowerUpSlot2"
	slot2_panel.custom_minimum_size = Vector2(106, 44)
	var slot2_style: StyleBoxFlat = StyleBoxFlat.new()
	slot2_style.bg_color = Color(0.05, 0.11, 0.18, 0.84)
	slot2_style.border_color = Color(0.38, 0.58, 0.70, 0.65)
	slot2_style.set_border_width_all(1)
	slot2_style.set_corner_radius_all(7)
	slot2_style.set_content_margin_all(4)
	slot2_panel.add_theme_stylebox_override(&"panel", slot2_style)
	slot2_wrap.add_child(slot2_panel)

	var s2_h: HBoxContainer = HBoxContainer.new()
	s2_h.add_theme_constant_override(&"separation", 4)
	slot2_panel.add_child(s2_h)

	var slot2_icon: PowerUpIcon = PowerUpIcon.new()
	slot2_icon.custom_minimum_size = Vector2(26, 26)
	s2_h.add_child(slot2_icon)

	var s2_v: VBoxContainer = VBoxContainer.new()
	s2_v.add_theme_constant_override(&"separation", 0)
	s2_h.add_child(s2_v)

	var s2_tag: Label = Label.new()
	s2_tag.text = "2ND"
	s2_tag.add_theme_font_size_override(&"font_size", 9)
	s2_tag.add_theme_color_override(&"font_color", Color(0.65, 0.80, 0.90))
	s2_v.add_child(s2_tag)

	var item2_lbl: Label = Label.new()
	item2_lbl.text = "EMPTY"
	item2_lbl.add_theme_font_size_override(&"font_size", 11)
	item2_lbl.add_theme_color_override(&"font_color", Color(0.55, 0.68, 0.76))
	s2_v.add_child(item2_lbl)

	var active_boost_lbl: Label = Label.new()
	active_boost_lbl.text = ""
	active_boost_lbl.add_theme_font_size_override(&"font_size", 12)
	active_boost_lbl.add_theme_color_override(&"font_color", Color(0.30, 0.96, 0.65))
	bl_v.add_child(active_boost_lbl)

	# Bottom-right: Speed + Boost/Stamina Bar + Balance/Tilt Bar
	var br_panel: PanelContainer = PanelContainer.new()
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -270
	br_panel.offset_right = -16
	br_panel.offset_top = -142
	br_panel.offset_bottom = -14
	br_panel.add_theme_stylebox_override(&"panel", _hud_box_style())
	root.add_child(br_panel)
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and tag == "P1":
		br_panel.offset_left -= SPLIT_MINIMAP_SHIFT
		br_panel.offset_right -= SPLIT_MINIMAP_SHIFT

	var br_v: VBoxContainer = VBoxContainer.new()
	br_v.add_theme_constant_override(&"separation", 4)
	br_panel.add_child(br_v)

	var speed_lbl: Label = Label.new()
	speed_lbl.text = "0 km/h  (0.0 m/s)"
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_lbl.add_theme_font_size_override(&"font_size", 22)
	speed_lbl.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0))
	br_v.add_child(speed_lbl)

	var stamina_lbl: Label = Label.new()
	stamina_lbl.text = "Energy  100%"
	stamina_lbl.add_theme_font_size_override(&"font_size", 12)
	stamina_lbl.add_theme_color_override(&"font_color", Color(0.45, 0.95, 1.0))
	br_v.add_child(stamina_lbl)

	var s_pair: Array = _make_bar(Color(0.15, 0.86, 1.0, 1.0), 14)
	br_v.add_child(s_pair[0])

	var tilt_lbl: Label = Label.new()
	tilt_lbl.text = "Balance / Tilt"
	tilt_lbl.add_theme_font_size_override(&"font_size", 12)
	tilt_lbl.add_theme_color_override(&"font_color", Color(0.78, 0.92, 0.98))
	br_v.add_child(tilt_lbl)

	var t_pair: Array = _make_bar(Color(0.20, 0.85, 0.45, 1.0), 12)
	br_v.add_child(t_pair[0])

	# Centre-top: Airborne Trick Prompt / Clean or Skew Landing / Mine / Upset Popup
	var action_panel: PanelContainer = PanelContainer.new()
	action_panel.anchor_left = 0.22
	action_panel.anchor_right = 0.78
	action_panel.anchor_top = 0.12
	action_panel.anchor_bottom = 0.21
	action_panel.visible = false
	action_panel.add_theme_stylebox_override(&"panel", _hud_box_style(Color(0.06, 0.20, 0.32, 0.88)))
	root.add_child(action_panel)

	var action_lbl: Label = Label.new()
	action_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_lbl.add_theme_font_size_override(&"font_size", 18)
	action_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.40))
	action_panel.add_child(action_lbl)

	# Centre-lower: Hooked / Anchored Hold-to-Remove Banner + Progress Bar
	var haz_panel: PanelContainer = PanelContainer.new()
	haz_panel.anchor_left = 0.22
	haz_panel.anchor_right = 0.78
	haz_panel.anchor_top = 0.68
	haz_panel.anchor_bottom = 0.82
	haz_panel.visible = false
	haz_panel.add_theme_stylebox_override(&"panel", _hud_box_style(Color(0.55, 0.14, 0.08, 0.90)))
	root.add_child(haz_panel)

	var haz_v: VBoxContainer = VBoxContainer.new()
	haz_v.add_theme_constant_override(&"separation", 6)
	haz_panel.add_child(haz_v)

	var haz_lbl: Label = Label.new()
	haz_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	haz_lbl.add_theme_font_size_override(&"font_size", 17)
	haz_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.82))
	haz_v.add_child(haz_lbl)

	var h_pair: Array = _make_bar(Color(1.0, 0.82, 0.15, 1.0), 16)
	haz_v.add_child(h_pair[0])

	# v0.3.0: Blue translucent underwater dive tint (strongest in Pilot POV!)
	var uw_tint: ColorRect = ColorRect.new()
	uw_tint.name = "UnderwaterTint"
	uw_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	uw_tint.color = Color(0.04, 0.42, 0.62, 0.36)
	uw_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uw_tint.visible = false
	root.add_child(uw_tint)
	root.move_child(uw_tint, 0)

	# v0.3.3: Soaking-wet Water Cannon blinding splash overlay (obscures view with dripping water!)
	var wb_root: Control = Control.new()
	wb_root.name = "WaterBlindOverlay"
	wb_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	wb_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wb_root.visible = false
	var wb_wash: ColorRect = ColorRect.new()
	wb_wash.name = "Wash"
	wb_wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	wb_wash.color = Color(0.54, 0.88, 0.98, 0.78)
	wb_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wb_root.add_child(wb_wash)
	for di: int in range(12):
		var drop: ColorRect = ColorRect.new()
		drop.name = "Drop_%d" % di
		drop.color = Color(0.90, 0.98, 1.0, 0.84 if (di % 2 == 0) else 0.70)
		drop.anchor_left = fmod(float(di) * 0.083 + 0.03, 0.92)
		drop.anchor_right = drop.anchor_left + (0.075 if (di % 3 == 0) else 0.052)
		drop.anchor_top = fmod(float(di) * 0.17, 0.55)
		drop.anchor_bottom = drop.anchor_top + (0.34 if (di % 2 == 0) else 0.24)
		drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wb_root.add_child(drop)
	var wb_lbl: Label = Label.new()
	wb_lbl.text = "SOAKED! CAN'T SEE!"
	wb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wb_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wb_lbl.set_anchors_preset(Control.PRESET_CENTER)
	wb_lbl.offset_left = -260; wb_lbl.offset_right = 260
	wb_lbl.offset_top = -36; wb_lbl.offset_bottom = 36
	wb_lbl.add_theme_font_size_override(&"font_size", 38)
	wb_lbl.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0))
	wb_lbl.add_theme_color_override(&"font_outline_color", Color(0.02, 0.24, 0.42))
	wb_lbl.add_theme_constant_override(&"outline_size", 8)
	wb_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wb_root.add_child(wb_lbl)
	root.add_child(wb_root)

	# v0.3.0: Crisp UNDERWATER (1.4s) HUD badge
	var dive_panel: PanelContainer = PanelContainer.new()
	dive_panel.anchor_left = 0.34
	dive_panel.anchor_right = 0.66
	dive_panel.anchor_top = 0.14
	dive_panel.anchor_bottom = 0.23
	dive_panel.visible = false
	dive_panel.add_theme_stylebox_override(&"panel", _hud_box_style(Color(0.04, 0.34, 0.54, 0.90)))
	root.add_child(dive_panel)

	var dive_lbl: Label = Label.new()
	dive_lbl.text = "UNDERWATER (1.0s)"
	dive_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dive_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dive_lbl.add_theme_font_size_override(&"font_size", 20)
	dive_lbl.add_theme_color_override(&"font_color", Color(0.65, 0.97, 1.0))
	dive_panel.add_child(dive_lbl)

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
		"bl_panel": bl_panel,
		"br_panel": br_panel,
		"speed": speed_lbl,
		"stamina_lbl": stamina_lbl,
		"stamina_bar": s_pair[0],
		"stamina_fill": s_pair[1],
		"tilt_bar": t_pair[0],
		"tilt_fill": t_pair[1],
		"item_lbl": item_lbl,
		"item2_lbl": item2_lbl,
		"slot1_panel": slot1_panel,
		"slot1_style": slot1_style,
		"slot1_icon": slot1_icon,
		"slot2_panel": slot2_panel,
		"slot2_style": slot2_style,
		"slot2_icon": slot2_icon,
		"active_boost_lbl": active_boost_lbl,
		"action_panel": action_panel,
		"action_lbl": action_lbl,
		"haz_panel": haz_panel,
		"haz_lbl": haz_lbl,
		"haz_bar": h_pair[0],
		"cap_panel": cap_panel,
		"cap_lbl": cap_lbl,
		"uw_tint": uw_tint,
		"water_blind": wb_root,
		"dive_panel": dive_panel,
		"dive_lbl": dive_lbl,
		"clear_key": clear_key,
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

func _pk(key: Key) -> bool:
	return Input.is_physical_key_pressed(key)

## Gamepad assignment. Solo/LAN: first pad drives the local player.
## Split-screen: 2+ pads -> pad 0 = P1, pad 1 = P2; exactly 1 pad -> P2 uses it, P1 uses keyboard.
func _joy_for_player(player: int) -> int:
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		if pads.size() == 1:
			return pads[0] if player == 2 else -1
		return pads[0] if player == 1 else pads[1]
	return pads[0] if player == 1 else -1

static func _deadzone(v: float, dz: float = 0.22) -> float:
	if absf(v) < dz:
		return 0.0
	return signf(v) * clampf((absf(v) - dz) / (1.0 - dz), 0.0, 1.0)

## Reads a gamepad into [throttle, steer, lean, boost, drift, hop, item, clear].
func _read_joy(dev: int) -> Array:
	if dev < 0:
		return [0.0, 0.0, 0.0, false, false, false, false, false, false]
	# Push stick UP (axis -1) = forward; Down (axis +1) = brake / reverse.
	var thr: float = -_deadzone(Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
	var steer: float = _deadzone(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X))
	var lean: float = (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER) else 0.0) 			- (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER) else 0.0)
	var boost: bool = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > 0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_X)
	var drift: bool = Input.is_joy_button_pressed(dev, JOY_BUTTON_B)
	var hop: bool = Input.is_joy_button_pressed(dev, JOY_BUTTON_A)
	var item: bool = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) > 0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_Y)
	var clear: bool = Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_STICK)
	# v0.4.1: Backflip on R3 (right stick click); A stays hop / dive only.
	var flip: bool = Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_STICK)
	return [thr, steer, lean, boost, drift, hop, item, clear, flip]

static func _merge_axis(kb: float, joy: float) -> float:
	return kb if absf(kb) >= absf(joy) else joy

func _sample_p1_input(tick: int) -> VesselInput:
	if autopilot_p1:
		var st: VesselState = _get_active_states().get(1, null)
		if st != null:
			var ai_in: VesselInput = _compute_ai_input(st, tick, 0.0, 0.92)
			_p1_circle.set_pointer_direct(Vector2(ai_in.steer, ai_in.throttle))
			return ai_in
		return VesselInput.create(tick, 0.66, 0.0, 0.0, false)

	var split: bool = play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	var kb_up: bool
	var kb_down: bool
	var kb_left: bool
	var kb_right: bool
	var ln: float
	var drf: bool
	var hop_now: bool
	var item_now: bool
	var clr: bool
	var flip_now: bool = false
	if split:
		kb_up = _pk(KEY_W)
		kb_down = _pk(KEY_S)
		kb_left = _pk(KEY_A)
		kb_right = _pk(KEY_D)
		ln = (1.0 if _pk(KEY_E) else 0.0) - (1.0 if _pk(KEY_Q) else 0.0)
		drf = _lshift_held
		hop_now = _pk(KEY_SPACE)
		item_now = _pk(KEY_TAB) or _pk(KEY_X)
		clr = _pk(KEY_R)
		flip_now = _pk(KEY_B)
	else:
		kb_up = Input.is_action_pressed(&"throttle")
		kb_down = Input.is_action_pressed(&"brake")
		kb_left = Input.is_action_pressed(&"steer_left")
		kb_right = Input.is_action_pressed(&"steer_right")
		ln = Input.get_axis(&"lean_left", &"lean_right")
		drf = Input.is_action_pressed(&"drift")
		hop_now = false
		item_now = false
		clr = Input.is_action_pressed(&"clear_hazard") if InputMap.has_action(&"clear_hazard") else false

	# v0.5.1 Keyboard: momentary full steering while held; discrete throttle levels (-3..+3).
	_p1_circle.step_keys(kb_up, kb_down, kb_left, kb_right, GameConfig.TICK_DT)

	# Gamepad left stick: decoupled axes (diagonal can give full throttle + full steering).
	var j: Array = _read_joy(_joy_for_player(1))
	var joy_vec: Vector2 = Vector2(float(j[1]), float(j[0]))
	if joy_vec.length() > 0.02:
		_p1_circle.set_stick(joy_vec)
		_p1_joy_was_active = true
	elif _p1_joy_was_active:
		# Stick released: throttle returns to centre (0); steering follows the keys.
		_p1_circle.set_throttle_level(0)
		_p1_circle.pointer.x = (1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0)
		_p1_circle.display_pointer = _p1_circle.pointer
		_p1_joy_was_active = false
	ln = _merge_axis(ln, float(j[2]))
	drf = drf or bool(j[4])
	clr = clr or bool(j[7])

	var hop_edge: bool
	var item_edge: bool
	if split:
		hop_edge = hop_now and not _p1_hop_prev
		_p1_hop_prev = hop_now
		item_edge = item_now and not _p1_item_prev
		_p1_item_prev = item_now
	else:
		hop_edge = Input.is_action_just_pressed(&"hop")
		item_edge = Input.is_action_just_pressed(&"use_item")
	var jh: bool = bool(j[5])
	hop_edge = hop_edge or (jh and not _p1_joy_hop_prev)
	_p1_joy_hop_prev = jh
	var ji: bool = bool(j[6])
	item_edge = item_edge or (ji and not _p1_joy_item_prev)
	_p1_joy_item_prev = ji
	var p1_hop_held: bool = (hop_now if split else Input.is_action_pressed(&"hop")) or jh
	var flip_edge: bool
	if split:
		flip_edge = flip_now and not _p1_flip_prev
		_p1_flip_prev = flip_now
	else:
		flip_edge = InputMap.has_action(&"backflip") and Input.is_action_just_pressed(&"backflip")
	var jf: bool = bool(j[8])
	flip_edge = flip_edge or (jf and not _p1_joy_flip_prev)
	_p1_joy_flip_prev = jf

	# v0.5.0 Mobile touch circle controller: follows thumb while held, returns to centre on release.
	var thr: float = _p1_circle.pointer.y
	var str_v: float = _p1_circle.pointer.x
	if touch_controls != null and touch_controls.is_active():
		if touch_controls.is_stick_touched():
			var tv: Vector2 = touch_controls.get_stick_control_vector()
			_p1_circle.set_stick(tv)
			_p1_touch_was_active = true
			thr = _p1_circle.pointer.y
			str_v = _p1_circle.pointer.x
		elif _p1_touch_was_active:
			# Touch released: throttle returns to centre (0); steering follows the keys.
			_p1_circle.set_throttle_level(0)
			_p1_circle.pointer.x = (1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0)
			_p1_circle.display_pointer = _p1_circle.pointer
			_p1_touch_was_active = false
			thr = 0.0
			str_v = _p1_circle.pointer.x
		if touch_controls.is_unhook_held():
			clr = true
			thr = 0.0
			str_v = 0.0
		drf = drf or touch_controls.is_trick_held()
		hop_edge = touch_controls.consume_jump_edge() or hop_edge
		item_edge = touch_controls.consume_item_edge() or item_edge
		p1_hop_held = p1_hop_held or touch_controls.is_jump_held()
		flip_edge = touch_controls.consume_flip_edge() or flip_edge
	return VesselInput.create(tick, thr, str_v, ln, false, drf, hop_edge, item_edge, clr, p1_hop_held, flip_edge)

func _sample_p2_input(tick: int) -> VesselInput:
	# Arrow keys OR I/J/K/L drive P2's Circle Controller in split-screen.
	var kb_up: bool = _pk(KEY_UP) or _pk(KEY_I)
	var kb_down: bool = _pk(KEY_DOWN) or _pk(KEY_K)
	var kb_left: bool = _pk(KEY_LEFT) or _pk(KEY_J)
	var kb_right: bool = _pk(KEY_RIGHT) or _pk(KEY_L)
	var ln: float = (1.0 if _pk(KEY_APOSTROPHE) else 0.0) - (1.0 if _pk(KEY_COMMA) else 0.0)
	var drf: bool = _rshift_held
	var hop_now: bool = _pk(KEY_PERIOD)
	var item_now: bool = _pk(KEY_SLASH)
	var clr: bool = _pk(KEY_BACKSPACE)
	var flip_now2: bool = _pk(KEY_SEMICOLON)

	_p2_circle.step_keys(kb_up, kb_down, kb_left, kb_right, GameConfig.TICK_DT)

	var j: Array = _read_joy(_joy_for_player(2))
	var joy_vec: Vector2 = Vector2(float(j[1]), float(j[0]))
	if joy_vec.length() > 0.02:
		_p2_circle.set_stick(joy_vec)
		_p2_joy_was_active = true
	elif _p2_joy_was_active:
		_p2_circle.set_throttle_level(0)
		_p2_circle.pointer.x = (1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0)
		_p2_circle.display_pointer = _p2_circle.pointer
		_p2_joy_was_active = false
	ln = _merge_axis(ln, float(j[2]))
	drf = drf or bool(j[4])
	clr = clr or bool(j[7])

	var hop_edge: bool = hop_now and not _p2_hop_prev
	_p2_hop_prev = hop_now
	var item_edge: bool = item_now and not _p2_item_prev
	_p2_item_prev = item_now
	var jh: bool = bool(j[5])
	hop_edge = hop_edge or (jh and not _p2_joy_hop_prev)
	_p2_joy_hop_prev = jh
	var ji: bool = bool(j[6])
	item_edge = item_edge or (ji and not _p2_joy_item_prev)
	_p2_joy_item_prev = ji
	var p2_hop_held: bool = hop_now or jh
	var flip_edge2: bool = flip_now2 and not _p2_flip_prev
	_p2_flip_prev = flip_now2
	var jf2: bool = bool(j[8])
	flip_edge2 = flip_edge2 or (jf2 and not _p2_joy_flip_prev)
	_p2_joy_flip_prev = jf2
	return VesselInput.create(tick, _p2_circle.pointer.y, _p2_circle.pointer.x, ln, false, drf, hop_edge, item_edge, clr, p2_hop_held, flip_edge2)

func _compute_ai_input(st: VesselState, tick: int, lane_bias: float, pace: float) -> VesselInput:
	# If hooked or anchored, AI stops paddling and holds Clear to remove it!
	if st.hooked_by_peer > 0 or st.anchored:
		return VesselInput.create(tick, 0.0, 0.0, 0.0, false, false, false, false, true)

	var look_s: float = clampf(st.progress_s + 26.0, 0.0, river.get_length())
	# v0.5.0: Seek the strongest downstream current lane ahead (outer bends, fast chutes, downstream whirlpool rims).
	var best_lat: float = lane_bias
	var best_score: float = -1e9
	var has_wp: bool = river.has_method(&"sample_whirlpool_zone")
	for cand_lat: float in [-0.68, -0.34, 0.0, 0.34, 0.68]:
		var cpos: Vector3 = river.call(&"point_at", look_s, cand_lat)
		var crs: RiverSample = river.sample_at_near_s(cpos, look_s, tick)
		var dn_flow: float = crs.flow_velocity.dot(crs.tangent)
		var score: float = dn_flow - absf(cand_lat - lane_bias) * 0.45 - crs.shallow_factor * 4.0
		if has_wp:
			var wpz: Dictionary = river.call(&"sample_whirlpool_zone", cpos)
			if str(wpz.get("zone", "none")) == "core":
				score -= 18.0
		if score > best_score:
			best_score = score
			best_lat = cand_lat
	var target_lat: float = best_lat

	# Dodge nearby floating river mines ahead!
	for mine: Dictionary in river.get_river_mines():
		var ms: float = float(mine["s"])
		if ms > st.progress_s and ms - st.progress_s < 24.0:
			var mlat: float = float(mine["lat"])
			if absf(mlat - target_lat) < 0.25:
				target_lat = clampf(mlat + (0.35 if mlat <= 0.0 else -0.35), -0.65, 0.65)
	# Steer cleanly through bridge arches (avoid hitting solid bridge piers!)
	if river.has_method(&"get_bridge_piers"):
		for pier: Dictionary in river.call(&"get_bridge_piers"):
			var ps: float = float(pier["s"])
			if ps > st.progress_s - 4.0 and ps - st.progress_s < 34.0:
				var plat: float = float(pier["lat"])
				if absf(plat - target_lat) < 0.24:
					target_lat = 0.0 if absf(plat) > 0.30 else clampf(plat + (0.32 if plat <= 0.0 else -0.32), -0.60, 0.60)
				break

	# v0.5.5: Dodge mid-stream boulders, steer around fallen pine trees, avoid trapping eddies
	if river.has_method(&"get_river_boulders"):
		for b: Dictionary in river.call(&"get_river_boulders"):
			var bs: float = float(b["s"])
			if bs > st.progress_s - 2.0 and bs < st.progress_s + 30.0:
				var blat: float = float(b["lat"])
				if absf(target_lat - blat) < 0.36:
					target_lat = clampf(blat + (0.48 if blat < 0.0 else -0.48), -0.74, 0.74)
					break
	if river.has_method(&"get_fallen_trees"):
		for ft: Dictionary in river.call(&"get_fallen_trees"):
			var ts: float = float(ft["s"])
			if ts > st.progress_s - 3.0 and ts < st.progress_s + 46.0:
				target_lat = float(ft["gap_lat"])
				break
	if river.has_method(&"sample_eddy_zone"):
		var cand_ed: Dictionary = river.call(&"sample_eddy_zone", river.call(&"point_at", look_s, target_lat))
		if bool(cand_ed.get("in_eddy", false)):
			target_lat = clampf(-signf(target_lat) * 0.22 if absf(target_lat) > 0.1 else 0.0, -0.5, 0.5)

	var target: Vector3 = river.call(&"point_at", look_s, target_lat)
	var to_t: Vector3 = target - st.position
	to_t.y = 0.0
	var desired_yaw: float = atan2(-to_t.x, -to_t.z)
	var yaw_err: float = wrapf(desired_yaw - st.yaw, -PI, PI)
	var steer: float = clampf(-yaw_err * 1.35, -0.85, 0.85)
	var lean: float = clampf(-st.roll * 1.8, -1.0, 1.0)
	var use_item: bool = st.held_item != VesselState.ITEM_NONE and (tick % 30 == 0)

	# v0.5.0 Energy management: burst across calm water to catch the next strong current,
	# and ease back to sustainable 1/3 cruise while riding strong current or recovering energy.
	var local_rs: RiverSample = river.sample_at_near_s(st.position, st.progress_s, tick)
	var local_dn: float = local_rs.flow_velocity.dot(local_rs.tangent)
	var ai_effort: float
	# v0.5.5: Detect if trapped in an eddy or approaching/inside a standing wave
	var in_eddy: bool = false
	if river.has_method(&"sample_eddy_zone"):
		var cur_ed: Dictionary = river.call(&"sample_eddy_zone", st.position)
		if bool(cur_ed.get("in_eddy", false)):
			in_eddy = true
			var esc_dir: Vector3 = cur_ed.get("escape_dir", local_rs.tangent)
			var esc_yaw: float = atan2(-esc_dir.x, -esc_dir.z)
			yaw_err = wrapf(esc_yaw - st.yaw, -PI, PI)
			steer = clampf(-yaw_err * 1.65, -1.0, 1.0)

	var near_wave: bool = false
	if river.has_method(&"get_standing_waves"):
		for sw: Dictionary in river.call(&"get_standing_waves"):
			var sw_s: float = float(sw["s"])
			if sw_s >= st.progress_s - 6.0 and sw_s <= st.progress_s + 34.0:
				near_wave = true
				break

	# v0.5.1 / v0.5.5: once exhausted, the 1/3 cap lasts until energy is back to 100%, so cruise until then.
	if st.exhausted:
		ai_effort = VesselSimulation.EFFORT_SUSTAIN
	elif (near_wave or in_eddy) and st.stamina > 12.0:
		ai_effort = 0.98
	elif st.stamina < 32.0:
		ai_effort = VesselSimulation.EFFORT_SUSTAIN
	elif local_dn < 4.2 and st.stamina > 52.0 and absf(yaw_err) < 0.35:
		ai_effort = clampf(pace, 0.82, 0.98)
	elif local_dn >= 5.8 and st.stamina < 85.0:
		ai_effort = VesselSimulation.EFFORT_SUSTAIN
	else:
		ai_effort = clampf(pace * 0.68, VesselSimulation.EFFORT_SUSTAIN, 0.72)

	if st.water_blind_timer > 0.0:
		steer = clampf(steer + sin(float(tick) * 0.25 + float(st.peer_id)) * 0.75, -0.85, 0.85)
		ai_effort = minf(ai_effort, 0.55)

	# v0.5.1: steering costs no energy and never reduces throttle, so AI throttle = chosen effort.
	var thr: float = ai_effort
	return VesselInput.create(tick, thr, steer, lean, false, false, false, use_item, false)

# ==============================================================================
# 60 Hz Simulation Step
# ==============================================================================

func _physics_process(_delta: float) -> void:
	step_simulation_tick()

func step_simulation_tick() -> void:
	if not race_built:
		return
	_bump_sfx_cd = maxf(_bump_sfx_cd - GameConfig.TICK_DT, 0.0)
	if _upset_popup_timer > 0.0:
		_upset_popup_timer = maxf(_upset_popup_timer - GameConfig.TICK_DT, 0.0)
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
	var tick_inputs: Dictionary = {}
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
		tick_inputs[id] = inp
		var nxt: VesselState = VesselSimulation.step(st, inp, v_stats, river, wakes, course, GameConfig.TICK_DT)
		states[id] = nxt
		wakes.record(nxt, v_stats)

	# 2. Power-up buoys, 2-slot activations, 5-shot Cannon, Whale & Shark homing, and mine cooldowns
	PowerUpResolver.step_world(states, tick_inputs, stats_map, river, buoy_cooldowns, mine_cooldowns, GameConfig.TICK_DT, powerup_entities)
	_handle_powerup_events(1)
	_step_traffic(states, stats_map, sim_tick, 1)

	# 3. Resolve pairwise stochastic boat-to-boat bumps
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			var a_id: int = ids[i]
			var b_id: int = ids[j]
			# v0.3.8: only resolve (and sound) pairs whose hulls actually touch, same guard as
			# RaceNetSession._resolve_bumps(). Without it every pair "bumped" on every tick, so the
			# BOING + splash played about 60 times a second and drowned the brook in loud noise.
			if not BumpResolver.are_touching(states[a_id], stats_map[a_id], states[b_id], stats_map[b_id]):
				continue
			var evs: Array[BumpEvent] = BumpResolver.resolve(states[a_id], stats_map[a_id], states[b_id], stats_map[b_id], sim_tick + 1)
			var local_bump_played: bool = false
			for ev: BumpEvent in evs:
				if states.has(ev.peer_id):
					BumpResolver.apply(states[ev.peer_id], ev)
					if ev.is_upset:
						_upset_popup_timer = 1.8
						_upset_popup_text = "UPSET BUMP!"
					if sfx_manager != null and not local_bump_played and _bump_sfx_cd <= 0.0 and ev.impulse.length() >= BUMP_SFX_MIN_IMPULSE and (ev.peer_id == 1 or ev.other_peer_id == 1):
						var heavy: bool = ev.is_upset or ev.impulse.length() > 4.5
						sfx_manager.play("boat_ram" if heavy else "boat_bump", 1.58 if heavy else 1.38)
						sfx_manager.play("splash_medium" if heavy else "splash_small", 1.15 if heavy else 0.92, true)
						local_bump_played = true
						_bump_sfx_cd = BUMP_SFX_COOLDOWN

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
		_finish_summary_label.text = "Position: %s of %d\nTotal Time: %s\nSection 1 Split: %s   •   Section 2 Split: %s" % [
			_ordinal(rank), active.size(), _fmt_time(p1.finish_time), s1_str, s2_str
		]
		_finish_overlay.visible = true

# ==============================================================================
# Frame Update: Visuals, Hook Ropes, Props, Cameras, HUD
# ==============================================================================

func _process(delta: float) -> void:
	_sync_visuals_and_cameras(clampf(delta * 9.0, 0.0, 1.0))
	_update_hud()
	_update_view_and_bore_overlays()
	_update_threat_banners()
	_update_touch_controls()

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

	if river_mesh != null and river_mesh.has_method(&"update_props"):
		river_mesh.call(&"update_props", race_elapsed, buoy_cooldowns, mine_cooldowns)
	_sync_hook_ropes(active)
	_sync_powerup_entities()
	_sync_traffic()

	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	_poll_camera_toggles(cam_lerp)
	if _cam_p1 != null and active.has(p1_id):
		_cam_roll_p1 = lerpf(_cam_roll_p1, (active[p1_id] as VesselState).roll, clampf(cam_lerp * 0.45, 0.0, 1.0))
		_update_view_camera(_cam_p1, active[p1_id], cam_lerp, cam_mode_p1, p1_id, _cam_roll_p1)
	if _cam_p2 != null and active.has(2):
		_cam_roll_p2 = lerpf(_cam_roll_p2, (active[2] as VesselState).roll, clampf(cam_lerp * 0.45, 0.0, 1.0))
		_update_view_camera(_cam_p2, active[2], cam_lerp, cam_mode_p2, 2, _cam_roll_p2)
	if river_mesh != null and river_mesh.has_method(&"update_tidal_bore"):
		river_mesh.call(&"update_tidal_bore", sim_tick, race_elapsed)
	_update_minimap(active, p1_id)
	_update_sfx(get_process_delta_time(), active, p1_id)

## v0.4.1: returns "SHARK" / "WHALE" if that creature is homing on pid, still closing in, and is
## within THREAT_WARN_RANGE_M (~2 s before impact); "" otherwise (passed, dodged, hit, far away).
func _incoming_creature_threat(pid: int, st: VesselState) -> String:
	if st.capsized or st.finished:
		return ""
	var best_kind: String = ""
	var best_d: float = INF
	for key: String in ["sharks", "whales"]:
		for c_var: Variant in powerup_entities.get(key, []):
			var c: Dictionary = c_var
			if int(c.get("target_peer", 0)) != pid:
				continue
			if (c.get("dodged_peers", {}) as Dictionary).has(pid):
				continue
			var cpos: Vector3 = c.get("pos", Vector3.ZERO)
			var to_player: Vector3 = st.position - cpos
			to_player.y = 0.0
			var dist: float = to_player.length()
			if dist > THREAT_WARN_RANGE_M or dist < 0.01:
				continue
			var cdir: Vector3 = c.get("dir", Vector3.ZERO)
			cdir.y = 0.0
			# Closing in: the creature's heading points toward the player (hide once it has passed).
			if cdir.length() > 0.01 and cdir.normalized().dot(to_player / dist) < 0.15:
				continue
			if dist < best_d:
				best_d = dist
				best_kind = "SHARK" if key == "sharks" else "WHALE"
	return best_kind

func _incoming_creature_warning(pid: int, st: VesselState) -> String:
	return _incoming_creature_threat(pid, st)

func _handle_powerup_events(local_id: int) -> void:
	var evs: Array = powerup_entities.get("events", [])
	if evs.is_empty():
		return
	for ev_var: Variant in evs:
		var ev: Dictionary = ev_var
		var kind: String = str(ev.get("kind", ""))
		var pid: int = int(ev.get("peer_id", 0))
		var tid: int = int(ev.get("target_peer", 0))
		var involves_local: bool = (pid == local_id) or (tid == local_id)
		if kind == "cannon_fire":
			if visuals.has(pid):
				(visuals[pid] as VesselVisual).trigger_cannon_flash()
			if sfx_manager != null and involves_local:
				sfx_manager.play("mine_explode", 0.72, true)
		elif kind == "cannon_hit" or kind == "whale_hit" or kind == "shark_hit":
			if visuals.has(tid):
				(visuals[tid] as VesselVisual).trigger_splash(1.85)
			if sfx_manager != null and involves_local:
				sfx_manager.play("splash_big", 1.35, true)
		elif kind == "whale_spawn" or kind == "shark_spawn":
			if sfx_manager != null and involves_local:
				sfx_manager.play("splash_big", 1.10, true)
		elif kind == "whale_dodge" or kind == "shark_dodge" or kind == "cannon_dodge":
			if sfx_manager != null and tid == local_id:
				sfx_manager.play("dive_dodge", 0.92, false)
		elif kind == "motor_start":
			if sfx_manager != null and pid == local_id:
				sfx_manager.play("boost_whoosh", 0.95, true)
		elif kind == "drink_start":
			if sfx_manager != null and pid == local_id:
				sfx_manager.play("boost_whoosh", 0.70, true)

## v0.4.1: deterministic Thames traffic collision step (sculls & narrowboats), with local SFX.
func _step_traffic(active: Dictionary, smap: Dictionary, tick: int, local_id: int) -> void:
	if traffic == null:
		return
	traffic.step(active, smap, river, tick, GameConfig.TICK_DT)
	_traffic_sfx_cd = maxf(_traffic_sfx_cd - GameConfig.TICK_DT, 0.0)
	for ev_var: Variant in traffic.events:
		var ev: Dictionary = ev_var
		var pid: int = int(ev.get("peer_id", 0))
		if visuals.has(pid):
			(visuals[pid] as VesselVisual).trigger_splash(1.2)
		var heard: bool = pid == local_id or (play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and pid == 2)
		if sfx_manager == null or not heard or _traffic_sfx_cd > 0.0:
			continue
		var kind: String = str(ev.get("kind", ""))
		if kind == "rower_capsize":
			sfx_manager.play("boat_ram", 1.4, true)
			sfx_manager.play("splash_big", 1.2, true)
		elif kind == "rower_bump":
			sfx_manager.play("boat_bump", 1.25, true)
			sfx_manager.play("splash_medium", 1.0, true)
		elif kind == "narrowboat_headon":
			sfx_manager.play("boat_ram", 1.15, false, 0.72)
			sfx_manager.play("splash_medium", 1.1, true)
		else:
			sfx_manager.play("boat_bump", 1.05, false, 0.70)
			sfx_manager.play("splash_small", 0.95, true)
		_traffic_sfx_cd = 0.45

func _setup_traffic() -> void:
	if river == null or not ThamesTraffic.is_thames(river):
		return
	traffic = ThamesTraffic.new()
	var idx: int = 0
	for pose: Dictionary in ThamesTraffic.poses_at_tick(river, 0):
		var node: Node3D
		if int(pose["kind"]) == ThamesTraffic.KIND_ROWER:
			node = ThamesTrafficVisuals.build_scull(idx % 2)
		else:
			node = ThamesTrafficVisuals.build_narrowboat(int(pose.get("colorway", 0)))
		node.name = "Traffic_%d" % int(pose["id"])
		add_child(node)
		_traffic_nodes[int(pose["id"])] = node
		idx += 1
	_sync_traffic()

func _sync_traffic() -> void:
	if traffic == null:
		return
	for pose: Dictionary in ThamesTraffic.poses_at_tick(river, sim_tick):
		var node: Node3D = _traffic_nodes.get(int(pose["id"]), null)
		if node == null:
			continue
		var vis: float = float(pose.get("visibility", 1.0))
		node.visible = vis > 0.02
		var p: Vector3 = pose["pos"]
		var oid: int = int(pose["id"])
		if int(pose["kind"]) == ThamesTraffic.KIND_ROWER:
			var ph: float = race_elapsed * ThamesTrafficVisuals.STROKE_RATE_HZ * TAU + float(oid)
			# Scull surge: the shell accelerates during the drive and glides on the recovery.
			node.position = Vector3(p.x, p.y + 0.02 + sin(ph) * 0.015, p.z)
			node.rotation = Vector3(sin(ph) * 0.012, float(pose["yaw"]), sin(ph * 0.5) * 0.015)
			ThamesTrafficVisuals.animate_scull(node, race_elapsed, float(oid) * 0.23)
		else:
			node.position = Vector3(p.x, p.y + sin(race_elapsed * 1.3 + float(oid)) * 0.025, p.z)
			node.rotation = Vector3(0.0, float(pose["yaw"]), sin(race_elapsed * 0.9 + float(oid)) * 0.012)
			ThamesTrafficVisuals.animate_narrowboat(node, race_elapsed, float(oid))
		if vis < 0.999:
			node.scale = Vector3.ONE * lerpf(0.85, 1.0, vis)

func _sync_powerup_entities() -> void:
	# 1. Cannonballs
	var live_balls: Dictionary = {}
	for b_var: Variant in powerup_entities.get("cannonballs", []):
		var b: Dictionary = b_var
		var eid: int = int(b["id"])
		live_balls[eid] = true
		var node: Node3D = _cannonball_nodes.get(eid, null)
		if node == null:
			node = PowerUpVisuals.build_cannonball()
			add_child(node)
			_cannonball_nodes[eid] = node
		var dir_b: Vector3 = b["dir"]
		node.position = b["pos"]
		node.rotation = Vector3(0.0, atan2(-dir_b.x, -dir_b.z), 0.0)
	for old_b: Variant in _cannonball_nodes.keys():
		if not live_balls.has(old_b):
			(_cannonball_nodes[old_b] as Node3D).queue_free()
			_cannonball_nodes.erase(old_b)

	# 2. Humpback Whales
	var live_whales: Dictionary = {}
	for w_var: Variant in powerup_entities.get("whales", []):
		var w: Dictionary = w_var
		var wid: int = int(w["id"])
		live_whales[wid] = true
		var wnode: Node3D = _whale_nodes.get(wid, null)
		if wnode == null:
			wnode = PowerUpVisuals.build_humpback_whale()
			add_child(wnode)
			_whale_nodes[wid] = wnode
		var wpos: Vector3 = w["pos"]
		var bob: float = sin(race_elapsed * 4.8 + float(wid)) * 0.24
		wnode.position = Vector3(wpos.x, wpos.y + bob, wpos.z)
		wnode.rotation = Vector3(sin(race_elapsed * 4.8 + float(wid)) * 0.10, float(w.get("yaw", 0.0)), 0.0)
		PowerUpVisuals.animate_whale(wnode, race_elapsed + float(wid))
	for old_w: Variant in _whale_nodes.keys():
		if not live_whales.has(old_w):
			(_whale_nodes[old_w] as Node3D).queue_free()
			_whale_nodes.erase(old_w)

	# 3. Great White Sharks
	var live_sharks: Dictionary = {}
	for sh_var: Variant in powerup_entities.get("sharks", []):
		var sh: Dictionary = sh_var
		var sid: int = int(sh["id"])
		live_sharks[sid] = true
		var snode: Node3D = _shark_nodes.get(sid, null)
		if snode == null:
			snode = PowerUpVisuals.build_shark()
			add_child(snode)
			_shark_nodes[sid] = snode
		var spos: Vector3 = sh["pos"]
		snode.position = Vector3(spos.x, spos.y + sin(race_elapsed * 9.0 + float(sid)) * 0.08, spos.z)
		snode.rotation = Vector3(0.0, float(sh.get("yaw", 0.0)), sin(race_elapsed * 14.0) * 0.06)
		PowerUpVisuals.animate_shark(snode, race_elapsed + float(sid))
	for old_s: Variant in _shark_nodes.keys():
		if not live_sharks.has(old_s):
			(_shark_nodes[old_s] as Node3D).queue_free()
			_shark_nodes.erase(old_s)

func _sync_hook_ropes(active: Dictionary) -> void:
	var live_hookers: Dictionary = {}
	for pid: int in active.keys():
		var st: VesselState = active[pid]
		if st.hook_target_peer > 0 and active.has(st.hook_target_peer):
			live_hookers[pid] = true
			var target: VesselState = active[st.hook_target_peer]
			var rope: MeshInstance3D = _hook_ropes.get(pid, null)
			if rope == null:
				rope = MeshInstance3D.new()
				rope.name = "HookRope_%d" % pid
				var cyl: CylinderMesh = CylinderMesh.new()
				cyl.top_radius = 0.032
				cyl.bottom_radius = 0.032
				cyl.height = 1.0
				rope.mesh = cyl
				var mat: StandardMaterial3D = StandardMaterial3D.new()
				mat.albedo_color = Color(0.32, 0.36, 0.40)
				mat.metallic = 0.72
				mat.roughness = 0.34
				rope.material_override = mat
				add_child(rope)
				_hook_ropes[pid] = rope
			var p_from: Vector3 = st.position + Vector3(0.0, 0.85, 0.0)
			var p_to: Vector3 = target.position + Vector3(0.0, 0.85, 0.0)
			var diff: Vector3 = p_to - p_from
			var dist: float = maxf(diff.length(), 0.1)
			rope.visible = true
			rope.global_position = (p_from + p_to) * 0.5
			var dir: Vector3 = diff / dist
			var up_v: Vector3 = Vector3.UP
			if absf(dir.dot(up_v)) < 0.99:
				var axis: Vector3 = up_v.cross(dir).normalized()
				var ang: float = acos(clampf(up_v.dot(dir), -1.0, 1.0))
				rope.basis = Basis(axis, ang).scaled(Vector3(1.0, dist, 1.0))
			# v0.2.1: curved metallic grappling hook at the target end of the taut rope.
			var hook: Node3D = _hook_heads.get(pid, null)
			if hook == null:
				hook = _make_grappling_hook()
				hook.name = "GrappleHook_%d" % pid
				add_child(hook)
				_hook_heads[pid] = hook
			hook.visible = true
			var flat_dir: Vector3 = Vector3(dir.x, 0.0, dir.z)
			if flat_dir.length() < 0.01:
				flat_dir = Vector3.FORWARD
			flat_dir = flat_dir.normalized()
			hook.global_position = p_to - flat_dir * 0.55 + Vector3(0.0, 0.25, 0.0)
			# Hook local -Z points along the rope toward the target.
			hook.rotation = Vector3(0.0, atan2(-flat_dir.x, -flat_dir.z), 0.0)
	for old_pid: Variant in _hook_ropes.keys():
		if not live_hookers.has(old_pid):
			var r: MeshInstance3D = _hook_ropes[old_pid]
			r.visible = false
	for old_h: Variant in _hook_heads.keys():
		if not live_hookers.has(old_h):
			(_hook_heads[old_h] as Node3D).visible = false

var _hook_heads: Dictionary = {}   # hooker_peer_id -> Node3D grappling hook mesh

func _make_grappling_hook() -> Node3D:
	# v0.3.2: Realistic brushed steel / dark silver-iron metallic grappling hook (ZERO bright yellow!)
	var root_h: Node3D = Node3D.new()
	var steel: StandardMaterial3D = StandardMaterial3D.new()
	steel.albedo_color = Color(0.56, 0.60, 0.65)
	steel.metallic = 0.85
	steel.roughness = 0.25
	var steel_bright: StandardMaterial3D = StandardMaterial3D.new()
	steel_bright.albedo_color = Color(0.74, 0.78, 0.83)
	steel_bright.metallic = 0.90
	steel_bright.roughness = 0.20
	var iron_collar: StandardMaterial3D = StandardMaterial3D.new()
	iron_collar.albedo_color = Color(0.34, 0.38, 0.42)
	iron_collar.metallic = 0.82
	iron_collar.roughness = 0.32
	# Slim forged steel shank
	var shank: MeshInstance3D = MeshInstance3D.new()
	var sc: CylinderMesh = CylinderMesh.new()
	sc.top_radius = 0.045
	sc.bottom_radius = 0.062
	sc.height = 0.78
	shank.mesh = sc
	shank.material_override = steel
	shank.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	shank.position = Vector3(0.0, 0.0, 0.30)
	root_h.add_child(shank)
	# Forged iron crown collar
	var collar: MeshInstance3D = MeshInstance3D.new()
	var cc: CylinderMesh = CylinderMesh.new()
	cc.top_radius = 0.085; cc.bottom_radius = 0.085; cc.height = 0.14
	collar.mesh = cc
	collar.material_override = iron_collar
	collar.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	collar.position = Vector3(0.0, 0.0, -0.05)
	root_h.add_child(collar)
	# Steel cable eye-ring
	var eye: MeshInstance3D = MeshInstance3D.new()
	var et: TorusMesh = TorusMesh.new()
	et.inner_radius = 0.055
	et.outer_radius = 0.105
	eye.mesh = et
	eye.material_override = steel_bright
	eye.position = Vector3(0.0, 0.0, 0.72)
	eye.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	root_h.add_child(eye)
	# Three sleek, sharp curved steel hook prongs fanning out from the crown
	for k: int in 3:
		var ang_k: float = float(k) * TAU / 3.0 + PI / 2.0
		var radial: Vector3 = Vector3(cos(ang_k), sin(ang_k), 0.0)
		var segs: int = 6
		for i: int in range(segs):
			var a: float = float(i) / float(segs) * PI * 0.95
			var a_n: float = float(i + 1) / float(segs) * PI * 0.95
			var rad: float = 0.34
			var p0: Vector3 = radial * rad * sin(a) + Vector3(0.0, 0.0, -0.08 + rad * (1.0 - cos(a)) * 0.88)
			var p1: Vector3 = radial * rad * sin(a_n) + Vector3(0.0, 0.0, -0.08 + rad * (1.0 - cos(a_n)) * 0.88)
			var seg: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			var tip: float = float(i) / float(segs)
			cm.top_radius = lerpf(0.048, 0.010, tip)
			cm.bottom_radius = lerpf(0.052, 0.016, tip)
			cm.height = maxf(p0.distance_to(p1), 0.02)
			seg.mesh = cm
			seg.material_override = steel if i < segs - 2 else steel_bright
			root_h.add_child(seg)
			var d: Vector3 = (p1 - p0).normalized()
			var y_ax: Vector3 = d
			var x_ax: Vector3 = Vector3.UP.cross(y_ax)
			if x_ax.length() < 0.01:
				x_ax = Vector3.RIGHT
			x_ax = x_ax.normalized()
			var z_ax: Vector3 = x_ax.cross(y_ax).normalized()
			seg.transform = Transform3D(Basis(x_ax, y_ax, z_ax), (p0 + p1) * 0.5)
	root_h.scale = Vector3.ONE * 1.15
	return root_h

## Pure camera pose for a view mode: returns [position, look_target, up_vector].
static func compute_camera_pose(mode: int, st: VesselState, seat_y: float, damped_roll: float) -> Array:
	var fwd: Vector3 = VesselSimulation.forward_of(st.yaw)
	var right: Vector3 = VesselSimulation.right_of(st.yaw)
	match mode:
		RaceLaunchConfig.CameraMode.PILOT_POV:
			var eye_h: float = seat_y + 0.92
			var pitch: float = clampf(st.velocity.y * 0.045, -0.30, 0.30)
			var pos: Vector3 = st.position + Vector3(0.0, eye_h, 0.0) + fwd * 0.10
			var look: Vector3 = pos + fwd * 20.0 + Vector3(0.0, -1.6 + pitch * 20.0, 0.0)
			var roll: float = damped_roll * 0.35
			# v0.3.1 (Greg): Rotate first-person Pilot POV screen through a full 360° barrel roll!
			if st.air_height > 0.05 and st.trick_type == VesselState.TRICK_BARREL_ROLL:
				roll += clampf(st.trick_progress, 0.0, 1.0) * TAU
			var up: Vector3 = (Vector3.UP * cos(roll) - right * sin(roll)).normalized()
			return [pos, look, up]
		RaceLaunchConfig.CameraMode.WIDE:
			return [st.position - fwd * 19.0 + Vector3(0.0, 12.5, 0.0), st.position + fwd * 16.0 + Vector3(0.0, 0.5, 0.0), Vector3.UP]
		_:
			return [st.position - fwd * 9.5 + Vector3(0.0, 4.4, 0.0), st.position + fwd * 12.0 + Vector3(0.0, 1.0, 0.0), Vector3.UP]

func _seat_height_for(pid: int) -> float:
	if visuals.has(pid):
		return (visuals[pid] as VesselVisual).get_rider_seat_height()
	return 1.0

func _update_view_camera(cam: Camera3D, st: VesselState, t: float, mode: int, pid: int, damped_roll: float) -> void:
	var pose: Array = compute_camera_pose(mode, st, _seat_height_for(pid), damped_roll)
	var desired_pos: Vector3 = pose[0]
	var look_target: Vector3 = pose[1]
	var up: Vector3 = pose[2]
	# Pilot POV is rigidly mounted to the boat; chase/wide smooth-follow.
	var k: float = 1.0 if mode == RaceLaunchConfig.CameraMode.PILOT_POV else t
	if k >= 0.99 or cam.global_position.length_squared() < 0.001:
		cam.global_position = desired_pos
	else:
		cam.global_position = cam.global_position.lerp(desired_pos, k)
	if cam.global_position.distance_squared_to(look_target) > 0.01:
		cam.look_at(look_target, up)
	cam.fov = 78.0 if mode == RaceLaunchConfig.CameraMode.PILOT_POV else (72.0 if mode == RaceLaunchConfig.CameraMode.WIDE else 68.0)
	# Hide only this player's own head in Pilot POV (other cameras still see it).
	var base_mask: int = 0xFFFFF
	if mode == RaceLaunchConfig.CameraMode.PILOT_POV:
		cam.cull_mask = base_mask & ~VesselVisual.head_layer_mask_for_peer(pid)
	else:
		cam.cull_mask = base_mask

func _show_view_toast(player: int, msg: String, duration: float = 2.1) -> void:
	if player == 2:
		if _view_toast_p2 != null:
			_view_toast_p2.text = msg
			_view_toast_p2.visible = true
		_view_toast_p2_timer = duration
	else:
		if _view_toast_p1 != null:
			_view_toast_p1.text = msg
			_view_toast_p1.visible = true
		_view_toast_p1_timer = duration

func cycle_camera(player: int) -> int:
	if player == 2:
		cam_mode_p2 = (cam_mode_p2 + 1) % 3
		_view_toast_p2_timer = 1.6
		_cam_roll_p2 = 0.0
		return cam_mode_p2
	cam_mode_p1 = (cam_mode_p1 + 1) % 3
	_view_toast_p1_timer = 1.6
	_cam_roll_p1 = 0.0
	return cam_mode_p1

func _poll_camera_toggles(delta_lerp: float) -> void:
	var dt: float = delta_lerp / 9.0
	var v1: bool = _pk(KEY_V) or _pk(KEY_C)
	if v1 and not _p1_view_prev:
		cycle_camera(1)
	_p1_view_prev = v1
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		var v2: bool = _pk(KEY_M) or _pk(KEY_KP_0)
		if v2 and not _p2_view_prev:
			cycle_camera(2)
		_p2_view_prev = v2
	if touch_controls != null and touch_controls.consume_cam_edge():
		cycle_camera(1)
	_view_toast_p1_timer = maxf(_view_toast_p1_timer - dt, 0.0)
	_view_toast_p2_timer = maxf(_view_toast_p2_timer - dt, 0.0)

func _update_chase_camera(cam: Camera3D, st: VesselState, t: float) -> void:
	var fwd: Vector3 = VesselSimulation.forward_of(st.yaw)
	var desired_pos: Vector3 = st.position - fwd * 9.5 + Vector3(0.0, 4.4, 0.0)
	var look_target: Vector3 = st.position + fwd * 12.0 + Vector3(0.0, 1.0, 0.0)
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

static func _set_lbl(lbl: Label, txt: String) -> void:
	if lbl != null and lbl.text != txt:
		lbl.text = txt

func _update_single_hud(hud: Dictionary, pid: int, st: VesselState, active: Dictionary, tag: String) -> void:
	var rank: int = _rank_of(pid, active)
	var prefix: String = (tag + "  ") if not tag.is_empty() else ""
	_set_lbl(hud["pos"] as Label, "%s%s / %d" % [prefix, _ordinal(rank), maxi(active.size(), 1)])
	_set_lbl(hud["sec"] as Label, "Section %d / %d  •  %s" % [st.section, course.section_count, _fmt_time(race_elapsed)])

	var sp: Dictionary = section_splits.get(pid, {})
	var split_txt: String = "%d / %d m" % [int(clampf(st.progress_s, 0.0, course.course_length_m)), int(course.course_length_m)]
	if sp.has(1):
		split_txt += "  •  S1 %s" % _fmt_time(float(sp[1]))
	if sp.has(2):
		split_txt += "  •  S2 %s" % _fmt_time(float(sp[2]))
	_set_lbl(hud["split"] as Label, split_txt)

	var fps: int = Engine.get_frames_per_second()
	if net_session != null:
		_set_lbl(hud["perf"] as Label, "%d FPS  •  Ping %.0f ms  •  Esc" % [fps, net_session.get_ping_ms()])
	else:
		_set_lbl(hud["perf"] as Label, "%d FPS  •  Esc: Menu" % fps)

	var kmh: float = st.speed * 3.6
	_set_lbl(hud["speed"] as Label, "%.0f km/h  (%.1f m/s)" % [kmh, st.speed])

	# v0.5.0 Energy Bar
	(hud["stamina_bar"] as ProgressBar).value = clampf(st.stamina / VesselSimulation.ENERGY_MAX, 0.0, 1.0)
	var s_fill: StyleBoxFlat = hud["stamina_fill"]
	var s_lbl: Label = hud["stamina_lbl"]
	if st.exhausted:
		s_lbl.text = "ENERGY CAP 1/3 (TO 100%%)  %.0f%%" % st.stamina
		s_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.38, 0.26))
		s_fill.bg_color = Color(0.92, 0.24, 0.20, 1.0) if int(race_elapsed * 8.0) % 2 == 0 else Color(0.55, 0.32, 0.26, 1.0)
	elif st.landing_boost_timer > 0.0:
		s_lbl.text = "Energy  %.0f%%  •  TRICK BOOST!" % st.stamina
		s_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.25))
		s_fill.bg_color = Color(1.0, 0.84, 0.14, 1.0)
	else:
		s_lbl.text = "Energy  %.0f%%" % st.stamina
		s_lbl.add_theme_color_override(&"font_color", Color(0.45, 0.95, 1.0))
		s_fill.bg_color = Color(0.15, 0.88, 1.0, 1.0) if st.stamina > 30.0 else Color(0.96, 0.68, 0.16, 1.0)

	# v0.4.0 Two-Slot FIFO Power-Up Queue (Slot 1 BIGGER primary + Slot 2 SMALLER queued)
	var item_lbl: Label = hud["item_lbl"]
	var s1_icon: PowerUpIcon = hud["slot1_icon"]
	var s1_style: StyleBoxFlat = hud["slot1_style"]
	s1_icon.item_id = st.held_item
	if st.held_item != VesselState.ITEM_NONE:
		var c1: Color = VesselState.item_color(st.held_item)
		item_lbl.text = VesselState.item_display_name(st.held_item)
		item_lbl.add_theme_color_override(&"font_color", c1)
		s1_style.border_color = c1
	else:
		item_lbl.text = "EMPTY"
		item_lbl.add_theme_color_override(&"font_color", Color(0.65, 0.78, 0.84))
		s1_style.border_color = Color(0.32, 0.50, 0.62, 0.70)

	var item2_lbl: Label = hud["item2_lbl"]
	var s2_icon: PowerUpIcon = hud["slot2_icon"]
	var s2_style: StyleBoxFlat = hud["slot2_style"]
	s2_icon.item_id = st.held_item_slot2
	if st.held_item_slot2 != VesselState.ITEM_NONE:
		var c2: Color = VesselState.item_color(st.held_item_slot2)
		item2_lbl.text = VesselState.item_short_name(st.held_item_slot2)
		item2_lbl.add_theme_color_override(&"font_color", c2.lerp(Color.WHITE, 0.15))
		s2_style.border_color = Color(c2.r, c2.g, c2.b, 0.80)
	else:
		item2_lbl.text = "EMPTY"
		item2_lbl.add_theme_color_override(&"font_color", Color(0.50, 0.62, 0.70))
		s2_style.border_color = Color(0.28, 0.42, 0.52, 0.50)

	var ab_lbl: Label = hud["active_boost_lbl"]
	if st.cannon_shots_left > 0:
		ab_lbl.text = "CANNON SALVO: %d SHOT%s LEFT" % [st.cannon_shots_left, "S" if st.cannon_shots_left > 1 else ""]
		ab_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.82, 0.28))
	elif st.active_boost_type != VesselState.ITEM_NONE and st.active_boost_timer > 0.0:
		ab_lbl.text = "ACTIVE: %s (%.1fs)" % [VesselState.item_display_name(st.active_boost_type), st.active_boost_timer]
		ab_lbl.add_theme_color_override(&"font_color", VesselState.item_color(st.active_boost_type))
	elif st.hook_target_peer > 0:
		ab_lbl.text = "HOOK PULLING RIVAL!"
		ab_lbl.add_theme_color_override(&"font_color", Color(0.30, 0.96, 0.65))
	else:
		ab_lbl.text = ""

	# Balance / Tilt bar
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

	# v0.3.3 Soaking-wet Water Cannon blinding splash overlay
	var wb_ov: Control = hud.get("water_blind", null)
	if wb_ov != null:
		var b_t: float = st.water_blind_timer
		wb_ov.visible = b_t > 0.02 and not st.capsized
		if wb_ov.visible:
			var k_b: float = clampf(b_t / 3.5, 0.0, 1.0)
			wb_ov.modulate.a = clampf(k_b * 1.15, 0.0, 0.94)
			var drip_shift: float = (1.0 - k_b) * 0.42
			for di: int in range(12):
				var dr: ColorRect = wb_ov.get_node_or_null("Drop_%d" % di) as ColorRect
				if dr != null:
					var base_top: float = fmod(float(di) * 0.17, 0.55)
					var h_drop: float = 0.34 if (di % 2 == 0) else 0.24
					dr.anchor_top = base_top + drip_shift * (0.7 + 0.5 * float(di % 3))
					dr.anchor_bottom = dr.anchor_top + h_drop

	# v0.3.0 Underwater dive overlay tint & UNDERWATER badge
	var uw_tint: ColorRect = hud["uw_tint"]
	var dive_panel: PanelContainer = hud["dive_panel"]
	var cur_cam_mode: int = cam_mode_p2 if (tag == "P2") else cam_mode_p1
	if st.submerged and not st.capsized:
		uw_tint.visible = true
		uw_tint.color = Color(0.04, 0.42, 0.64, 0.44 if cur_cam_mode == RaceLaunchConfig.CameraMode.PILOT_POV else 0.18)
		dive_panel.visible = true
		(hud["dive_lbl"] as Label).text = "UNDERWATER (%.1fs)" % maxf(st.submerge_timer, 0.0)
	else:
		uw_tint.visible = false
		dive_panel.visible = false

	# Action / Trick / Dive Dodge / Landing / Mine / Upset Popup
	var act_panel: PanelContainer = hud["action_panel"]
	var act_lbl: Label = hud["action_lbl"]
	if st.dodge_popup_timer > 0.0 and st.dodge_popup_item != VesselState.ITEM_NONE:
		act_panel.visible = true
		var d_name: String = VesselState.item_display_name(st.dodge_popup_item)
		act_lbl.text = "DIVE DODGE!  Dodged %s!" % d_name
		act_lbl.add_theme_color_override(&"font_color", Color(0.35, 0.98, 1.0))
	elif st.air_height > VesselSimulation.TRICK_MIN_HEIGHT and not st.capsized:
		act_panel.visible = true
		if st.trick_type != VesselState.TRICK_NONE:
			act_lbl.text = "TRICK: %s!  (%.0f%%)" % [VesselState.trick_display_name(st.trick_type), st.trick_progress * 100.0]
			act_lbl.add_theme_color_override(&"font_color", Color(0.35, 1.0, 0.65))
		else:
			act_lbl.text = "AIRBORNE!  [Q/E] Roll   [Shift] Spin   [B] Flip"
			act_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.94, 0.35))
	elif st.mine_hit_timer > 0.6:
		act_panel.visible = true
		act_lbl.text = "RIVER MINE BLAST!"
		act_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.38, 0.25))
	elif st.landing_popup_timer > 0.0 and st.last_landing_result == VesselState.LANDING_CLEAN:
		act_panel.visible = true
		act_lbl.text = "CLEAN LANDING!  +BOOST & STAMINA"
		act_lbl.add_theme_color_override(&"font_color", Color(0.35, 1.0, 0.55))
	elif st.landing_popup_timer > 0.0 and st.last_landing_result == VesselState.LANDING_SKEW:
		act_panel.visible = true
		act_lbl.text = "SKEW LANDING!  WATCH YOUR BALANCE!"
		act_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.25))
	elif _upset_popup_timer > 0.0:
		act_panel.visible = true
		act_lbl.text = _upset_popup_text
		act_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.25))
	else:
		act_panel.visible = false

	# Hooked / Anchored Hold-to-Remove Banner
	var haz_panel: PanelContainer = hud["haz_panel"]
	if (st.hooked_by_peer > 0 or st.anchored) and not st.capsized:
		haz_panel.visible = true
		var key_str: String = str(hud["clear_key"])
		var pct: int = int(round(st.clear_progress * 100.0))
		if st.anchored:
			(hud["haz_lbl"] as Label).text = "ANCHORED! Stop paddling & hold [%s] to haul up (%d%%)" % [key_str, pct]
		else:
			(hud["haz_lbl"] as Label).text = "HOOKED! Stop paddling & hold [%s] to remove (%d%%)" % [key_str, pct]
		(hud["haz_bar"] as ProgressBar).value = clampf(st.clear_progress, 0.0, 1.0)
	else:
		haz_panel.visible = false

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

# ======================================================================
# v0.3.0 Android / Web Touch Controls
# ======================================================================

func _setup_touch_controls() -> void:
	_touch_layer = CanvasLayer.new()
	_touch_layer.name = "TouchControlsLayer"
	_touch_layer.layer = 5
	add_child(_touch_layer)
	touch_controls = TouchControlsOverlay.new()
	touch_controls.name = "TouchControls"
	touch_controls.compact = play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	_touch_layer.add_child(touch_controls)

func _update_touch_controls() -> void:
	if touch_controls == null:
		return
	var active: Dictionary = _get_active_states()
	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	var st: VesselState = active.get(p1_id, null)
	touch_controls.attachment_active = st != null and (st.hooked_by_peer > 0 or st.anchored) and not st.finished
	# Sync v0.5.0 Circle Controller pointer & empty-energy 1/3 cap (diff-checked, 0 idle redraws).
	var active_st: Dictionary = _get_active_states()
	var st1_cc: VesselState = active_st.get(1, null)
	if st1_cc != null:
		touch_controls.set_display_pointer(_p1_circle.display_pointer, st1_cc.exhausted)
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
		var st2_cc: VesselState = active_st.get(2, null)
		if st2_cc != null:
			touch_controls.set_p2_display_pointer(_p2_circle.display_pointer, st2_cc.exhausted, true)

	# Hide the touch buttons while the finish screen is up so its buttons stay easy to tap.
	touch_controls.visible = not _finish_shown
	var on: bool = touch_controls.is_active() and not _finish_shown
	if on != _touch_layout_active:
		_touch_layout_active = on
		_apply_touch_hud_layout(on)

## When right-side touch action buttons are shown, shift br_panel left of ITEM so nothing overlaps
## at 844x390 or 1280x720 (bl_panel is already placed cleanly above the always-visible Circle Controller).
func _apply_touch_hud_layout(on: bool) -> void:
	for hud: Dictionary in [_hud_p1, _hud_p2]:
		var br: PanelContainer = hud.get("br_panel", null)
		if br == null:
			continue
		var w: float = br.offset_right - br.offset_left
		if on and play_mode != RaceLaunchConfig.PlayMode.SPLIT_SCREEN:
			br.offset_right = -356.0
			br.offset_left = br.offset_right - w
		else:
			var shift: float = SPLIT_MINIMAP_SHIFT if (play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and hud == _hud_p1) else 0.0
			br.offset_right = -16.0 - shift
			br.offset_left = br.offset_right - w

func _return_to_menu() -> void:
	if net_session != null:
		net_session.disconnect_session()
	get_tree().change_scene_to_file(MAIN_MENU_PATH)

# ==============================================================================
# v0.2.1 Course Overview Minimap, Camera View Toasts, Tidal Bore Warning
# ==============================================================================

func _disable_hud_focus(node: Node) -> void:
	# No race HUD control may take keyboard focus (Tab / arrows must always steer!).
	if node is Control:
		var c: Control = node as Control
		if not _is_inside_finish_overlay(c):
			c.focus_mode = Control.FOCUS_NONE
	for ch: Node in node.get_children():
		_disable_hud_focus(ch)

func _is_inside_finish_overlay(c: Control) -> bool:
	var n: Node = c
	while n != null:
		if n == _finish_overlay:
			return true
		n = n.get_parent()
	return false

func _make_toast_label(top_anchor: float, bottom_anchor: float, y_frac: float, font_size: int, col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.anchor_left = 0.25
	lbl.anchor_right = 0.75
	lbl.anchor_top = lerpf(top_anchor, bottom_anchor, y_frac)
	lbl.anchor_bottom = lbl.anchor_top
	lbl.offset_top = 0
	lbl.offset_bottom = 32
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override(&"font_size", font_size)
	lbl.add_theme_color_override(&"font_color", col)
	lbl.add_theme_color_override(&"font_outline_color", Color(0.02, 0.06, 0.10, 0.95))
	lbl.add_theme_constant_override(&"outline_size", 6)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.focus_mode = Control.FOCUS_NONE
	lbl.visible = false
	_hud_layer.add_child(lbl)
	return lbl

## v0.4.4: phones / touch screens get a larger in-race fullscreen button.
func _fullscreen_button_mobile() -> bool:
	if QualitySettings.is_mobile_web() or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		return true
	if OS.get_cmdline_user_args().has("--fs-mobile-ui"):
		return true
	if OS.has_feature("web"):
		var js: String = "(function(){try{var coarse=!!(window.matchMedia&&window.matchMedia('(pointer: coarse)').matches);var small=Math.min(window.screen.width||9999,window.screen.height||9999)<=500;var ua=/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent||'');return coarse||small||ua;}catch(e){return false;}})()"
		var v: Variant = JavaScriptBridge.eval(js, true)
		return (v is bool and v) or str(v).to_lower() == "true"
	return false

func _build_minimap_and_overlays() -> void:
	var split: bool = play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	minimap = CourseMinimap.new()
	minimap.name = "CourseMinimap"
	minimap.custom_minimum_size = CourseMinimap.PANEL_SIZE
	minimap.size = CourseMinimap.PANEL_SIZE
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	if split:
		# Shared minimap straddling the split divider on the right; right-side HUD panels
		# are shifted left in split-screen so nothing overlaps.
		minimap.anchor_top = 0.5
		minimap.anchor_bottom = 0.5
		minimap.offset_top = -CourseMinimap.PANEL_SIZE.y * 0.5
		minimap.offset_bottom = CourseMinimap.PANEL_SIZE.y * 0.5
		minimap.set_split_badges(true)
	else:
		# Solo / LAN: top-right, just below the FPS / Esc panel.
		minimap.anchor_top = 0.0
		minimap.anchor_bottom = 0.0
		# v0.4.4: the top-right bar grows with the larger mobile fullscreen button.
		var mm_top: float = 112.0 if _fullscreen_button_mobile() else 70.0
		minimap.offset_top = mm_top
		minimap.offset_bottom = mm_top + CourseMinimap.PANEL_SIZE.y
	minimap.offset_left = -CourseMinimap.PANEL_SIZE.x - 16.0
	minimap.offset_right = -16.0
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(minimap)
	minimap.setup(river, course)
	_build_threat_banners()

	if split:
		_view_toast_p1 = _make_toast_label(0.0, 0.5, 0.24, 20, Color(1.0, 0.95, 0.55))
		_view_toast_p2 = _make_toast_label(0.5, 1.0, 0.24, 20, Color(1.0, 0.95, 0.55))
		_bore_warn_p1 = _make_toast_label(0.0, 0.5, 0.86, 17, Color(0.55, 0.98, 1.0))
		_bore_warn_p2 = _make_toast_label(0.5, 1.0, 0.86, 17, Color(0.55, 0.98, 1.0))
	else:
		_view_toast_p1 = _make_toast_label(0.0, 1.0, 0.24, 22, Color(1.0, 0.95, 0.55))
		_bore_warn_p1 = _make_toast_label(0.0, 1.0, 0.86, 19, Color(0.55, 0.98, 1.0))


func _update_minimap(active: Dictionary, p1_id: int) -> void:
	if minimap == null:
		return
	var split: bool = play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	var racers: Array = []
	for pid: int in active.keys():
		var st: VesselState = active[pid]
		var local: bool = pid == p1_id or (split and pid == 2)
		var label: String = ""
		if split and pid == 1:
			label = "P1"
		elif split and pid == 2:
			label = "P2"
		racers.append({"peer_id": pid, "position": st.position, "yaw": st.yaw, "capsized": st.capsized, "local": local, "label": label, "hook_target": st.hook_target_peer, "anchored": st.anchored})
	minimap.update_racers(racers)
	minimap.set_hazards(powerup_entities.get("whales", []), powerup_entities.get("sharks", []))
	minimap.set_bore_s(float(river.call(&"bore_s_at_tick", sim_tick)) if river.has_method(&"bore_s_at_tick") else -1.0)

func _bore_warning_for(st: VesselState) -> String:
	if river.has_method(&"bore_gap_ahead"):
		var gap: float = float(river.call(&"bore_gap_ahead", st.progress_s, sim_tick))
		if gap > 0.0 and gap <= 120.0 and not st.finished:
			return "TIDAL BORE AHEAD! (%d m)  Meet bow-first or hop!" % int(round(gap))
		if absf(gap) <= ThamesRiverFlowField.BORE_BAND_M * 0.5 + 2.0:
			return "TIDAL BORE!"
		return ""
	if river.has_method(&"get_waterfalls") and not st.finished:
		for wf: Dictionary in river.call(&"get_waterfalls"):
			var wgap: float = float(wf["s"]) - st.progress_s
			if wgap > 0.0 and wgap <= 95.0:
				return "WATERFALL AHEAD: %s (%d m)  Hold [Space] on landing to DIVE!" % [str(wf["name"]).to_upper(), int(round(wgap))]
	return ""

func _make_threat_banner(left: float, right: float, top: float, bottom: float) -> Array:
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = left
	panel.anchor_right = right
	panel.anchor_top = top
	panel.anchor_bottom = bottom
	panel.offset_left = 0
	panel.offset_right = 0
	panel.offset_top = 0
	panel.offset_bottom = 0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.62, 0.04, 0.05, 0.86)
	sb.border_color = Color(1.0, 0.86, 0.30, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 10
	panel.add_theme_stylebox_override(&"panel", sb)
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(center)
	var lbl: Label = Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override(&"font_size", 25)
	lbl.add_theme_color_override(&"font_color", Color(1.0, 0.97, 0.80))
	lbl.add_theme_color_override(&"font_outline_color", Color(0.15, 0.0, 0.0))
	lbl.add_theme_constant_override(&"outline_size", 8)
	center.add_child(lbl)
	_hud_layer.add_child(panel)
	return [panel, lbl, sb]

func _build_threat_banners() -> void:
	var split: bool = play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	if split:
		var a1: Array = _make_threat_banner(0.0, 0.5, 0.0, 0.5)
		_threat_banner_p1 = a1[0]
		_threat_lbl_p1 = a1[1]
		_threat_style_p1 = a1[2]
		var a2: Array = _make_threat_banner(0.0, 0.5, 0.5, 1.0)
		_threat_banner_p2 = a2[0]
		_threat_lbl_p2 = a2[1]
		_threat_style_p2 = a2[2]
	else:
		var a: Array = _make_threat_banner(0.0, 1.0, 0.0, 1.0)
		_threat_banner_p1 = a[0]
		_threat_lbl_p1 = a[1]
		_threat_style_p1 = a[2]
	# Upper-middle band of each view, clear of the top HUD panels.
	for pnl: PanelContainer in [_threat_banner_p1, _threat_banner_p2]:
		if pnl == null:
			continue
		pnl.anchor_left = 0.5
		pnl.anchor_right = 0.5
		pnl.anchor_top = pnl.anchor_top + (pnl.anchor_bottom - pnl.anchor_top) * 0.14
		var top_a: float = pnl.anchor_top
		pnl.anchor_bottom = top_a
		pnl.offset_top = 0.0
		pnl.offset_bottom = 54.0
		pnl.offset_left = -330.0
		pnl.offset_right = 330.0
		pnl.grow_horizontal = Control.GROW_DIRECTION_BOTH
		pnl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func _threat_dive_hint(p2: bool) -> String:
	if not p2 and touch_controls != null and touch_controls.is_active():
		return "HOLD JUMP TO DIVE!"
	return "PRESS [.] TO DIVE!" if p2 else "PRESS SPACE TO DIVE!"

func _update_threat_banner(panel: PanelContainer, lbl: Label, sb: StyleBoxFlat, pid: int, st: VesselState, p2: bool) -> String:
	if panel == null:
		return ""
	var threat: String = _incoming_creature_threat(pid, st)
	if threat.is_empty() or _finish_shown:
		panel.visible = false
		return ""
	panel.visible = true
	lbl.text = "%s INCOMING — %s" % [threat, _threat_dive_hint(p2)]
	var pulse: float = 0.5 + 0.5 * sin(race_elapsed * 11.0)
	if threat == "SHARK":
		sb.bg_color = Color(0.70, 0.03, 0.04, 0.80 + 0.16 * pulse)
		sb.border_color = Color(1.0, 0.82, 0.25, 0.75 + 0.25 * pulse)
	else:
		sb.bg_color = Color(0.10, 0.16, 0.48, 0.80 + 0.16 * pulse).lerp(Color(0.62, 0.05, 0.06, 0.9), 0.45)
		sb.border_color = Color(0.55, 0.92, 1.0, 0.75 + 0.25 * pulse)
	lbl.add_theme_color_override(&"font_color", Color(1.0, 0.97, 0.80).lerp(Color(1.0, 1.0, 1.0), pulse))
	panel.pivot_offset = panel.size * 0.5
	var sc: float = 1.0 + 0.045 * pulse
	panel.scale = Vector2(sc, sc)
	return threat

func _update_threat_banners() -> void:
	var active: Dictionary = _get_active_states()
	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	if active.has(p1_id):
		var t1: String = _update_threat_banner(_threat_banner_p1, _threat_lbl_p1, _threat_style_p1, p1_id, active[p1_id], false)
		if not t1.is_empty() and _threat_prev_p1.is_empty() and sfx_manager != null:
			sfx_manager.play("threat_warning", 0.95, false)
		_threat_prev_p1 = t1
	if play_mode == RaceLaunchConfig.PlayMode.SPLIT_SCREEN and active.has(2):
		var t2: String = _update_threat_banner(_threat_banner_p2, _threat_lbl_p2, _threat_style_p2, 2, active[2], true)
		if not t2.is_empty() and _threat_prev_p2.is_empty() and sfx_manager != null:
			sfx_manager.play("threat_warning", 0.95, false)
		_threat_prev_p2 = t2

func _update_view_and_bore_overlays() -> void:
	var active: Dictionary = _get_active_states()
	var p1_id: int = net_session.local_peer_id if net_session != null and net_session.local_peer_id > 0 else 1
	if _view_toast_p1 != null:
		_view_toast_p1.visible = _view_toast_p1_timer > 0.0
		_view_toast_p1.text = "VIEW: %s" % RaceLaunchConfig.camera_mode_name(cam_mode_p1)
	if _view_toast_p2 != null:
		_view_toast_p2.visible = _view_toast_p2_timer > 0.0
		_view_toast_p2.text = "P2 VIEW: %s" % RaceLaunchConfig.camera_mode_name(cam_mode_p2)
	if _bore_warn_p1 != null and active.has(p1_id):
		var w1: String = _bore_warning_for(active[p1_id])
		_bore_warn_p1.text = w1
		_bore_warn_p1.visible = not w1.is_empty()
	if _bore_warn_p2 != null and active.has(2):
		var w2: String = _bore_warning_for(active[2])
		_bore_warn_p2.text = w2
		_bore_warn_p2.visible = not w2.is_empty()
	# Keep keyboard focus off HUD controls during the race.
	if not _finish_shown:
		var fo: Control = get_viewport().gui_get_focus_owner()
		if fo != null and not _is_inside_finish_overlay(fo):
			fo.release_focus()

# ==============================================================================
# v0.3.1 Sound Effects & Dynamic River Ambience
# ==============================================================================

func _on_toggle_mute() -> void:
	if sfx_manager == null:
		return
	var muted: bool = sfx_manager.toggle_mute()
	if _mute_btn != null:
		_mute_btn.text = "MUTED" if muted else "SFX ON"

func _update_sfx(delta: float, active: Dictionary, local_id: int) -> void:
	if sfx_manager == null or not active.has(local_id):
		return
	var cur: VesselState = active[local_id]
	var dt: float = maxf(delta, 0.001)
	sfx_manager.update_ambience(dt, cur, river)

	if not _start_cue_played and sim_tick >= 1:
		_start_cue_played = true
		sfx_manager.play("countdown_go", 0.75, false)

	_paddle_sfx_cd = maxf(_paddle_sfx_cd - dt, 0.0)
	_boost_sfx_cd = maxf(_boost_sfx_cd - dt, 0.0)
	_shallow_sfx_cd = maxf(_shallow_sfx_cd - dt, 0.0)
	_shallow_toast_cd = maxf(_shallow_toast_cd - dt, 0.0)

	# Shallow shoal bottom-drag cue & gentle gravel hull-scrape SFX
	if river != null and not cur.capsized and not cur.finished and cur.air_height < 0.15 and not cur.submerged:
		var rs_sh: RiverSample = river.sample_at_near_s(cur.position, cur.progress_s, -1)
		if rs_sh.in_river and rs_sh.shallow_factor > 0.18:
			if _shallow_sfx_cd <= 0.0 and cur.speed > 1.2:
				sfx_manager.play("shallow_scrape", 0.92, true)
				_shallow_sfx_cd = 0.52
			if _shallow_toast_cd <= 0.0:
				_show_view_toast(1, "SHALLOWS! Hull dragging")
				_shallow_toast_cd = 3.0

	# Thames Bridge landmark HUD cue (Barnes Railway Bridge & Hammersmith Bridge)
	if river != null and river.has_method(&"get_bridge_positions_s") and not cur.finished:
		var b_pos: PackedFloat32Array = river.call(&"get_bridge_positions_s")
		var b_labels: Array[String] = ["BARNES RAILWAY BRIDGE", "HAMMERSMITH BRIDGE"]
		for bi: int in range(mini(b_pos.size(), b_labels.size())):
			if not _bridge_announced.has(bi) and absf(cur.progress_s - b_pos[bi]) < 34.0:
				_bridge_announced[bi] = true
				_show_view_toast(1, b_labels[bi])
	_whirlpool_sling_cd = maxf(_whirlpool_sling_cd - dt, 0.0)
	_carve_splash_cd = maxf(_carve_splash_cd - dt, 0.0)
	_pier_sfx_cd = maxf(_pier_sfx_cd - dt, 0.0)

	# Whirlpool outer-rim slingshot HUD callout + whoosh SFX
	if _whirlpool_sling_cd <= 0.0 and not cur.capsized and river != null and river.has_method(&"sample_whirlpool_zone"):
		var wp_z: Dictionary = river.call(&"sample_whirlpool_zone", cur.position)
		if str(wp_z.get("zone", "none")) == "rim" and float(wp_z.get("intensity", 0.0)) > 0.35:
			sfx_manager.play("boost_whoosh", 0.90, true)
			_upset_popup_text = "WHIRLPOOL SLINGSHOT!"
			_upset_popup_timer = 1.4
			_whirlpool_sling_cd = 2.2

	# Continuous paddling stroke cadence synced to boat paddling state
	if cur.is_paddling and not cur.capsized and not cur.submerged and cur.air_height <= 0.12:
		if _paddle_sfx_cd <= 0.0:
			sfx_manager.play_paddle_stroke()
			var fast_pad: bool = cur.landing_boost_timer > 0.0 or cur.active_boost_type == VesselState.ITEM_BOOST_SPEED or cur.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR or cur.active_boost_type == VesselState.ITEM_ENERGY_DRINK
			_paddle_sfx_cd = 0.30 if fast_pad else 0.44

	if _prev_sfx_state == null:
		_prev_sfx_state = cur.duplicate_state()
		return

	var prev: VesselState = _prev_sfx_state

	# Hard steering / carving bow-spray splish-splash!
	if not cur.capsized and not cur.submerged and cur.air_height <= 0.10 and cur.speed > 6.5 and absf(cur.yaw_rate) > 1.15:
		if _carve_splash_cd <= 0.0:
			sfx_manager.play("splash_small", 0.82, true)
			_carve_splash_cd = 0.55

	# Bridge pier standstill bounce impact + big wet splash!
	if _pier_sfx_cd <= 0.0 and prev.speed - cur.speed > 4.2 and river != null and river.has_method(&"get_bridge_piers"):
		for pier: Dictionary in river.call(&"get_bridge_piers"):
			if cur.position.distance_to(pier["pos"]) < 12.0:
				sfx_manager.play("boat_bump", 1.48, true)
				sfx_manager.play("splash_medium", 1.24, true)
				if visuals.has(1):
					(visuals[1] as VesselVisual).trigger_splash(1.25)
				_pier_sfx_cd = 0.65
				break

	# Jump / hop launch (crisp water-lift splash!)
	if prev.air_height <= 0.10 and cur.air_height > 0.14 and cur.air_vel_y > 2.2:
		sfx_manager.play("jump_hop", 1.08, true)
		sfx_manager.play("splash_small", 0.88, true)

	# Splash landing (small hop vs ramp vs huge 9-11 m waterfall plunge!)
	var landed_now: bool = (prev.air_height > 0.22 and cur.air_height <= 0.10) or (prev.air_height > 1.8 and not prev.submerged and cur.submerged)
	if landed_now:
		var peak_h: float = maxf(prev.peak_air_height, prev.air_height)
		if peak_h >= 3.2 or absf(prev.air_vel_y) >= 9.0:
			sfx_manager.play("splash_big", 1.65, true)
		else:
			sfx_manager.play_splash_for_landing(peak_h, absf(prev.air_vel_y))

	# Underwater dive plunge & resurfacing
	if not prev.submerged and cur.submerged:
		sfx_manager.play("dive_plunge", 1.24, true)
	elif prev.submerged and not cur.submerged:
		sfx_manager.play("dive_surface", 1.18, true)

	# Capsize & climb-back recovery
	if not prev.capsized and cur.capsized:
		sfx_manager.play("capsize", 1.36, true)
	elif prev.capsized and not cur.capsized:
		sfx_manager.play("climb_back", 1.14, true)

	# Floating river mine explosion!
	if cur.mine_hit_timer > prev.mine_hit_timer + 0.25:
		sfx_manager.play("mine_explode", 1.42, true)

	# Water Cannon fired & soaked/blinded SFX!
	if prev.water_cannon_timer <= 0.0 and cur.water_cannon_timer > 0.0:
		sfx_manager.play("boost_whoosh", 1.25, true)
		sfx_manager.play("splash_medium", 1.32, true)
	if prev.water_blind_timer <= 0.0 and cur.water_blind_timer > 0.0:
		sfx_manager.play("splash_big", 1.55, true)
		if visuals.has(1):
			(visuals[1] as VesselVisual).trigger_splash(1.4)

	# Power-up buoy collected into Slot 1 or Slot 2 — crisp celebratory ascending success chime!
	if (cur.held_item != VesselState.ITEM_NONE and cur.held_item != prev.held_item) or (cur.held_item_slot2 != VesselState.ITEM_NONE and cur.held_item_slot2 != prev.held_item_slot2):
		sfx_manager.play("powerup_pickup", 1.30, false)

	# Boost / Speed Surge / Clean Landing Boost whoosh
	var speed_boost_started: bool = (prev.active_boost_timer <= 0.05 and cur.active_boost_timer > 0.2) 		or (prev.landing_boost_timer <= 0.05 and cur.landing_boost_timer > 0.2) 		or (not cur.exhausted and prev.stamina - cur.stamina > 0.45 and _boost_sfx_cd <= 0.0)
	if speed_boost_started and _boost_sfx_cd <= 0.0:
		sfx_manager.play("boost_whoosh", 0.74, true)
		_boost_sfx_cd = 1.15

	# Hook latch, Anchor drop, Unhook / Clear release
	if (prev.hook_target_peer == 0 and cur.hook_target_peer > 0) or (prev.hooked_by_peer == 0 and cur.hooked_by_peer > 0):
		sfx_manager.play("hook_latch", 0.84, true)
	if not prev.anchored and cur.anchored:
		sfx_manager.play("anchor_drop", 0.88, true)
	if (prev.hooked_by_peer > 0 and cur.hooked_by_peer == 0) or (prev.anchored and not cur.anchored):
		sfx_manager.play("unhook_clear", 0.80, true)

	# Trick completion & Underwater Dive Dodge chimes
	if cur.trick_count > prev.trick_count:
		sfx_manager.play("trick_land", 0.78, false)
	if cur.dodge_popup_timer > prev.dodge_popup_timer + 0.2:
		sfx_manager.play("dive_dodge", 0.84, false)

	# Race finish fanfare!
	if not prev.finished and cur.finished:
		sfx_manager.play("finish_fanfare", 0.88, false)

	_prev_sfx_state = cur.duplicate_state()
