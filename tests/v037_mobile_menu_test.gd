## Keersy River Race v0.3.8 Test Suite: mobile / small-screen Main Menu layout
## + complete native browser Web Audio bypass (Godot mixer muted on Web).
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

func _font_px(c: Control) -> int:
	return c.get_theme_font_size(&"font_size")

func _make_menu(mode: int) -> Node:
	var MenuScript: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	MenuScript.call("set_compact_mobile_override", mode)
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	return menu

func _initialize() -> void:
	await process_frame
	print("=== v0.3.8 Mobile Menu & Native Web Audio Suite ===")

	print("[Detection override]")
	var MenuScript: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	var d: Node = await _make_menu(0)
	_check(d.call("is_compact_mobile_ui") == false, "Override 0 -> desktop (is_compact_mobile_ui false)")
	_check(d.call("is_mobile_layout_active") == false, "Override 0 -> desktop layout built")
	_check(d.get_node_or_null("MobileMenuScroll") == null, "Desktop layout has no mobile container")
	var dleg: Control = d.find_child("DesktopKeyboardLegend", true, false) as Control
	_check(dleg != null and dleg.visible, "Desktop keyboard legend present & visible on desktop")
	var dbadge: Label = d.get_node_or_null("VersionCornerBadge") as Label
	_check(dbadge != null and dbadge.text == "v0.3.10", "Desktop corner badge shows v0.3.8")
	root.remove_child(d)
	d.free()

	var m: Node = await _make_menu(1)
	_check(m.call("is_compact_mobile_ui") == true, "Override 1 -> mobile (is_compact_mobile_ui true)")
	_check(m.call("is_mobile_layout_active") == true, "Override 1 -> mobile layout built")
	_check(m.get_node_or_null("MobileMenuScroll") != null, "Mobile layout container MobileMenuScroll exists")
	MenuScript.call("set_compact_mobile_override", -1)
	_check(int(MenuScript.call("get_compact_mobile_override")) == -1, "Override -1 restores auto detection")

	print("[Mobile fonts & tap targets]")
	var solo: Button = m.find_child("MobilePlaySoloButton", true, false) as Button
	_check(solo != null and solo.text == "PLAY SOLO", "Mobile PLAY SOLO button exists")
	_check(solo != null and _font_px(solo) >= 28, "PLAY SOLO font >= 28 px (%d)" % (_font_px(solo) if solo else -1))
	_check(solo != null and solo.custom_minimum_size.y >= 90.0, "PLAY SOLO min height >= 90 px (%.0f)" % (solo.custom_minimum_size.y if solo else -1.0))
	var title: Label = m.find_child("MobileTitle", true, false) as Label
	_check(title != null and _font_px(title) >= 32, "Mobile title >= 32 px (%d)" % (_font_px(title) if title else -1))
	var badge: Label = m.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text == "v0.3.10" and _font_px(badge) >= 18, "Mobile version badge v0.3.10, font >= 18 px (%d)" % (_font_px(badge) if badge else -1))
	var min_course_font: int = 999
	var min_course_h: float = 9999.0
	for cid: String in [RaceLaunchConfig.COURSE_THAMES, RaceLaunchConfig.COURSE_ZAMBEZI]:
		var cb: Button = m.find_child("MobileCourse_" + cid, true, false) as Button
		_check(cb != null, "Mobile course button %s exists" % cid)
		if cb == null:
			continue
		min_course_h = minf(min_course_h, cb.custom_minimum_size.y)
		for l: Node in cb.find_children("*", "Label", true, false):
			var lt: String = (l as Label).text
			if lt.contains(RaceLaunchConfig.course_display_name(cid)):
				min_course_font = mini(min_course_font, _font_px(l as Label))
	_check(min_course_font >= 20, "Course button title font >= 20 px (%d)" % min_course_font)
	_check(min_course_h >= 68.0, "Course buttons min height >= 68 px (%.0f)" % min_course_h)
	var min_ves_font: int = 999
	var min_ves_h: float = 9999.0
	var ves_count: int = 0
	for vid: String in VesselRoster.STARTER_IDS:
		var vb: Button = m.find_child("MobileVessel_" + vid, true, false) as Button
		if vb == null:
			continue
		ves_count += 1
		min_ves_h = minf(min_ves_h, vb.size.y)
		for l: Node in vb.find_children("*", "Label", true, false):
			min_ves_font = mini(min_ves_font, _font_px(l as Label))
	_check(ves_count == 3, "3 mobile vessel cards (%d)" % ves_count)
	_check(min_ves_font >= 18, "Vessel card fonts >= 18 px (%d)" % min_ves_font)
	_check(min_ves_h >= 115.0, "Vessel cards height >= 115 px (%.0f)" % min_ves_h)
	var tiny: int = 0
	for l: Node in m.find_children("*", "Label", true, false):
		var lc: Label = l as Label
		if lc.is_visible_in_tree() and lc.text.strip_edges() != "" and _font_px(lc) < 16:
			tiny += 1
	for b: Node in m.find_children("*", "Button", true, false):
		var bc: Button = b as Button
		if bc.is_visible_in_tree() and bc.text.strip_edges() != "" and _font_px(bc) < 18:
			tiny += 1
	_check(tiny == 0, "No visible mobile label < 16 px or button < 18 px (%d found)" % tiny)

	print("[Legend hidden, multiplayer drawer]")
	_check(m.find_child("DesktopKeyboardLegend", true, false) == null, "Desktop keyboard legend not built / hidden in mobile mode")
	var hint: Control = m.find_child("MobileTouchHint", true, false) as Control
	_check(hint != null and hint.is_visible_in_tree(), "Mobile touch controls hint visible")
	var drawer: Control = m.find_child("MobileMultiplayerDrawer", true, false) as Control
	var toggle: Button = m.find_child("MobileMultiplayerToggle", true, false) as Button
	_check(drawer != null and not drawer.visible, "Multiplayer / LAN drawer starts collapsed")
	_check(toggle != null and _font_px(toggle) >= 20 and toggle.custom_minimum_size.y >= 54.0, "Multiplayer toggle legible (>= 20 px, >= 54 px tall)")
	if toggle != null:
		toggle.pressed.emit()
		await process_frame
	_check(drawer != null and drawer.visible and m.call("is_mobile_multiplayer_open") == true, "Tapping Multiplayer / LAN expands the drawer")
	var split: Button = m.find_child("MobileSplitScreenButton", true, false) as Button
	var host: Button = m.find_child("MobileHostLanButton", true, false) as Button
	var join: Button = m.find_child("MobileJoinLanButton", true, false) as Button
	var ok_mp: bool = split != null and host != null and join != null
	for b: Button in [split, host, join]:
		if b == null or _font_px(b) < 20 or b.custom_minimum_size.y < 54.0 or not b.is_visible_in_tree():
			ok_mp = false
	var ip: LineEdit = m.get("_ip_input") as LineEdit
	_check(ok_mp, "Drawer shows Split-Screen, Host LAN, Join LAN (>= 20 px font, >= 54 px tall)")
	_check(ip != null and ip.is_visible_in_tree() and _font_px(ip) >= 20, "LAN IP field visible in drawer with >= 20 px font")
	if toggle != null:
		toggle.pressed.emit()
		await process_frame
	_check(drawer != null and not drawer.visible, "Tapping again collapses the drawer")

	print("[Mobile selection & launch]")
	var zam: Button = m.find_child("MobileCourse_" + RaceLaunchConfig.COURSE_ZAMBEZI, true, false) as Button
	var duck: Button = m.find_child("MobileVessel_" + VesselRoster.RUBBER_DUCK, true, false) as Button
	if zam != null:
		zam.pressed.emit()
	if duck != null:
		duck.pressed.emit()
	await process_frame
	_check(str(m.get("_course_id")) == RaceLaunchConfig.COURSE_ZAMBEZI and RaceLaunchConfig.course_id == RaceLaunchConfig.COURSE_ZAMBEZI, "Selecting Zambezi Gorge updates course selection")
	_check(str(m.get("_p1_vessel_id")) == VesselRoster.RUBBER_DUCK and RaceLaunchConfig.p1_vessel_id == VesselRoster.RUBBER_DUCK, "Selecting Rubber Duck updates vessel selection")
	var zt: Label = null
	if zam != null:
		for l: Node in zam.find_children("*", "Label", true, false):
			if (l as Label).text.contains("Zambezi"):
				zt = l as Label
	_check(zt != null and zt.text.begins_with("✓"), "Selected Zambezi button shows the ✓ marker")
	var overlay: CanvasLayer = m.get_node_or_null("LaunchOverlay") as CanvasLayer
	_check(overlay != null and not overlay.visible, "Mobile LaunchOverlay built & hidden initially")
	var lt: Label = m.find_child("LaunchTitle", true, false) as Label
	var lm: Label = m.find_child("LaunchModeLabel", true, false) as Label
	var lv: Label = m.find_child("LaunchVesselLabel", true, false) as Label
	var ls: Label = m.find_child("LaunchStatusLabel", true, false) as Label
	var lb: ProgressBar = m.find_child("LaunchProgressBar", true, false) as ProgressBar
	_check(lt != null and _font_px(lt) >= 42, "Mobile launch title >= 42 px")
	_check(lm != null and _font_px(lm) >= 28, "Mobile launch mode/course >= 28 px (%d)" % (_font_px(lm) if lm else -1))
	_check(lv != null and _font_px(lv) >= 24, "Mobile launch vessel >= 24 px (%d)" % (_font_px(lv) if lv else -1))
	_check(ls != null and _font_px(ls) >= 20, "Mobile launch status >= 20 px (%d)" % (_font_px(ls) if ls else -1))
	_check(lb != null and lb.custom_minimum_size.y >= 22.0, "Mobile launch progress bar >= 22 px tall")
	if solo != null:
		solo.pressed.emit()
	await process_frame
	_check(overlay != null and overlay.visible and m.get("_is_launching") == true, "PLAY SOLO shows the enlarged mobile launch screen")
	_check(lm != null and lm.text.contains("Solo Race") and lm.text.contains("Zambezi Gorge"), "Launch screen shows Solo Race — Zambezi Gorge ('%s')" % (lm.text if lm else ""))
	_check(lv != null and lv.text.contains("Rubber Duck"), "Launch screen shows Rubber Duck ('%s')" % (lv.text if lv else ""))
	_check(solo != null and solo.disabled, "PLAY SOLO disabled during launch (double-tap guard)")
	for _f: int in range(6):
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/thames_race.tscn", "Mobile launch swaps to the race scene")
	if current_scene != null:
		var cs: Node = current_scene
		current_scene = null
		cs.queue_free()
		await process_frame

	await _test_web_audio_bypass()

	print("=== v0.3.8 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _drive(sfx: SfxManager, frames: int, speed: float = 6.0) -> void:
	var st: VesselState = VesselState.new()
	st.speed = speed
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	for _i: int in range(frames):
		sfx.update_ambience(1.0 / 60.0, st, field)

func _godot_players_playing(sfx: SfxManager) -> int:
	var n: int = 0
	for c: Node in sfx.get_children():
		if c is AudioStreamPlayer and (c as AudioStreamPlayer).playing:
			n += 1
	return n

func _is_mp3(path: String) -> bool:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() < 100:
		return false
	var id3: bool = bytes.slice(0, 3).get_string_from_ascii() == "ID3"
	var sync: bool = bytes[0] == 0xFF and (bytes[1] & 0xE0) == 0xE0
	return id3 or sync

func _test_web_audio_bypass() -> void:
	print("[Native browser Web Audio bypass - web/sfx/*.mp3]")
	var names: Array[String] = []
	names.append_array(SfxManager.LOOP_NAMES)
	names.append_array(SfxManager.ONE_SHOT_NAMES)
	var missing: Array[String] = []
	var bad: Array[String] = []
	for nm: String in names:
		var p: String = "res://web/sfx/%s.mp3" % nm
		if not FileAccess.file_exists(p):
			missing.append(nm)
		elif not _is_mp3(p):
			bad.append(nm)
	_check(missing.is_empty(), "All %d SFX have web/sfx/<name>.mp3 (missing: %s)" % [names.size(), str(missing)])
	_check(bad.is_empty(), "All web/sfx MP3s have a valid MP3 header (bad: %s)" % str(bad))
	_check(_is_mp3("res://web/sfx/river_ambience.mp3") and _is_mp3("res://web/river_ambience.mp3"), "Sample 4 brook MP3 present at web/sfx/river_ambience.mp3 and web/river_ambience.mp3")

	var src: String = FileAccess.get_file_as_string("res://src/audio/sfx_manager.gd")
	_check(src.contains("window.__keersyAudio") and src.contains("AudioContext") and src.contains("decodeAudioData") and src.contains("./sfx/"), "Browser helper window.__keersyAudio uses AudioContext + decodeAudioData from ./sfx/")
	_check(src.contains("createBufferSource") and src.contains("src.loop=true"), "Browser loops use gapless AudioBufferSourceNode (loop=true)")

	# Web path
	var w: SfxManager = SfxManager.new()
	root.add_child(w)
	w.ensure_initialized()
	w.set_native_web_brook_override(1)
	_check(w.call("_use_native_web_audio") == true, "Web path active (override 1)")
	_check(AudioServer.is_bus_mute(0), "Web path: Godot AudioServer Master bus is muted")
	_check(w.is_godot_audio_bypassed_for_web(), "Web path: is_godot_audio_bypassed_for_web() true")
	w.unlock_audio()
	_drive(w, 120)
	for nm: String in ["paddle_stroke", "splash_big", "boat_bump", "boat_ram", "boost_whoosh", "countdown_go"]:
		w.play(nm, 1.2)
	w.play_paddle_stroke(1.2)
	w.play_splash_for_landing(5.0, 12.0)
	# Force hazard levels high to try to start hazard loops.
	w.set("_loop_levels", {"river_ambience": 0.2, "rapids_roar": 0.15, "waterfall_roar": 0.8, "whirlpool_swirl": 0.15, "underwater_loop": 0.6})
	w.call("_apply_loop_volumes")
	w.call("_sync_loop_playback")
	_check(_godot_players_playing(w) == 0, "Web path: zero Godot AudioStreamPlayers playing (loops + one-shots)")
	_check(w.get_web_oneshot_request_count() >= 8, "Web path: one-shots routed to browser audio (%d)" % w.get_web_oneshot_request_count())
	_check(w.get_web_godot_play_blocked_count() == w.get_web_oneshot_request_count(), "Web path: every one-shot skipped Godot play()")
	_check(w.is_native_web_brook_playing(), "Web path: browser brook playing while racing")
	_check(w.is_web_loop_active("waterfall_roar") and w.is_web_loop_active("underwater_loop"), "Web path: audible hazard loops routed to browser audio")
	_check(AudioServer.is_bus_mute(0), "Web path: Master bus still muted after playback")
	w.set_muted(true)
	_check(AudioServer.is_bus_mute(0) and not w.is_native_web_brook_playing(), "Web path: mute keeps Godot muted & stops browser brook")
	w.set_muted(false)
	_check(AudioServer.is_bus_mute(0), "Web path: unmute does NOT unmute Godot's mixer")
	_drive(w, 60)
	_check(w.is_native_web_brook_playing(), "Web path: brook resumes after unmute")
	w.stop_background()
	_check(not w.is_native_web_brook_playing() and not w.is_web_loop_active("waterfall_roar"), "Web path: stop_background stops all browser loops")
	_check(_godot_players_playing(w) == 0, "Web path: still zero Godot players playing at end")
	root.remove_child(w)
	w.free()

	# Desktop path
	var dd: SfxManager = SfxManager.new()
	root.add_child(dd)
	dd.ensure_initialized()
	dd.set_native_web_brook_override(0)
	_check(not AudioServer.is_bus_mute(0), "Desktop path: Godot Master bus unmuted")
	_drive(dd, 90)
	_check(dd.is_loop_playing("river_ambience"), "Desktop path: Godot river_ambience loop plays as before")
	dd.play("boat_bump", 1.0)
	_check(dd.get_web_oneshot_request_count() == 0, "Desktop path: one-shots use Godot players")
	root.remove_child(dd)
	dd.free()
	AudioServer.set_bus_mute(0, false)
	await process_frame
