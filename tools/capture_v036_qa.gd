extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	await process_frame
	menu.call("_select_vessel", VesselRoster.RUBBER_DUCK)
	menu.call("_select_course", RaceLaunchConfig.COURSE_THAMES)
	menu.call("show_launch_screen", "Solo Race")
	for _f: int in range(24):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v036-launch-screen.png")
	print("saved")
	quit(0)
