## Headless test suite for Keersy River Race v0.2.1:
## Course Overview Minimap, split-screen input fixes (physical keys, IJKL, gamepad, focus),
## camera views (Chase / Pilot POV / Wide), Tidal Bore Wave, and Hook / Heavy Ram visuals.
## Run with: godot --headless --path . -s tests/v021_ui_cam_test.gd
extends SceneTree

const DT: float = GameConfig.TICK_DT

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		print("  FAIL  %s" % msg)

func _initialize() -> void:
	print("=== Keersy River Race v0.2.1 Minimap / Input / Camera / Tidal Bore Test Suite ===")
	_run()

func _run() -> void:
	await process_frame
	_test_minimap()
	await _test_split_input_and_focus()
	await _test_camera_modes()
	_test_tidal_bore()
	await _test_hook_and_ram_visuals()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _key(pk: Key, pressed: bool) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = pk
	ev.keycode = pk
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _make_race(mode: RaceLaunchConfig.PlayMode) -> ThamesRace:
	RaceLaunchConfig.play_mode = mode
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: ThamesRace = scene.instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	return race

func _state_at(race: ThamesRace, pid: int, s: float, lat: float, yaw_offset: float = 0.0) -> VesselState:
	var pos: Vector3 = race.river.point_at(s, lat)
	var t: Vector3 = race.river.tangent_at_s(s)
	var yaw: float = atan2(-t.x, -t.z) + yaw_offset
	var st: VesselState = VesselSimulation.make_initial_state(pid, pos, yaw, race.river)
	st.progress_s = s
	return st

# ------------------------------------------------------------------------------
func _test_minimap() -> void:
	print("[Course Overview Minimap]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var mm: CourseMinimap = CourseMinimap.new()
	mm.size = CourseMinimap.PANEL_SIZE
	root.add_child(mm)
	mm.setup(river, course)
	_check(mm.get_sample_count() >= 100, "minimap samples 100+ points along the Thames (%d)" % mm.get_sample_count())
	var panel: Rect2 = Rect2(Vector2.ZERO, CourseMinimap.PANEL_SIZE).grow(-2.0)
	var inside: bool = true
	var L: float = river.get_length()
	var s: float = 0.0
	while s <= L:
		for lat: float in [-1.0, 0.0, 1.0]:
			if not panel.has_point(mm.world_to_map(river.point_at(s, lat))):
				inside = false
		s += 9.0
	_check(inside, "every river bank/centre sample maps inside the minimap panel")
	var start_p: Vector2 = mm.world_to_map(river.point_at(0.0, 0.0))
	var mid_p: Vector2 = mm.world_to_map(river.point_at(L * 0.5, 0.0))
	var fin_p: Vector2 = mm.world_to_map(river.point_at(L, 0.0))
	_check(panel.has_point(start_p) and panel.has_point(mid_p) and panel.has_point(fin_p), "start / mid / finish map inside panel")
	_check(start_p.distance_to(fin_p) > 20.0 and start_p.distance_to(mid_p) > 10.0, "start, mid and finish are distinct on the map")
	# Aspect preserving: distance ratio along river vs across river preserved.
	var a: Vector3 = river.point_at(400.0, 0.0)
	var b: Vector3 = river.point_at(500.0, 0.0)
	var c: Vector3 = river.point_at(400.0, -1.0)
	var d: Vector3 = river.point_at(400.0, 1.0)
	var world_ratio: float = Vector2(b.x - a.x, b.z - a.z).length() / Vector2(d.x - c.x, d.z - c.z).length()
	var map_ratio: float = mm.world_to_map(a).distance_to(mm.world_to_map(b)) / mm.world_to_map(c).distance_to(mm.world_to_map(d))
	_check(absf(world_ratio - map_ratio) < 0.01 * world_ratio + 0.01, "world_to_map preserves aspect ratio")
	var racers: Array = [
		{"peer_id": 1, "position": river.point_at(300.0, 0.1), "yaw": 0.3, "capsized": false, "local": true, "label": "P1", "hook_target": 2, "anchored": false},
		{"peer_id": 2, "position": river.point_at(330.0, -0.2), "yaw": 0.1, "capsized": false, "local": false, "label": "", "hook_target": 0, "anchored": true},
		{"peer_id": 3, "position": river.point_at(280.0, 0.3), "yaw": 0.0, "capsized": true, "local": false, "label": ""},
	]
	mm.update_racers(racers)
	mm.set_bore_s(river.bore_s_at_tick(600))
	_check(mm.get_racers().size() == 3, "update_racers stores all racers (incl. hook + anchor markers)")
	var rin: bool = true
	for r: Dictionary in racers:
		if not panel.has_point(mm.world_to_map(r["position"])):
			rin = false
	_check(rin, "racer positions map inside the panel")
	mm.queue_free()

# ------------------------------------------------------------------------------
func _test_split_input_and_focus() -> void:
	print("[Split-Screen Input & Focus]")
	var race: ThamesRace = _make_race(RaceLaunchConfig.PlayMode.SPLIT_SCREEN)
	await process_frame
	_check(race.minimap != null, "split-screen race has the shared course minimap")

	var focusable: int = 0
	var stack: Array = [race._hud_layer]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and not race._is_inside_finish_overlay(n as Control) and (n as Control).focus_mode != Control.FOCUS_NONE:
			focusable += 1
		for ch: Node in n.get_children():
			stack.append(ch)
	_check(focusable == 0, "no race HUD control can take keyboard focus (%d focusable)" % focusable)

	# Simultaneous P1 W+D and P2 Up+Left (v0.5.0 Circle Controller: 1 tap = 1/3 step)
	race._p1_circle.reset()
	race._p2_circle.reset()
	for k: Key in [KEY_W, KEY_D, KEY_UP, KEY_LEFT]:
		_key(k, true)
	var p1: VesselInput = race._sample_p1_input(0)
	var p2: VesselInput = race._sample_p2_input(0)
	_check(p1.throttle > 0.30 and p1.steer > 0.30, "P1 W+D steps circle controller while P2 holds arrows (thr %.2f steer %.2f)" % [p1.throttle, p1.steer])
	_check(p2.throttle > 0.30 and p2.steer < -0.30, "P2 Up+Left steps circle controller while P1 holds WASD (thr %.2f steer %.2f)" % [p2.throttle, p2.steer])

	# Tab (P1 item) must not disturb turning
	var tab: InputEventKey = InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.keycode = KEY_TAB
	tab.pressed = true
	Input.parse_input_event(tab)
	Input.flush_buffered_events()
	p1 = race._sample_p1_input(1)
	p2 = race._sample_p2_input(1)
	_check(p1.use_item_pressed, "Tab registers as P1 use-item")
	_check(p1.steer > 0.30 and p2.steer < -0.30, "pressing Tab does not swallow P1/P2 turning")
	_check(root.gui_get_focus_owner() == null, "Tab does not move keyboard focus to any control")
	for k: Key in [KEY_W, KEY_D, KEY_UP, KEY_LEFT, KEY_TAB]:
		_key(k, false)
	# Step 1 idle tick so key release is registered before next tap
	race._sample_p1_input(2)
	race._sample_p2_input(2)

	# P2 alternate IJKL: I + L
	race._p1_circle.reset()
	race._p2_circle.reset()
	for k: Key in [KEY_W, KEY_A, KEY_I, KEY_L]:
		_key(k, true)
	p1 = race._sample_p1_input(3)
	p2 = race._sample_p2_input(3)
	_check(p2.throttle > 0.30 and p2.steer > 0.30, "P2 alternate I+L steps forward and right")
	_check(p1.throttle > 0.30 and p1.steer < -0.30, "P1 W+A unaffected by P2 IJKL")
	for k: Key in [KEY_W, KEY_A, KEY_I, KEY_L]:
		_key(k, false)
	race._sample_p1_input(4)
	race._sample_p2_input(4)
	race._p2_circle.reset()
	_key(KEY_J, true)
	_key(KEY_K, true)
	p2 = race._sample_p2_input(5)
	_check(p2.throttle < -0.30 and p2.steer < -0.30, "P2 alternate K+J steps back and left")
	_key(KEY_J, false)
	_key(KEY_K, false)

	# Gamepad: helpers exist and merge cleanly with no pads connected
	_check(race._joy_for_player(1) == -1 and race._joy_for_player(2) == -1 or not Input.get_connected_joypads().is_empty(), "no gamepad -> keyboard only")
	var held_thr: float = p1.throttle
	p1 = race._sample_p1_input(6)
	_check(absf(p1.throttle - held_thr) < 0.01, "released keys keep circle pointer steady (%.2f)" % p1.throttle)
	race.queue_free()
	await process_frame

# ------------------------------------------------------------------------------
func _test_camera_modes() -> void:
	print("[Camera Views: Chase / Pilot POV / Wide]")
	var race: ThamesRace = _make_race(RaceLaunchConfig.PlayMode.SPLIT_SCREEN)
	await process_frame
	var st: VesselState = _state_at(race, 1, 200.0, 0.0)
	st.velocity = VesselSimulation.forward_of(st.yaw) * 10.0
	var fwd: Vector3 = VesselSimulation.forward_of(st.yaw)
	var chase: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.CHASE, st, 1.0, 0.0)
	var pov: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.PILOT_POV, st, 1.0, 0.0)
	var wide: Array = ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.WIDE, st, 1.0, 0.0)
	var cp: Vector3 = chase[0]
	var pp: Vector3 = pov[0]
	var wp: Vector3 = wide[0]
	_check(cp.is_finite() and pp.is_finite() and wp.is_finite(), "all 3 camera poses are finite")
	_check((cp - st.position).dot(fwd) < -6.0, "Chase sits behind the vessel")
	_check(absf((pp - st.position).dot(fwd)) < 1.0 and pp.y - st.position.y > 1.2 and pp.y - st.position.y < 2.6, "Pilot POV sits at seated racer eye level (%.2f m above boat)" % (pp.y - st.position.y))
	_check(((pov[1] as Vector3) - pp).dot(fwd) > 10.0, "Pilot POV looks forward over the bow")
	_check(wp.y > cp.y + 4.0 and (wp - st.position).dot(fwd) < (cp - st.position).dot(fwd) - 5.0, "Wide is higher and further back than Chase")
	_check(cp.distance_to(pp) > 3.0 and cp.distance_to(wp) > 5.0 and pp.distance_to(wp) > 5.0, "camera modes are distinct")

	# Independent toggles
	race.cam_mode_p1 = RaceLaunchConfig.CameraMode.CHASE
	race.cam_mode_p2 = RaceLaunchConfig.CameraMode.CHASE
	_key(KEY_V, true)
	race._sync_visuals_and_cameras(1.0)
	race._sync_visuals_and_cameras(1.0)
	_check(race.cam_mode_p1 == RaceLaunchConfig.CameraMode.PILOT_POV, "P1 V cycles Chase -> Pilot POV once (edge-triggered)")
	_check(race.cam_mode_p2 == RaceLaunchConfig.CameraMode.CHASE, "P1 V does not change P2 camera")
	_key(KEY_V, false)
	race._sync_visuals_and_cameras(1.0)
	_key(KEY_C, true)
	race._sync_visuals_and_cameras(1.0)
	_check(race.cam_mode_p1 == RaceLaunchConfig.CameraMode.WIDE, "P1 C cycles Pilot POV -> Wide")
	_key(KEY_C, false)
	race._sync_visuals_and_cameras(1.0)
	_key(KEY_M, true)
	race._sync_visuals_and_cameras(1.0)
	_check(race.cam_mode_p2 == RaceLaunchConfig.CameraMode.PILOT_POV and race.cam_mode_p1 == RaceLaunchConfig.CameraMode.WIDE, "P2 M cycles only P2's camera to Pilot POV")
	_key(KEY_M, false)
	race._sync_visuals_and_cameras(1.0)

	# Head culling: P1 Pilot POV hides only P1 head from P1 camera
	race.cam_mode_p1 = RaceLaunchConfig.CameraMode.PILOT_POV
	race.cam_mode_p2 = RaceLaunchConfig.CameraMode.CHASE
	race._sync_visuals_and_cameras(1.0)
	var m1: int = VesselVisual.head_layer_mask_for_peer(1)
	var m2: int = VesselVisual.head_layer_mask_for_peer(2)
	_check(race._cam_p1.cull_mask & m1 == 0, "P1 Pilot POV camera culls P1's own head")
	_check(race._cam_p1.cull_mask & m2 != 0, "P1 Pilot POV camera still draws P2's head")
	_check(race._cam_p2.cull_mask & m1 != 0, "P2 Chase camera still sees P1's head")
	var head: Node3D = (race.visuals[1] as VesselVisual).get_head_node()
	var head_ok: bool = head != null and head.get_child_count() >= 2
	for ch: Node in head.get_children():
		if (ch as VisualInstance3D).layers != m1:
			head_ok = false
	_check(head_ok, "P1 head + helmet live on P1's own render layer")
	_check(race._cam_p1.global_position.distance_to(ThamesRace.compute_camera_pose(RaceLaunchConfig.CameraMode.PILOT_POV, race.states[1], (race.visuals[1] as VesselVisual).get_rider_seat_height(), 0.0)[0]) < 0.05, "P1 camera transform matches Pilot POV pose")
	race.queue_free()
	await process_frame

# ------------------------------------------------------------------------------
func _find_tick_with_bore_at(river: ThamesRiverFlowField, target_s: float) -> int:
	for t: int in range(0, 20000):
		if absf(river.bore_s_at_tick(t) - target_s) < 0.2:
			return t
	return -1

func _test_tidal_bore() -> void:
	print("[Tidal Bore Wave]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	_check(absf(river.bore_s_at_tick(0) - ThamesRiverFlowField.BORE_START_S) < 0.01, "bore starts near s=1350 m")
	var moved_up: bool = true
	var wraps: int = 0
	var prev: float = river.bore_s_at_tick(0)
	for t: int in range(1, 60 * 150):
		var b: float = river.bore_s_at_tick(t)
		if b > prev + 0.001:
			wraps += 1
		elif absf((prev - b) - ThamesRiverFlowField.BORE_SPEED * DT) > 0.01:
			moved_up = false
		prev = b
	_check(moved_up, "bore rolls deterministically upstream at ~14 m/s")
	_check(wraps >= 1 and river.bore_s_at_tick(1234) == ThamesRiverFlowField.new().bore_s_at_tick(1234), "bore wraps cleanly and is deterministic across instances")

	var bs: float = 800.0
	var tick: int = _find_tick_with_bore_at(river, bs)
	var crest: float = river.bore_s_at_tick(tick)
	var h_crest: float = river.sample_at_tick(river.point_at(crest, 0.0), tick).water_height
	var h_far: float = river.sample_at_tick(river.point_at(crest - 60.0, 0.0), tick).water_height
	_check(h_crest - h_far > 2.0, "bore crest raises water_height by ~2.4 m (%.2f m)" % (h_crest - h_far))
	_check(river.sample_at(river.point_at(crest, 0.0)).water_height < 0.5, "static sample_at unaffected by the bore")
	var turb_c: float = river.sample_at_tick(river.point_at(crest, 0.0), tick).turbulence
	var turb_f: float = river.sample_at_tick(river.point_at(crest - 60.0, 0.0), tick).turbulence
	_check(turb_c > turb_f, "bore adds turbulence at the crest")

	# Encounter guarantee: simulate a racer descending at ~ top speed; count bore meetings.
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var st: VesselState = VesselSimulation.make_initial_state(1, river.point_at(12.0, 0.0), 0.0, river)
	var t0: Vector3 = river.tangent_at_s(12.0)
	st.yaw = atan2(-t0.x, -t0.z)
	var meetings: int = 0
	var was_ahead: bool = river.bore_gap_ahead(st.progress_s, 0) > 0.0
	var ticks: int = 0
	while not st.finished and ticks < 60 * 150:
		# Steer toward the centreline 22 m ahead (a racer following the river).
		var look: Vector3 = river.point_at(st.progress_s + 22.0, 0.0) - st.position
		var dyaw: float = wrapf(atan2(-look.x, -look.z) - st.yaw, -PI, PI)
		st = VesselSimulation.step(st, VesselInput.create(ticks, 1.0, clampf(-dyaw * 1.4, -1.0, 1.0), clampf(-st.roll * 1.8, -1.0, 1.0), false), stats, river, null, course, DT)
		ticks += 1
		var ahead: bool = river.bore_gap_ahead(st.progress_s, st.tick) > 0.0
		if was_ahead and not ahead:
			meetings += 1
		was_ahead = ahead
	_check(st.finished and meetings >= 1, "a normal descent meets at least 1 tidal bore (meetings %d, time %.1f s)" % [meetings, float(ticks) * DT])

	# Bow-first vs broadside
	var results: Dictionary = {}
	for case: String in ["bow", "side", "hop"]:
		var yaw_off: float = PI * 0.5 if case == "side" else 0.0
		var boat: VesselState = _state_at_river(river, 1, crest - 16.0, yaw_off)
		boat.tick = tick
		var max_air: float = 0.0
		var max_roll: float = 0.0
		var launched: bool = false
		for i: int in range(150):
			var hop: bool = case == "hop" and river.bore_strength_at(boat.progress_s, boat.tick) > 0.2
			boat = VesselSimulation.step(boat, VesselInput.create(boat.tick, 1.0, 0.0, 0.0, false, false, hop), stats, river, null, course, DT)
			var hgt: float = boat.position.y - river.sample_at_tick(boat.position, boat.tick).water_height
			if hgt > 0.3:
				launched = true
			max_air = maxf(max_air, hgt)
			max_roll = maxf(max_roll, absf(boat.roll))
			if boat.capsized:
				max_roll = 10.0
		results[case] = [launched, max_air, max_roll]
	var bow_r: Array = results["bow"]
	var side_r: Array = results["side"]
	var hop_r: Array = results["hop"]
	_check(bool(bow_r[0]) and float(bow_r[1]) > 1.0, "bow-first boat launches cleanly over the crest (max air %.2f m)" % float(bow_r[1]))
	_check(bool(hop_r[0]), "hopping at the crest launches the boat")
	_check(float(side_r[2]) > float(bow_r[2]) + 0.15, "broadside boat is rocked harder (roll %.2f vs bow %.2f)" % [float(side_r[2]), float(bow_r[2])])

func _state_at_river(river: ThamesRiverFlowField, pid: int, s: float, yaw_offset: float) -> VesselState:
	var pos: Vector3 = river.point_at(s, 0.0)
	var t: Vector3 = river.tangent_at_s(s)
	var yaw: float = atan2(-t.x, -t.z) + yaw_offset
	var st: VesselState = VesselSimulation.make_initial_state(pid, pos, yaw, river)
	st.progress_s = s
	st.velocity = VesselSimulation.forward_of(yaw) * 9.0
	return st

# ------------------------------------------------------------------------------
func _test_hook_and_ram_visuals() -> void:
	print("[Hook Grapple & Heavy Ram Prow Visuals]")
	var race: ThamesRace = _make_race(RaceLaunchConfig.PlayMode.SOLO)
	await process_frame
	var p1: VesselState = race.states[1]
	p1.hook_target_peer = 2
	p1.hook_timer = 10.0
	p1.active_boost_type = VesselState.ITEM_BOOST_MASS
	p1.active_boost_timer = 5.0
	race.states[1] = p1
	for i: int in 3:
		race._sync_visuals_and_cameras(1.0)
	await process_frame
	var hook: Node3D = race._hook_heads.get(1, null)
	_check(hook != null and hook.visible and hook.get_child_count() >= 10, "active Hook shows a curved 3D grappling hook at the target end")
	_check((race.visuals[1] as VesselVisual).is_ram_prow_visible(), "Heavy Ram shows the 3D spiked battering prow on the bow")
	_check(not (race.visuals[2] as VesselVisual).is_ram_prow_visible(), "boats without Heavy Ram have no ram prow")
	_check(race.minimap != null and race.minimap.get_racers().size() == 3, "solo minimap plots all 3 racers")
	race.queue_free()
	await process_frame
