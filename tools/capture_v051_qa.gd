## Captures v0.5.1 QA screenshots + measures Thames & Zambezi CPU and OpenGL3 draw calls.
extends SceneTree

func _measure_and_capture(course_id: String, target_s: float, out_path: String, win_sz: Vector2i, touch_on: bool, show_exhausted: bool = false) -> void:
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

	# Teleport P1 to the showcase spot (bend on Thames, whirlpool approach on Zambezi)
	var st1: VesselState = race.states[1]
	var pos: Vector3 = race.river.call(&"point_at", target_s, 0.0)
	var tan_v: Vector3 = race.river.call(&"tangent_at_s", target_s)
	st1.position = pos
	st1.position.y = race.river.sample_at(pos).water_height
	st1.yaw = atan2(-tan_v.x, -tan_v.z)
	st1.velocity = tan_v * 11.0
	st1.progress_s = target_s
	if show_exhausted:
		st1.stamina = 12.0
		st1.exhausted = true
	else:
		st1.stamina = 76.0
		st1.exhausted = false
	race.states[1] = st1
	race._p1_circle.set_pointer_direct(Vector2(0.25, 0.72) if not show_exhausted else Vector2(0.0, 0.90))

	# Measure 60 simulation + render frames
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
			# Keep showcase position near target_s for screenshot
			var cur: VesselState = race.states[1]
			cur.position = pos
			cur.position.y = race.river.sample_at(pos).water_height
			cur.yaw = atan2(-tan_v.x, -tan_v.z)
			cur.progress_s = target_s
			race.states[1] = cur

	# Re-anchor right at showcase spot and render 4 frames so camera settles
	var s_vis: VesselState = race.states[1]
	s_vis.position = pos
	s_vis.position.y = race.river.sample_at(pos).water_height
	s_vis.yaw = atan2(-tan_v.x, -tan_v.z)
	s_vis.progress_s = target_s
	s_vis.stamina = 14.0 if show_exhausted else 76.0
	s_vis.exhausted = show_exhausted
	race.states[1] = s_vis
	# v0.5.1 showcase: keyboard pointer at full selected throttle, offset sideways while steering.
	# Exhausted shot keeps the set throttle at full while the effective knob is capped at 1/3.
	race.autopilot_p1 = false
	race._p1_circle.set_throttle_level(3)
	race._p1_circle.pointer = Vector2(0.0 if show_exhausted else 1.0, 1.0)
	race._p1_circle.display_pointer = race._p1_circle.pointer
	race.touch_controls.set_display_pointer(race._p1_circle.display_pointer, show_exhausted)
	race._update_hud()
	for _i: int in range(8):
		await process_frame
	# Slightly elevate chase camera on hero shots so water current bands / whirlpool read clearly
	var c3d: Camera3D = root.get_camera_3d()
	if not touch_on and c3d != null:
		c3d.position += Vector3(0.0, 9.5, 0.0)
		c3d.look_at(pos + tan_v * 34.0, Vector3.UP)
	for _i: int in range(4):
		await process_frame

	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("PERF [%s %dx%d touch=%s]: avg_cpu=%.2f ms (worst %.2f ms) | draws=%d | prims=%d" % [
		course_id, win_sz.x, win_sz.y, str(touch_on),
		float(cpu_us) / 60000.0, float(worst_us) / 1000.0, draws, prims
	])

	# Hold the showcase pointer through the settle frames (simulation sampling would reset steering).
	race._p1_circle.pointer = Vector2(0.0 if show_exhausted else 1.0, 1.0)
	race._p1_circle.display_pointer = race._p1_circle.pointer
	race.touch_controls.set_display_pointer(race._p1_circle.display_pointer, show_exhausted)
	race._update_hud()
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png(out_path)
	print("SAVED: " + out_path + " (%dx%d)" % [img.get_width(), img.get_height()])

	race.queue_free()
	for _i: int in range(3):
		await process_frame

func _initialize() -> void:
	await process_frame
	# 1. Thames hero: approaching Barnes sweeping bend (s=240 m) showing dark-blue outside vs light-blue inside bend
	await _measure_and_capture(RaceLaunchConfig.COURSE_THAMES, 240.0, "/workspace/v051-thames-hero.png", Vector2i(1280, 720), false, false)

	# 2. Zambezi hero: looking straight at Whirlpool 0 (get its exact s and stand 38 m upstream)
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var wp0_s: float = float(zf.get_whirlpools()[0]["s"])
	await _measure_and_capture(RaceLaunchConfig.COURSE_ZAMBEZI, maxf(wp0_s - 38.0, 20.0), "/workspace/v051-zambezi-hero.png", Vector2i(1280, 720), false, false)

	# 3. Mobile 844x390 touch layout on Thames bend
	await _measure_and_capture(RaceLaunchConfig.COURSE_THAMES, 240.0, "/workspace/v051-mobile.png", Vector2i(844, 390), true, false)

	# 4. Exhaustion: set throttle full, effective effort capped at 1/3
	await _measure_and_capture(RaceLaunchConfig.COURSE_THAMES, 240.0, "/workspace/v051-exhausted.png", Vector2i(1280, 720), false, true)

	TouchControlsOverlay.user_override = -1
	quit(0)
