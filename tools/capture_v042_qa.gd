extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _capture_course("thames", "/workspace/v042-thames-hero.png", 120.0)
	await _capture_course("zambezi", "/workspace/v042-zambezi-hero.png", 110.0)
	print("QA_CAPTURES_DONE")
	quit(0)

func _capture_course(course_id: String, out_path: String, advance_ticks: int) -> void:
	RaceLaunchConfig.course_id = course_id
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	RaceLaunchConfig.quality_preset = QualitySettings.Preset.MEDIUM
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node3D = scene.instantiate()
	get_root().add_child(race)

	# Step forward so boats are racing downriver in action with buoys, landmarks & traffic visible.
	for _i: int in range(int(advance_ticks)):
		race.call(&"step_simulation_tick")

	for _f: int in range(8):
		await process_frame

	var img: Image = get_root().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SAVED ", out_path, " ", img.get_width(), "x", img.get_height())
	else:
		printerr("FAILED_IMAGE ", out_path)

	get_root().remove_child(race)
	race.free()
	for _k: int in range(2):
		await process_frame
