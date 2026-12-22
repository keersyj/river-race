extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "menu"
	var out: String = args[1] if args.size() > 1 else "/workspace/v037-mobile-menu.png"
	var MenuScript: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	MenuScript.call("set_compact_mobile_override", 0 if mode.begins_with("desktop") else 1)
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	await process_frame
	menu.call("_select_vessel", VesselRoster.RUBBER_DUCK)
	menu.call("_select_course", RaceLaunchConfig.COURSE_THAMES)
	if mode.contains("mp"):
		menu.call("set_mobile_multiplayer_open", true)
	if mode.contains("launch"):
		menu.call("show_launch_screen", "Solo Race")
	for _f: int in range(20):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out, " mobile=", menu.call("is_mobile_layout_active"))
	quit(0)
