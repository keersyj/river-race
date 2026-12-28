## Captures v0.5.5 Mountain Torrent QA screenshots + measures OpenGL3 CPU, draw calls, and primitives
## for Mountain Torrent (desktop + mobile) and Thames / Zambezi sanity checks.
extends SceneTree

func _measure_and_capture(course_id: String, target_s: float, out_path: String, win_sz: Vector2i, touch_on: bool, cam_elev: float = 8.0, look_ahead: float = 34.0) -> void:
	get_root().size = win_sz
	TouchControlsOverlay.user_override = 1 if touch_on else 0
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = course_id
	RaceLaunchConfig.p1_vessel_id = VesselRoster.KAYAK
	QualitySettings.apply_preset(root, QualitySettings.Preset.LOW if touch_on else QualitySettings.Preset.MEDIUM)

	var race: ThamesRace = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
	race.autopilot_p1 = true
	root.add_child(race)
	for _i: int in range(6):
		await process_frame

	var st1: VesselState = race.states[1]
	var pos: Vector3 = race.river.call(&"point_at", target_s, 0.0)
	var tan_v: Vector3 = race.river.call(&"tangent_at_s", target_s)
	st1.position = pos
	st1.position.y = race.river.sample_at(pos).water_height
	st1.yaw = atan2(-tan_v.x, -tan_v.z)
	st1.velocity = tan_v * 12.0
	st1.progress_s = target_s
	st1.stamina = 84.0
	st1.exhausted = false
	race.states[1] = st1

	var cpu_us: int = 0
	var worst_us: int = 0
	for _f: int in range(60):
		var t0: int = Time.get_ticks_usec()
		race.step_simulation_tick()
		race._process(1.0 / 60.0)
		var dt_us: int = Time.get_ticks_usec() - t0
		cpu_us += dt_us
		worst_us = maxi(worst_us, dt_us)
		if _f == 0:
			var cur: VesselState = race.states[1]
			cur.position = pos
			cur.position.y = race.river.sample_at(pos).water_height
			cur.yaw = atan2(-tan_v.x, -tan_v.z)
			cur.progress_s = target_s
			race.states[1] = cur

	var s_vis: VesselState = race.states[1]
	s_vis.position = pos
	s_vis.position.y = race.river.sample_at(pos).water_height
	s_vis.yaw = atan2(-tan_v.x, -tan_v.z)
	s_vis.progress_s = target_s
	s_vis.stamina = 84.0
	s_vis.exhausted = false
	race.states[1] = s_vis
	race.autopilot_p1 = false
	race._p1_circle.set_throttle_level(2)
	race._p1_circle.pointer = Vector2(0.0, 2.0 / 3.0)
	race._p1_circle.display_pointer = race._p1_circle.pointer
	race.touch_controls.set_display_pointer(race._p1_circle.display_pointer, false)
	race._update_hud()
	for _i: int in range(6):
		await process_frame
	var c3d: Camera3D = root.get_camera_3d()
	if not touch_on and c3d != null and cam_elev > 0.1:
		c3d.position += Vector3(0.0, cam_elev, 0.0)
		c3d.look_at(pos + tan_v * look_ahead, Vector3.UP)
	for _i: int in range(3):
		await process_frame

	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("PERF [%s %dx%d touch=%s]: avg_cpu=%.2f ms (worst %.2f ms) | draws=%d | prims=%d" % [
		course_id, win_sz.x, win_sz.y, str(touch_on),
		float(cpu_us) / 60000.0, float(worst_us) / 1000.0, draws, prims
	])

	if not out_path.is_empty():
		var img: Image = root.get_texture().get_image()
		img.save_png(out_path)
		print("SAVED: " + out_path + " (%dx%d)" % [img.get_width(), img.get_height()])

	race.queue_free()
	for _i: int in range(3):
		await process_frame

func _initialize() -> void:
	await process_frame
	# 1. Mountain Torrent desktop hero: s=255 looking down into Eddy 0 (275), Standing Wave 0 (305), Fallen Pine 0 (330)
	await _measure_and_capture(RaceLaunchConfig.COURSE_MOUNTAIN, 252.0, "/workspace/v055-mountain-hero.png", Vector2i(1280, 720), false, 8.5, 42.0)

	# 2. Mountain Torrent close-up of Standing Wave 0 (305) & Fallen Pine 0 (330)
	await _measure_and_capture(RaceLaunchConfig.COURSE_MOUNTAIN, 290.0, "/workspace/v055-mountain-wave-tree.png", Vector2i(1280, 720), false, 5.5, 32.0)

	# 3. Mountain Torrent rock garden & dark-blue fast tongue (s=155 looking into Rock Garden 1)
	await _measure_and_capture(RaceLaunchConfig.COURSE_MOUNTAIN, 152.0, "/workspace/v055-mountain-rocks.png", Vector2i(1280, 720), false, 7.5, 38.0)

	# 4. Mountain Torrent mobile 844x390 LOW touch
	await _measure_and_capture(RaceLaunchConfig.COURSE_MOUNTAIN, 252.0, "/workspace/v055-mountain-mobile.png", Vector2i(844, 390), true, 0.0, 30.0)

	# 5. Thames & Zambezi sanity perf checks
	await _measure_and_capture(RaceLaunchConfig.COURSE_THAMES, 240.0, "", Vector2i(1280, 720), false, 0.0, 30.0)
	await _measure_and_capture(RaceLaunchConfig.COURSE_ZAMBEZI, 252.0, "", Vector2i(1280, 720), false, 0.0, 30.0)

	TouchControlsOverlay.user_override = -1
	quit(0)
