## Keersy River Race v0.3.5 Test Suite:
## 1. river_ambience.wav = real recorded CC0 babbling brook (Greg's Sample 4), 16-bit 44.1 kHz mono, unclipped, seamless loop.
## 2. Calm Thames cruising: idle hazard loops are NOT playing; river_ambience plays at constant pitch_scale 1.0.
## 3. project.godot sets audio/driver/output_latency.web=100.
## 4. Rubber Duck rowing blade sweeps BACKWARD (+Z, toward stern) during the submerged (lowest Y) part of the stroke.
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
	print("=== v0.3.5 Sample 4 Babbling Brook Audio & Duck Rowing Direction Suite ===")
	_test_river_ambience_wav()
	_test_loop_playback()
	_test_web_latency()
	_test_duck_rowing_direction()
	print("=== v0.3.5 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_river_ambience_wav() -> void:
	print("[river_ambience.wav - CC0 Sample 4 babbling brook loop]")
	var path: String = "res://assets/sfx/river_ambience.wav"
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_check(bytes.size() > 44, "river_ambience.wav exists (%d bytes)" % bytes.size())
	if bytes.size() <= 44:
		return
	_check(bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WAVE", "RIFF/WAVE header")
	# Walk chunks to find fmt and data.
	var pos: int = 12
	var fmt: int = 0
	var ch: int = 0
	var sr: int = 0
	var bits: int = 0
	var data_off: int = -1
	var data_len: int = 0
	while pos + 8 <= bytes.size():
		var cid: String = bytes.slice(pos, pos + 4).get_string_from_ascii()
		var clen: int = bytes.decode_u32(pos + 4)
		if cid == "fmt ":
			fmt = bytes.decode_u16(pos + 8)
			ch = bytes.decode_u16(pos + 10)
			sr = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
		elif cid == "data":
			data_off = pos + 8
			data_len = clen
			break
		pos += 8 + clen + (clen & 1)
	_check(fmt == 1 and ch == 1 and sr == 44100 and bits == 16, "PCM 16-bit mono 44100 Hz (fmt=%d ch=%d sr=%d bits=%d)" % [fmt, ch, sr, bits])
	var n: int = data_len / 2
	_check(n >= 44100 * 8, "Loop is a long seamless loop (%.1f s)" % (float(n) / 44100.0))
	var peak: int = 0
	var sum: float = 0.0
	var max_step: int = 0
	var prev: int = 0
	for i: int in range(n):
		var v: int = bytes.decode_s16(data_off + i * 2)
		peak = maxi(peak, absi(v))
		sum += float(v)
		if i > 0:
			max_step = maxi(max_step, absi(v - prev))
		prev = v
	_check(peak < 32767, "Unclipped (peak=%d, %.2f dBFS)" % [peak, linear_to_db(float(peak) / 32767.0)])
	_check(peak > 8000, "Not silent (peak=%d)" % peak)
	var dc: float = sum / float(maxi(n, 1)) / 32767.0
	_check(absf(dc) < 0.002, "DC offset ~0 (%.6f)" % dc)
	var first: int = bytes.decode_s16(data_off)
	var last: int = bytes.decode_s16(data_off + (n - 1) * 2)
	var seam: int = absi(first - last)
	_check(seam < 1500, "Seamless loop boundary: end->start delta %d (max step inside %d)" % [seam, max_step])
	var wav: AudioStreamWAV = load(path) as AudioStreamWAV
	_check(wav != null, "Loads as AudioStreamWAV")

func _test_loop_playback() -> void:
	print("[Loop playback during calm Thames cruising]")
	var sfx: SfxManager = SfxManager.new()
	root.add_child(sfx)
	sfx.ensure_initialized()
	_check(sfx.get_playing_loop_names().is_empty(), "No loops playing before racing / in menus")
	var st: VesselState = VesselState.new()
	st.speed = 8.0
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	st.progress_s = 200.0
	st.position = tf.point_at(200.0, 0.0)
	for _i: int in range(120):
		sfx.update_ambience(1.0 / 60.0, st, tf)
	var lv: Dictionary = sfx.get_ambience_levels()
	for nm: String in ["rapids_roar", "waterfall_roar", "whirlpool_swirl", "underwater_loop"]:
		_check(not sfx.is_loop_playing(nm), "Idle hazard loop '%s' not playing on calm Thames (level %.4f)" % [nm, float(lv.get(nm, 0.0))])
	_check(sfx.is_river_ambience_loop_playing(), "river_ambience (Sample 4 brook) playing while racing")
	var riv: float = float(lv.get("river_ambience", 0.0))
	_check(riv >= 0.18 and riv <= 0.32, "river_ambience gently audible while cruising (linear=%.3f)" % riv)
	var pitch_ok: bool = true
	for _i: int in range(120):
		st.speed = 4.0 + float(_i % 14)
		sfx.update_ambience(1.0 / 60.0, st, tf)
		if not is_equal_approx(sfx.get_loop_pitch_scale("river_ambience"), 1.0):
			pitch_ok = false
	_check(pitch_ok, "river_ambience pitch_scale stays constant at 1.0")
	sfx.set_muted(true)
	_check(sfx.get_playing_loop_names().is_empty(), "Muted: all background loops stopped")
	sfx.set_muted(false)
	sfx.queue_free()

func _test_web_latency() -> void:
	print("[Web audio buffer latency]")
	var lat: int = int(ProjectSettings.get_setting("audio/driver/output_latency.web", 0))
	_check(lat == 100, "project.godot audio/driver/output_latency.web=100 (got %d)" % lat)
	var mr: int = int(ProjectSettings.get_setting("audio/driver/mix_rate.web", 0))
	_check(mr == 44100, "project.godot audio/driver/mix_rate.web=44100 (got %d)" % mr)

func _gt(n: Node3D) -> Transform3D:
	var t: Transform3D = n.transform
	var p: Node = n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

func _blade_track(vid: String, oar_name: String) -> Array[Vector3]:
	var v: Node3D = (load("res://src/vessels/vessel_visual.gd") as GDScript).new()
	v.setup(vid)
	root.add_child(v)
	var st: VesselState = VesselState.new()
	st.is_paddling = true
	v._state = st
	var oar: Node3D = v.find_child(oar_name, true, false) as Node3D
	var blade: Node3D = null
	var bd: float = 0.0
	if oar != null:
		for c: Node in oar.find_children("*", "Node3D", true, false):
			var d: float = (_gt(oar).affine_inverse() * _gt(c as Node3D).origin).length()
			if d > bd:
				bd = d
				blade = c as Node3D
	var out: Array[Vector3] = []
	if blade != null:
		for i: int in range(96):
			v._paddle_phase = TAU * float(i) / 96.0
			v._animate(st, 0.0)
			out.append(_gt(v).affine_inverse() * _gt(blade).origin)
	v.queue_free()
	return out

## Net Z movement of the blade over the samples in the lowest (submerged) portion of the cycle.
func _submerged_dz(track: Array[Vector3]) -> float:
	var ymin: float = 1e9
	var ymax: float = -1e9
	for p: Vector3 in track:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	var thresh: float = ymin + 0.30 * (ymax - ymin)
	var dz: float = 0.0
	var n: int = track.size()
	for i: int in range(n):
		var a: Vector3 = track[i]
		var b: Vector3 = track[(i + 1) % n]
		if a.y <= thresh and b.y <= thresh:
			dz += b.z - a.z
	return dz

func _test_duck_rowing_direction() -> void:
	print("[Rubber Duck rowing direction]")
	for oar: String in ["DuckOarL", "DuckOarR"]:
		var tr: Array[Vector3] = _blade_track("rubber_duck", oar)
		_check(tr.size() == 96, "%s blade found" % oar)
		if tr.size() == 96:
			var dz: float = _submerged_dz(tr)
			_check(dz > 0.2, "%s: submerged blade sweeps BACKWARD toward stern (+Z), net dz=%+.2f m" % [oar, dz])
	var lf: Array[Vector3] = _blade_track("log_flume", "CanoePaddle")
	if lf.size() == 96:
		var dz_lf: float = _submerged_dz(lf)
		_check(dz_lf > 0.0, "Log Flume: submerged paddle blade pulls backward (+Z), net dz=%+.2f m" % dz_lf)
