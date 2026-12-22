## Keersy River Race v0.3.5 Test Suite:
## Continuous river_ambience noise loop retired; gentle discrete "splish... splash..."
## background scheduler; gentle lap WAVs clean; Web audio output latency configured.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _initialize() -> void:
	print("=== v0.3.5 Gentle Splish-Splash Background Audio Suite ===")
	_test_gentle_wavs()
	_test_no_continuous_river_loop_on_thames()
	_test_scheduler_fires_laps()
	_test_web_audio_latency()
	_test_menu_version()
	print("=== v0.3.5 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _load_pcm(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var bytes: PackedByteArray = f.get_buffer(f.get_length())
	var out: Dictionary = {"bits": 0, "channels": 0, "rate": 0, "samples": PackedInt32Array()}
	var pos: int = 12
	while pos + 8 <= bytes.size():
		var cid: String = bytes.slice(pos, pos + 4).get_string_from_ascii()
		var clen: int = bytes.decode_u32(pos + 4)
		if cid == "fmt ":
			out["channels"] = bytes.decode_u16(pos + 10)
			out["rate"] = bytes.decode_u32(pos + 12)
			out["bits"] = bytes.decode_u16(pos + 22)
		elif cid == "data":
			var smp: PackedInt32Array = PackedInt32Array()
			var i: int = pos + 8
			var end: int = mini(pos + 8 + clen, bytes.size())
			while i + 1 < end:
				smp.append(bytes.decode_s16(i))
				i += 2
			out["samples"] = smp
		pos += 8 + clen + (clen & 1)
	return out

func _test_gentle_wavs() -> void:
	print("[Gentle splish-splash WAV assets]")
	for nm: String in SfxManager.GENTLE_LAP_NAMES:
		var path: String = SfxManager.SFX_DIR + nm + ".wav"
		_check(FileAccess.file_exists(path), "Gentle lap WAV exists: " + path)
		var wav: AudioStreamWAV = load(path) as AudioStreamWAV
		if wav == null and FileAccess.file_exists(path):
			wav = AudioStreamWAV.load_from_file(path)
		_check(wav != null, "Gentle lap WAV loads as AudioStreamWAV: " + nm)
		var pcm: Dictionary = _load_pcm(path)
		var smp: PackedInt32Array = pcm.get("samples", PackedInt32Array())
		if smp.is_empty():
			_check(false, "Could not read PCM samples: " + nm)
			continue
		_check(int(pcm["bits"]) == 16, "%s is 16-bit PCM" % nm)
		var dur: float = float(smp.size()) / float(pcm["rate"])
		_check(dur >= 0.20 and dur <= 0.48, "%s duration %.2fs within 0.20-0.48s" % [nm, dur])
		var peak: int = 0
		var sum: float = 0.0
		for v: int in smp:
			peak = maxi(peak, absi(v))
			sum += float(v)
		var peak_lin: float = float(peak) / 32767.0
		_check(peak_lin > 0.30 and peak_lin < 0.85, "%s peak %.3f modest (no clipping)" % [nm, peak_lin])
		_check(absi(smp[0]) == 0 and absi(smp[smp.size() - 1]) == 0, "%s starts and ends at exactly 0 (click-free)" % nm)
		_check(absf(sum / float(smp.size())) / 32767.0 < 0.002, "%s has ~zero DC offset" % nm)

func _test_no_continuous_river_loop_on_thames() -> void:
	print("[The Thames: zero continuous noise loops while cruising]")
	var sfx: SfxManager = SfxManager.new()
	root.add_child(sfx)
	_check(not SfxManager.LOOP_NAMES.has("river_ambience"), "river_ambience is not in the playable LOOP_NAMES")
	_check(sfx.get_node_or_null("Loop_river_ambience") == null, "No Loop_river_ambience player is created")
	_check(sfx.has_stream("river_ambience"), "river_ambience asset still loads (compatibility)")
	for nm: String in SfxManager.GENTLE_LAP_NAMES:
		_check(sfx.has_stream(nm), "SfxManager loaded gentle lap stream: " + nm)
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var st: VesselState = VesselState.new()
	st.speed = 12.0
	st.progress_s = 200.0
	st.position = tf.point_at(200.0, 0.0)
	for _i: int in range(60):
		sfx.update_ambience(1.0 / 60.0, st, tf)
	_check(float(sfx.get_ambience_levels().get("river_ambience", -1.0)) == 0.0, "river_ambience level stays 0 on The Thames")
	_check(not sfx.is_river_ambience_loop_playing(), "river_ambience continuous loop is NOT playing")
	_check(sfx.get_playing_loop_names().is_empty(), "Zero continuous loops playing on The Thames (playing=%s)" % str(sfx.get_playing_loop_names()))
	_check(sfx.is_gentle_lap_scheduler_active(), "Gentle discrete splish-splash scheduler is active during racing")
	sfx.queue_free()

func _test_scheduler_fires_laps() -> void:
	print("[Gentle splish-splash scheduler cadence]")
	var sfx: SfxManager = SfxManager.new()
	root.add_child(sfx)
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var st: VesselState = VesselState.new()
	st.speed = 10.0
	# Before racing starts (menus) the scheduler is inactive -> silent.
	for _i: int in range(180):
		sfx._tick_gentle_laps(1.0 / 60.0)
	_check(sfx.get_gentle_lap_fire_count() == 0, "No background laps before racing / in menus")
	sfx.update_ambience(0.016, st, tf)
	var seen: Dictionary = {}
	var prev_count: int = 0
	var times: Array[float] = []
	var t: float = 0.0
	for _i: int in range(60 * 12):
		sfx.update_ambience(1.0 / 60.0, st, tf)
		sfx._tick_gentle_laps(1.0 / 60.0)
		t += 1.0 / 60.0
		var c: int = sfx.get_gentle_lap_fire_count()
		if c > prev_count:
			times.append(t)
			seen[sfx.get_last_gentle_lap_name()] = true
			prev_count = c
	_check(times.size() >= 9 and times.size() <= 24, "Scheduler fired %d gentle laps in 12 s (expect ~10-20)" % times.size())
	_check(seen.size() >= 3, "Scheduler varies between gentle splish/splash clips (%d distinct)" % seen.size())
	var ok_names: bool = true
	for k: String in seen.keys():
		if not SfxManager.GENTLE_LAP_NAMES.has(k):
			ok_names = false
	_check(ok_names, "Every scheduled background clip is a gentle splish/splash lap")
	var gaps_ok: bool = true
	for i: int in range(1, times.size()):
		var g: float = times[i] - times[i - 1]
		if g < 0.45 or g > 1.32:
			gaps_ok = false
	_check(gaps_ok, "Gaps between laps stay natural (~0.55-1.15 s with jitter)")
	# Muting silences the background.
	sfx.set_muted(true)
	var before: int = sfx.get_gentle_lap_fire_count()
	for _i: int in range(180):
		sfx._tick_gentle_laps(1.0 / 60.0)
	_check(sfx.get_gentle_lap_fire_count() == before, "Muted: no background laps fire")
	sfx.set_muted(false)
	sfx.queue_free()

func _test_web_audio_latency() -> void:
	print("[Web audio output latency buffer]")
	_check(ProjectSettings.has_setting("audio/driver/output_latency.web"), "project.godot sets audio/driver/output_latency.web")
	var lat: int = int(ProjectSettings.get_setting("audio/driver/output_latency.web", 0))
	_check(lat >= 100, "audio/driver/output_latency.web >= 100 ms (got %d)" % lat)

func _test_menu_version() -> void:
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	if menu.get_node_or_null("VersionCornerBadge") == null and menu.has_method(&"_ready"):
		menu.call(&"_ready")
	var badge: Label = menu.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.contains("v0.3.5"), "MainMenu corner version badge shows v0.3.5")
	menu.free()
