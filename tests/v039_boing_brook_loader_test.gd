## Keersy River Race v0.3.9: continuous "boing" (synthesized paddle_stroke) replaced by a soft real
## water splish; Sample 4 brook loudness-normalised and clearly audible (> -20 dBFS effective);
## staged determinate launch progress reaches 100% through distinct intermediate stages.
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

## Minimal RIFF/WAVE reader -> mono float samples.
func _read_wav(path: String) -> Dictionary:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var out: Dictionary = {"ok": false, "samples": PackedFloat32Array(), "sr": 0}
	if bytes.size() < 44:
		return out
	var pos: int = 12
	var ch: int = 1
	var bits: int = 16
	var sr: int = 44100
	while pos + 8 <= bytes.size():
		var cid: String = bytes.slice(pos, pos + 4).get_string_from_ascii()
		var clen: int = bytes.decode_u32(pos + 4)
		if cid == "fmt ":
			ch = bytes.decode_u16(pos + 10)
			sr = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
		elif cid == "data":
			var n: int = clen / 2
			var s: PackedFloat32Array = PackedFloat32Array()
			s.resize(n / ch)
			for i: int in range(n / ch):
				s[i] = float(bytes.decode_s16(pos + 8 + i * ch * 2)) / 32768.0
			out["samples"] = s
			out["sr"] = sr
			out["bits"] = bits
			out["ok"] = true
			break
		pos += 8 + clen + (clen & 1)
	return out

func _rms_db(s: PackedFloat32Array) -> float:
	var acc: float = 0.0
	for v: float in s:
		acc += v * v
	return linear_to_db(sqrt(acc / maxf(float(s.size()), 1.0)))

func _peak_db(s: PackedFloat32Array) -> float:
	var p: float = 0.0
	for v: float in s:
		p = maxf(p, absf(v))
	return linear_to_db(p)

## Tonality: strongest spectral peak (Goertzel scan 300-2500 Hz) relative to the median band energy.
func _tonality_db(s: PackedFloat32Array, sr: int) -> float:
	var n: int = s.size()
	var mags: Array[float] = []
	var best: float = 0.0
	var f: float = 300.0
	while f <= 2500.0:
		var re: float = 0.0
		var im: float = 0.0
		for i: int in range(n):
			var w: float = 0.5 - 0.5 * cos(TAU * float(i) / float(n))
			var a: float = TAU * f * float(i) / float(sr)
			re += s[i] * w * cos(a)
			im -= s[i] * w * sin(a)
		var m: float = re * re + im * im
		mags.append(m)
		best = maxf(best, m)
		f += 25.0
	mags.sort()
	var med: float = mags[mags.size() / 2]
	return 10.0 * log(best / maxf(med, 1e-20)) / log(10.0)

func _initialize() -> void:
	await process_frame
	print("=== v0.3.9 Boing / Brook / Loader Suite ===")

	print("[1] paddle_stroke is a soft real water splish, not a tonal boing]")
	var ps: Dictionary = _read_wav("res://assets/sfx/paddle_stroke.wav")
	_check(bool(ps["ok"]), "paddle_stroke.wav readable")
	var pss: PackedFloat32Array = ps["samples"]
	var ps_dur: float = float(pss.size()) / float(ps["sr"])
	var ps_ton: float = _tonality_db(pss, int(ps["sr"]))
	print("  paddle_stroke: dur=%.3f s rms=%.1f dB peak=%.1f dB tonality=%.1f dB" % [ps_dur, _rms_db(pss), _peak_db(pss), ps_ton])
	_check(ps_dur >= 0.2 and ps_dur <= 0.4, "paddle_stroke is a short splash (%.3f s)" % ps_dur)
	_check(ps_ton < 45.0, "paddle_stroke has no strong tonal / bubble-chirp 'boing' component (tonality %.1f dB < 45)" % ps_ton)
	_check(_peak_db(pss) <= -2.0, "paddle_stroke peak kept gentle (<= -2 dBFS, got %.1f)" % _peak_db(pss))
	var mgr_src: String = FileAccess.get_file_as_string("res://src/audio/sfx_manager.gd")
	_check(mgr_src.contains("const PADDLE_STROKE_LEVEL: float = 0.42"), "Paddle stroke default level is gentle (0.42)")

	print("[2] Sample 4 brook clearly audible]")
	var rb: Dictionary = _read_wav("res://assets/sfx/river_ambience.wav")
	var rbs: PackedFloat32Array = rb["samples"]
	var rb_rms: float = _rms_db(rbs)
	var rb_peak: float = _peak_db(rbs)
	var rb_dur: float = float(rbs.size()) / float(rb["sr"])
	print("  river_ambience.wav: dur=%.2f s rms=%.1f dB peak=%.1f dB" % [rb_dur, rb_rms, rb_peak])
	_check(rb_dur > 9.5 and rb_dur < 10.5, "river_ambience is still the 10 s Sample 4 loop (%.2f s)" % rb_dur)
	_check(rb_rms >= -17.0, "river_ambience loudness-normalised (RMS %.1f dBFS >= -17; v0.3.8 was -25.9)" % rb_rms)
	_check(rb_peak <= -2.0, "river_ambience unclipped (peak %.1f dBFS)" % rb_peak)
	var wrap: float = absf(rbs[0] - rbs[rbs.size() - 1])
	_check(wrap < 0.08, "river_ambience loop seam stays continuous (wrap step %.4f)" % wrap)
	_check(FileAccess.file_exists("res://web/sfx/river_ambience.mp3") and FileAccess.file_exists("res://web/river_ambience.mp3"), "Web brook MP3s present (sfx/ and next to index.html)")

	for course: String in ["thames", "zambezi"]:
		print("[3] Solo racing on %s: staged launch + brook level + no boing/bump spam]" % course)
		RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_ZAMBEZI if course == "zambezi" else RaceLaunchConfig.COURSE_THAMES
		RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
		# Fake the Main Menu hand-off: a LaunchOverlay on the root with the anim script.
		var ov: CanvasLayer = CanvasLayer.new()
		ov.name = "LaunchOverlay"
		var bar: ProgressBar = ProgressBar.new()
		bar.name = "LaunchProgressBar"
		bar.max_value = 100.0
		bar.value = 15.0
		ov.add_child(bar)
		var lbl: Label = Label.new()
		lbl.name = "LaunchStatusLabel"
		ov.add_child(lbl)
		ov.set_script(load("res://src/ui/launch_overlay_anim.gd"))
		root.add_child(ov)
		var race: Node = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
		root.add_child(race)
		var seen: Array[float] = []
		var frames: int = 0
		while frames < 900:
			await process_frame
			frames += 1
			if is_instance_valid(ov) and not ov.is_queued_for_deletion():
				var v: float = bar.value
				if seen.is_empty() or absf(seen[-1] - v) > 0.5:
					seen.append(v)
			if bool(race.get("race_built")):
				break
		var log: Array = race.get("launch_progress_log")
		print("  requested stages: ", log)
		print("  observed bar values: ", seen)
		_check(bool(race.get("race_built")), "%s: staged race build finished" % course)
		_check(log.has(35.0) and log.has(60.0) and log.has(80.0) and log.has(95.0) and log.has(100.0), "%s: launch requests 35/60/80/95/100 stages" % course)
		var distinct: Dictionary = {}
		var reached_100: bool = false
		for v: float in seen:
			distinct[int(round(v / 5.0))] = true
			if v >= 99.5:
				reached_100 = true
		_check(reached_100, "%s: progress bar reaches 100%%" % course)
		_check(distinct.size() >= 4, "%s: progress bar shows distinct intermediate values (%d distinct, not stuck)" % [course, distinct.size()])
		for _i: int in range(3):
			await process_frame
		_check(not is_instance_valid(ov) or ov.is_queued_for_deletion(), "%s: launch overlay removed after 100%%" % course)

		var sfx: SfxManager = race.get("sfx_manager")
		for _i: int in range(30):
			await physics_frame
		var lv: Dictionary = sfx.get_ambience_levels()
		var rl: float = float(lv.get("river_ambience", 0.0))
		var eff: float = rb_rms + linear_to_db(maxf(rl, 0.0001))
		print("  %s river_ambience gain=%.3f -> effective RMS %.1f dBFS" % [course, rl, eff])
		_check(rl >= 0.55, "%s: river_ambience played at audible gain (%.3f >= 0.55)" % [course, rl])
		_check(eff > -20.0, "%s: river_ambience effective loudness %.1f dBFS is clearly above -20 dBFS" % [course, eff])
		_check(sfx.is_river_ambience_loop_playing(), "%s: river_ambience loop playing" % course)

		# ~15 s of normal Solo racing with the player paddling.
		var p0: int = sfx.get_play_request_count()
		sfx.play_name_counts.clear()
		var key_down: InputEventKey = InputEventKey.new()
		key_down.physical_keycode = KEY_UP
		key_down.keycode = KEY_UP
		key_down.pressed = true
		Input.parse_input_event(key_down)
		Input.flush_buffered_events()
		for _i: int in range(900):
			await physics_frame
		var key_up: InputEventKey = InputEventKey.new()
		key_up.physical_keycode = KEY_UP
		key_up.keycode = KEY_UP
		key_up.pressed = false
		Input.parse_input_event(key_up)
		Input.flush_buffered_events()
		var plays: int = sfx.get_play_request_count() - p0
		var states: Dictionary = race.get("states")
		var paddling: bool = states.has(1) and bool((states[1] as VesselState).is_paddling)
		print("  names: ", sfx.play_name_counts)
		print("  %s: %d SFX play() calls over 900 ticks (player paddling=%s)" % [course, plays, str(paddling)])
		_check(plays <= 60, "%s: no continuous boing/bump spam during normal Solo racing (%d plays in 15 s)" % [course, plays])
		race.queue_free()
		if is_instance_valid(ov):
			ov.queue_free()
		await process_frame
		await process_frame

	print("=== v0.3.9 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
