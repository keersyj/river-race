## Keersy River Race v0.3.8 Test Suite: race launch / loading screen on the Main Menu
## + native browser HTML5 <audio> Sample 4 brook on Web.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: " + msg)
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _initialize() -> void:
	await process_frame
	print("=== v0.3.8 Launch Screen Suite ===")
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	await process_frame

	print("[LaunchOverlay built & hidden initially]")
	var overlay: CanvasLayer = menu.get_node_or_null("LaunchOverlay") as CanvasLayer
	_check(overlay != null, "MainMenu builds LaunchOverlay")
	_check(overlay != null and overlay.visible == false, "LaunchOverlay initially hidden")
	_check(menu.get("_is_launching") == false, "_is_launching starts false")
	var backdrop: ColorRect = overlay.get_node_or_null("LaunchBackdrop") as ColorRect if overlay != null else null
	_check(backdrop != null and backdrop.mouse_filter == Control.MOUSE_FILTER_STOP, "Launch backdrop blocks mouse clicks (MOUSE_FILTER_STOP)")

	print("[Main Menu v0.3.8 Badge]")
	var badge: Label = menu.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.contains("v0.3.10"), "MainMenu corner version badge shows v0.3.10")
	var sub_ok: bool = false
	for n: Node in menu.find_children("*", "Label", true, false):
		if (n as Label).text.begins_with("v0.3.10  •"):
			sub_ok = true
	_check(sub_ok, "MainMenu subtitle shows v0.3.10")

	print("[show_launch_screen]")
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_ZAMBEZI
	menu.call("_select_course", RaceLaunchConfig.COURSE_ZAMBEZI)
	menu.call("_select_vessel", VesselRoster.RUBBER_DUCK)
	var first: bool = menu.call("show_launch_screen", "Solo Race")
	_check(first == true, "First show_launch_screen accepted")
	_check(overlay != null and overlay.visible == true, "LaunchOverlay visible after show_launch_screen")
	_check(menu.get("_is_launching") == true, "_is_launching set true")
	var mode_lbl: Label = menu.find_child("LaunchModeLabel", true, false) as Label
	var ves_lbl: Label = menu.find_child("LaunchVesselLabel", true, false) as Label
	var st_lbl: Label = menu.find_child("LaunchStatusLabel", true, false) as Label
	_check(mode_lbl != null and mode_lbl.text.contains("Solo Race") and mode_lbl.text.contains("Zambezi Gorge"), "Mode label shows mode & course: '%s'" % (mode_lbl.text if mode_lbl else "<null>"))
	_check(ves_lbl != null and ves_lbl.text.contains("Rubber Duck"), "Vessel label shows chosen vessel: '%s'" % (ves_lbl.text if ves_lbl else "<null>"))
	_check(st_lbl != null and st_lbl.text.contains("Opening course"), "Status text explains the build: '%s'" % (st_lbl.text if st_lbl else "<null>"))
	var title: Label = menu.find_child("LaunchTitle", true, false) as Label
	_check(title != null and title.text == "KEERSY RIVER RACE", "Launch title KEERSY RIVER RACE")
	_check(menu.find_child("LaunchProgressBar", true, false) is ProgressBar, "Launch progress bar present")

	print("[Double-launch guard]")
	var second: bool = menu.call("show_launch_screen", "Solo Race")
	_check(second == false, "Second show_launch_screen rejected while launching")
	menu.set("_is_launching", true)
	menu.call("_launch_mode", RaceLaunchConfig.PlayMode.SOLO)
	_check(current_scene == null or not str(current_scene.scene_file_path).contains("thames_race"), "_launch_mode ignored while already launching (no scene swap)")
	_check(overlay.visible == true, "Overlay stays visible after duplicate trigger")
	var btns: Array = menu.get("_launch_buttons")
	var all_dis: bool = btns.size() == 4
	for b: Variant in btns:
		if not (b as Button).disabled:
			all_dis = false
	_check(all_dis, "All 4 play-mode buttons disabled during launch (%d buttons)" % btns.size())

	print("[Async launch path source check]")
	var src: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	var body: String = src.substr(src.find("func _launch_mode("))
	var i_show: int = body.find("show_launch_screen(")
	var i_aw1: int = body.find("await get_tree().process_frame")
	var i_aw2: int = body.find("await get_tree().process_frame", i_aw1 + 1)
	var i_chg: int = body.find("change_scene_to_file(")
	_check(i_show >= 0 and i_aw1 > i_show and i_aw2 > i_aw1 and i_chg > i_aw2, "_launch_mode shows overlay, yields 2 frames, then changes scene")

	menu.call("hide_launch_screen")
	_check(overlay.visible == false and menu.get("_is_launching") == false, "hide_launch_screen resets overlay & guard")

	print("[Real launch swaps to race scene after overlay]")
	menu.call("_select_course", RaceLaunchConfig.COURSE_THAMES)
	menu.call("_launch_mode", RaceLaunchConfig.PlayMode.SOLO)
	_check(overlay.visible == true and menu.get("_is_launching") == true, "Overlay shown immediately on Play Solo")
	for _f: int in range(6):
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/thames_race.tscn", "Race scene loaded after launch (scene=%s)" % (current_scene.scene_file_path if current_scene else "<null>"))

	await _test_native_web_brook()

	print("=== v0.3.8 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _drive_river(sfx: SfxManager, frames: int) -> void:
	var st: VesselState = VesselState.new()
	st.speed = 6.0
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	for _i: int in range(frames):
		sfx.update_ambience(1.0 / 60.0, st, field)

func _test_native_web_brook() -> void:
	print("[Native browser HTML5 brook on Web - web/river_ambience.mp3]")
	var path: String = "res://web/river_ambience.mp3"
	_check(FileAccess.file_exists(path), "web/river_ambience.mp3 exists")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_check(bytes.size() > 100000, "MP3 is non-empty (%d bytes)" % bytes.size())
	var id3: bool = bytes.size() > 3 and bytes.slice(0, 3).get_string_from_ascii() == "ID3"
	var sync: bool = bytes.size() > 2 and bytes[0] == 0xFF and (bytes[1] & 0xE0) == 0xE0
	_check(id3 or sync, "MP3 header valid (ID3=%s frame_sync=%s)" % [id3, sync])

	var src: String = FileAccess.get_file_as_string("res://src/audio/sfx_manager.gd")
	_check(src.contains("func _use_native_web_brook() -> bool:") and src.contains("OS.has_feature(\"web\")"), "SfxManager exposes _use_native_web_brook() gated on OS web feature")
	_check(src.contains("window.__keersyBrookAudio") and src.contains("JavaScriptBridge.eval") and src.contains("./river_ambience.mp3"), "Native brook bridge drives window.__keersyBrookAudio (./river_ambience.mp3) via JavaScriptBridge")

	# Desktop / native path (override off): Godot AudioStreamPlayer plays the brook as before.
	var d: SfxManager = SfxManager.new()
	root.add_child(d)
	d.ensure_initialized()
	d.set_native_web_brook_override(0)
	_check(d.call("_use_native_web_brook") == false, "Override 0 -> desktop Godot player path")
	_drive_river(d, 90)
	_check(d.is_loop_playing("river_ambience"), "Desktop path: Godot river_ambience loop plays while racing")
	_check(d.get_native_web_brook_eval_count() == 0 and not d.is_native_web_brook_playing(), "Desktop path: no native browser brook activity")
	d.queue_free()

	# Web path (override on): Godot brook player stays stopped; native <audio> singleton is driven.
	var w: SfxManager = SfxManager.new()
	root.add_child(w)
	w.ensure_initialized()
	w.set_native_web_brook_override(1)
	_check(w.call("_use_native_web_brook") == true, "Override 1 -> native browser brook path")
	w.unlock_audio()
	_drive_river(w, 120)
	var gp: AudioStreamPlayer = w.get_node_or_null("Loop_river_ambience") as AudioStreamPlayer
	_check(gp != null and not gp.playing, "Web path: Godot river_ambience AudioStreamPlayer stays stopped")
	_check(gp != null and gp.volume_db <= -79.0, "Web path: Godot river_ambience player kept at -80 dB (%.1f dB)" % (gp.volume_db if gp else 0.0))
	_check(w.is_native_web_brook_playing() and w.is_river_ambience_loop_playing(), "Web path: native browser brook playing while racing")
	var vol: float = w.get_native_web_brook_volume()
	_check(vol >= 0.55 and vol <= 0.70, "Web path: native brook volume follows Sample 4 level (%.3f)" % vol)
	var c0: int = w.get_native_web_brook_eval_count()
	_drive_river(w, 120)
	var c1: int = w.get_native_web_brook_eval_count()
	_check(c1 - c0 <= 3, "Web path: JavaScriptBridge volume updates throttled (%d calls over 120 frames)" % (c1 - c0))
	var hazards_idle: bool = true
	for nm: String in ["rapids_roar", "waterfall_roar", "whirlpool_swirl", "underwater_loop"]:
		if w.is_loop_playing(nm):
			hazards_idle = false
	_check(hazards_idle, "Web path: hazard loops idle while cruising the Thames")
	w.set_muted(true)
	_check(not w.is_native_web_brook_playing(), "Web path: mute pauses native browser brook")
	w.set_muted(false)
	_drive_river(w, 60)
	_check(w.is_native_web_brook_playing(), "Web path: unmute resumes native browser brook")
	w.stop_background()
	_check(not w.is_native_web_brook_playing(), "Web path: stop_background pauses native browser brook")
	_drive_river(w, 30)
	w.get_parent().remove_child(w)
	_check(not w.is_native_web_brook_playing(), "Web path: leaving the race pauses native browser brook")
	w.free()
	await process_frame
