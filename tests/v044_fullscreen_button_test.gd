## Keersy River Race v0.5.0 Test Suite: Fullscreen Toggle Button
## Verifies:
##   - FullscreenToggleButton (class_name) exists on the Main Menu (desktop + mobile layouts)
##     and on the live race HUD (thames_race.tscn), right next to the SFX ON button
##   - focus_mode == FOCUS_NONE, tap-friendly non-zero size, tooltip text
##   - Toggling tracks state without errors; icon state flag flips back on second toggle
##   - Buttons never overlap the version badge / minimap
##   - MainMenu.GAME_VERSION == "v0.5.0"
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: %s" % msg)
	else:
		_fail += 1
		printerr("  FAIL: %s" % msg)

func _initialize() -> void:
	call_deferred("_run")

func _find_fs(n: Node) -> Array[FullscreenToggleButton]:
	var out: Array[FullscreenToggleButton] = []
	if n is FullscreenToggleButton:
		out.append(n as FullscreenToggleButton)
	for c: Node in n.get_children():
		out.append_array(_find_fs(c))
	return out

func _run() -> void:
	print("=== v0.5.0 Fullscreen Toggle Button Suite ===")
	_check(ClassDB.class_exists("FullscreenToggleButton") or ResourceLoader.exists("res://src/ui/fullscreen_toggle_button.gd"), "FullscreenToggleButton script exists")
	var menu_script: Script = load("res://src/ui/main_menu.gd")
	_check(str(menu_script.get_script_constant_map().get("GAME_VERSION", "")) == "v0.5.0", "MainMenu.GAME_VERSION == v0.5.0")

	for mobile: int in [0, 1]:
		menu_script.call("set_compact_mobile_override", mobile)
		var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
		get_root().add_child(menu)
		for i: int in range(3):
			await process_frame
		var btns: Array[FullscreenToggleButton] = _find_fs(menu)
		var tag: String = "Mobile" if mobile == 1 else "Desktop"
		_check(btns.size() == 1, "%s MainMenu has exactly one FullscreenToggleButton (%d)" % [tag, btns.size()])
		if btns.size() == 1:
			var b: FullscreenToggleButton = btns[0]
			_check(b.focus_mode == Control.FOCUS_NONE, "%s menu fullscreen button focus_mode == FOCUS_NONE" % tag)
			_check(b.size.x >= 40.0 and b.size.y >= 36.0, "%s menu fullscreen button tap-friendly size %s" % [tag, str(b.size)])
			_check(b.tooltip_text == "Fullscreen", "%s menu fullscreen tooltip '%s'" % [tag, b.tooltip_text])
			var vp: Rect2 = menu.get_viewport_rect()
			var br: Rect2 = b.get_global_rect()
			_check(br.end.x <= vp.end.x and br.position.x > vp.size.x * 0.7 and br.position.y < 80.0, "%s menu fullscreen button in top-right %s" % [tag, str(br)])
			var badge: Label = menu.get_node_or_null("VersionCornerBadge") as Label
			_check(badge != null and not badge.get_global_rect().intersects(br), "%s menu fullscreen button does not overlap version badge" % tag)
			_check(badge != null and badge.get_global_rect().end.x <= br.position.x, "%s version badge sits left of fullscreen button" % tag)
			var before: bool = b.is_fullscreen()
			b.toggle_fullscreen()
			var mid: bool = b.is_fullscreen()
			b.toggle_fullscreen()
			var after: bool = b.is_fullscreen()
			_check(b.toggle_count == 2 and after == before, "%s menu toggle twice returns to original state (%s -> %s -> %s)" % [tag, str(before), str(mid), str(after)])
		get_root().remove_child(menu)
		menu.free()
	menu_script.call("set_compact_mobile_override", -1)

	RaceLaunchConfig.course_id = "thames"
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	var race: Node = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
	race.set_physics_process(false)
	get_root().add_child(race)
	for i: int in range(4):
		await process_frame
	var rbtns: Array[FullscreenToggleButton] = _find_fs(race)
	_check(rbtns.size() == 1, "Race HUD has exactly one FullscreenToggleButton (%d)" % rbtns.size())
	if rbtns.size() == 1:
		var rb: FullscreenToggleButton = rbtns[0]
		_check(rb.focus_mode == Control.FOCUS_NONE, "Race fullscreen button focus_mode == FOCUS_NONE")
		_check(rb.size.x >= 40.0 and rb.size.y >= 30.0, "Race fullscreen button tap-friendly size %s" % str(rb.size))
		var mute: Button = race.find_child("MuteButton", true, false) as Button
		_check(mute != null and rb.get_parent() == mute.get_parent() and rb.get_index() == mute.get_index() + 1, "Race fullscreen button sits right next to SFX ON")
		var mm: Control = race.find_child("CourseMinimap", true, false) as Control
		_check(mm != null and not mm.get_global_rect().intersects(rb.get_global_rect()), "Race fullscreen button does not overlap minimap")
		var before2: bool = rb.is_fullscreen()
		rb.toggle_fullscreen()
		rb.toggle_fullscreen()
		_check(rb.toggle_count == 2 and rb.is_fullscreen() == before2, "Race fullscreen toggle twice returns to original state")
	get_root().remove_child(race)
	race.free()

	print("=== v0.5.0 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
