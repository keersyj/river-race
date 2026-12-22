## Sound Effects & Dynamic River Ambience Manager (src/audio/).
## v0.3.5: river_ambience is Greg's chosen real recorded CC0 babbling brook (Wikimedia Commons
## "Bachlauf plätschert", Sample 4), a seamless 10 s loop played at a fixed pitch_scale of 1.0.
## Hazard layers (rapids, waterfall, whirlpool, underwater) start only while audible and stop
## when silent; loop volumes are only pushed to the audio server when they change noticeably.
## A polyphonic pool plays the one-shot action SFX. Headless-safe and Android Web Audio friendly.
class_name SfxManager
extends Node

const SFX_DIR: String = "res://assets/sfx/"
const ONE_SHOT_POOL_SIZE: int = 12

const LOOP_NAMES: Array[String] = [
	"river_ambience",
	"rapids_roar",
	"waterfall_roar",
	"whirlpool_swirl",
	"underwater_loop",
]

const ONE_SHOT_NAMES: Array[String] = [
	"paddle_stroke",
	"jump_hop",
	"splash_small",
	"splash_medium",
	"splash_big",
	"dive_plunge",
	"dive_surface",
	"capsize",
	"climb_back",
	"mine_explode",
	"boat_bump",
	"boat_ram",
	"shallow_scrape",
	"boost_whoosh",
	"hook_latch",
	"anchor_drop",
	"unhook_clear",
	"powerup_pickup",
	"trick_land",
	"dive_dodge",
	"countdown_beep",
	"countdown_go",
	"finish_fanfare",
]

var _streams: Dictionary = {}          # name -> AudioStreamWAV
var _loop_players: Dictionary = {}     # loop_name -> AudioStreamPlayer
var _loop_levels: Dictionary = {}      # loop_name -> float (0..1 linear)
var _one_shot_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _muted: bool = false
var _initialized: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _paddle_side_left: bool = true
var _loop_applied_db: Dictionary = {}   # loop_name -> last volume_db pushed to the player

## v0.3.6: on Web (single-threaded WebGL2 / Android Chrome) the Sample 4 brook is played by the
## browser's own HTML5 <audio> element (window.__keersyBrookAudio, file ./river_ambience.mp3 next to
## index.html) on Chrome's dedicated audio thread, so Godot's main-thread mixer can never underrun it.
const NATIVE_WEB_BROOK_FILE: String = "./river_ambience.mp3"
const NATIVE_WEB_BROOK_VOL_EPS: float = 0.02
var _native_web_brook_override: int = -1   # -1 = auto (OS web feature), 0 = force off, 1 = force on (tests)
var _native_brook_initialized: bool = false
var _native_brook_playing: bool = false
var _native_brook_volume: float = -1.0
var _native_brook_eval_count: int = 0

## Hazard loops start once above ON and stop once at/below OFF (hysteresis).
const HAZARD_LOOP_NAMES: Array[String] = [
	"rapids_roar",
	"waterfall_roar",
	"whirlpool_swirl",
	"underwater_loop",
]
const LOOP_AUDIBLE_ON: float = 0.005
const LOOP_AUDIBLE_OFF: float = 0.002
const VOLUME_UPDATE_EPS_DB: float = 0.25
## v0.3.5 real babbling-brook background level (linear), clearly audible while cruising.
const RIVER_LEVEL_BASE: float = 0.185
const RIVER_LEVEL_SPEED: float = 0.045
const RIVER_SUBMERGED_DUCK: float = 0.35

func _ready() -> void:
	ensure_initialized()

func _exit_tree() -> void:
	# Leaving the race (back to menu / scene change): silence the native browser brook.
	if _use_native_web_brook():
		_native_brook_pause()

func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_rng.randomize()
	_load_all_streams()
	_setup_players()

func _load_all_streams() -> void:
	for nm: String in LOOP_NAMES:
		var st: AudioStreamWAV = _load_wav(nm, true)
		if st != null:
			_streams[nm] = st
	for nm: String in ONE_SHOT_NAMES:
		var st: AudioStreamWAV = _load_wav(nm, false)
		if st != null:
			_streams[nm] = st

static func _load_wav(sfx_name: String, should_loop: bool) -> AudioStreamWAV:
	var path: String = SFX_DIR + sfx_name + ".wav"
	var res: Resource = load(path)
	var wav: AudioStreamWAV = res as AudioStreamWAV
	if wav == null and FileAccess.file_exists(path):
		wav = AudioStreamWAV.load_from_file(path)
	if wav != null and should_loop:
		wav = wav.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		# 16-bit mono = 2 bytes per sample
		var sample_count: int = wav.data.size() / 2
		if sample_count > 0:
			wav.loop_end = sample_count
	return wav

func _setup_players() -> void:
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "Loop_" + nm
		p.stream = _streams.get(nm, null)
		p.volume_db = -80.0
		p.pitch_scale = 1.0  # fixed: never resample looping players per frame (mobile web crackle)
		add_child(p)
		_loop_applied_db[nm] = -80.0
		_loop_players[nm] = p
		_loop_levels[nm] = 0.0
		# v0.3.5: loops are NOT started at load; they start only once audible (see _sync_loop_playback).

	for i: int in range(ONE_SHOT_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "OneShot_%d" % i
		add_child(p)
		_one_shot_pool.append(p)


## True when the river background should be played by the browser's native HTML5 <audio> player.
func _use_native_web_brook() -> bool:
	if _native_web_brook_override >= 0:
		return _native_web_brook_override == 1
	return OS.has_feature("web")

## Test hook: -1 auto, 0 force Godot player path, 1 force native browser path.
func set_native_web_brook_override(mode: int) -> void:
	_native_web_brook_override = clampi(mode, -1, 1)

func is_native_web_brook_playing() -> bool:
	return _native_brook_playing

func get_native_web_brook_volume() -> float:
	return maxf(_native_brook_volume, 0.0)

func get_native_web_brook_eval_count() -> int:
	return _native_brook_eval_count

func _native_brook_eval(js: String) -> void:
	_native_brook_eval_count += 1
	if OS.has_feature("web"):
		JavaScriptBridge.eval(js, true)

## Creates the singleton <audio> element (call inside a user gesture so playback is allowed).
func _native_brook_init() -> void:
	if _native_brook_initialized:
		return
	_native_brook_initialized = true
	_native_brook_eval("(function(){try{if(!window.__keersyBrookAudio){var a=new Audio('%s');a.loop=true;a.preload='auto';a.volume=0.0;window.__keersyBrookAudio=a;}}catch(e){}})();" % NATIVE_WEB_BROOK_FILE)

func _native_brook_play(vol: float) -> void:
	_native_brook_init()
	var v: float = clampf(vol, 0.0, 1.0)
	var need_vol: bool = absf(v - _native_brook_volume) > NATIVE_WEB_BROOK_VOL_EPS or (_native_brook_volume < 0.0)
	if _native_brook_playing and not need_vol:
		return
	var js: String = "(function(){try{var a=window.__keersyBrookAudio;if(!a){return;}"
	if need_vol:
		js += "a.volume=%.3f;" % v
		_native_brook_volume = v
	if not _native_brook_playing:
		js += "if(a.paused){var p=a.play();if(p&&p.catch){p.catch(function(){});}}"
	js += "}catch(e){}})();"
	_native_brook_eval(js)
	_native_brook_playing = true

func _native_brook_pause() -> void:
	if not _native_brook_playing:
		return
	_native_brook_playing = false
	_native_brook_eval("(function(){try{var a=window.__keersyBrookAudio;if(a&&!a.paused){a.pause();}}catch(e){}})();")

## Drives the native browser brook from the current river_ambience target level / mute state.
func _sync_native_web_brook() -> void:
	var lv: float = 0.0 if _muted else float(_loop_levels.get("river_ambience", 0.0))
	if _muted or lv <= LOOP_AUDIBLE_OFF:
		_native_brook_pause()
	elif lv > LOOP_AUDIBLE_ON or _native_brook_playing:
		_native_brook_play(lv)

## Call on first user tap / keypress so Android Chrome Web Audio API unlocks seamlessly.
func unlock_audio() -> void:
	if _use_native_web_brook():
		# Create (and prime) the HTML5 element inside the user gesture.
		_native_brook_init()
		if _native_brook_playing and not _muted:
			# An earlier play() outside a gesture may have been blocked by autoplay policy; retry now.
			_native_brook_eval("(function(){try{var a=window.__keersyBrookAudio;if(a&&a.paused){var p=a.play();if(p&&p.catch){p.catch(function(){});}}}catch(e){}})();")
	if _muted:
		return
	_sync_loop_playback()

func set_muted(muted: bool) -> void:
	_muted = muted
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, _muted)
	if _muted:
		for nm: String in LOOP_NAMES:
			var p: AudioStreamPlayer = _loop_players.get(nm, null)
			if p != null:
				p.volume_db = -80.0
	else:
		unlock_audio()
		_apply_loop_volumes()
	_sync_loop_playback()

func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted

func is_muted() -> bool:
	return _muted

func has_stream(sfx_name: String) -> bool:
	return _streams.has(sfx_name) and _streams[sfx_name] != null

func get_loaded_stream_count() -> int:
	ensure_initialized()
	return _streams.size()

func get_ambience_levels() -> Dictionary:
	return _loop_levels.duplicate()

## Plays a one-shot SFX with optional volume (linear 0..1.5) and pitch variation (±8% by default).
func play(sfx_name: String, volume_linear: float = 0.85, vary_pitch: bool = true, pitch_override: float = 1.0) -> void:
	ensure_initialized()
	if _muted:
		return
	var st: AudioStreamWAV = _streams.get(sfx_name, null)
	if st == null or _one_shot_pool.is_empty():
		return
	var p: AudioStreamPlayer = _one_shot_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _one_shot_pool.size()
	p.stream = st
	p.volume_db = linear_to_db(clampf(volume_linear, 0.001, 1.85))
	p.pitch_scale = pitch_override * (_rng.randf_range(0.92, 1.08) if vary_pitch else 1.0)
	if DisplayServer.get_name() != "headless":
		p.play()

## Alternating gentle left/right paddle stroke ("splish, splash, splish, splash").
func play_paddle_stroke(volume_linear: float = 1.24) -> void:
	var base_pitch: float = 1.09 if _paddle_side_left else 0.91
	_paddle_side_left = not _paddle_side_left
	var jitter: float = _rng.randf_range(-0.025, 0.025)
	play("paddle_stroke", volume_linear, false, base_pitch + jitter)

## Convenience helper that selects small / medium / big splash by peak drop height or landing speed.
func play_splash_for_landing(peak_height_m: float, down_speed_mps: float = 0.0) -> String:
	var chosen: String = "splash_small"
	var vol: float = 1.08
	if peak_height_m >= 4.5 or down_speed_mps >= 11.0:
		chosen = "splash_big"
		vol = 1.52
	elif peak_height_m >= 1.4 or down_speed_mps >= 5.5:
		chosen = "splash_medium"
		vol = 1.28
	play(chosen, vol, true)
	return chosen

## Updates all 5 continuous ambience loop volumes smoothly based on player state & river hazards.
func update_ambience(delta: float, st: VesselState, river: RiverFlowField) -> void:
	ensure_initialized()
	if st == null:
		return
	var submerged: bool = st.submerged and not st.capsized
	var surf_duck: float = 0.22 if submerged else 1.0

	# 1. Real recorded babbling brook (CC0 Sample 4) — gently louder with speed, ducked underwater
	var spd_fac: float = clampf(st.speed / 18.0, 0.0, 1.0)
	var target_river: float = (RIVER_LEVEL_BASE + RIVER_LEVEL_SPEED * spd_fac) * (RIVER_SUBMERGED_DUCK if submerged else 1.0)

	# 2. Turbulent whitewater rapids roar
	var target_rapids: float = 0.0
	if river != null and river.has_method(&"rapids_intensity_at"):
		var rap: float = float(river.call(&"rapids_intensity_at", st.progress_s))
		target_rapids = clampf(rap * 0.15, 0.0, 0.15) * surf_duck

	# 3. Distance-attenuated waterfall thunder roar (swells dramatically on approach & drop!)
	var target_wf: float = 0.0
	if river != null and river.has_method(&"get_waterfalls"):
		var wfs: Array = river.call(&"get_waterfalls")
		var min_d: float = 1e9
		for wf: Dictionary in wfs:
			var ws: float = float(wf["s"])
			var dl: float = float(wf["drop_len"])
			var d_s: float = 0.0
			if st.progress_s < ws:
				d_s = ws - st.progress_s
			elif st.progress_s > ws + dl:
				d_s = st.progress_s - (ws + dl)
			min_d = minf(min_d, d_s)
		if min_d < 120.0:
			var prox: float = clampf(1.0 - min_d / 120.0, 0.0, 1.0)
			target_wf = pow(prox, 1.6) * 0.95 * (0.26 if submerged else 1.0)

	# 4. Distance-attenuated whirlpool vortex swirl rush
	var target_wp: float = 0.0
	if river != null and river.has_method(&"get_whirlpools"):
		var wps: Array = river.call(&"get_whirlpools")
		var min_wp: float = 1e9
		for wp: Dictionary in wps:
			var wpos: Vector3 = wp["pos"]
			var wrad: float = float(wp["radius"])
			var dist: float = maxf(Vector2(st.position.x - wpos.x, st.position.z - wpos.z).length() - wrad * 0.5, 0.0)
			min_wp = minf(min_wp, dist)
		if min_wp < 46.0:
			var prox_w: float = clampf(1.0 - min_wp / 46.0, 0.0, 1.0)
			target_wp = (prox_w * prox_w) * 0.18 * surf_duck

	# 5. Underwater muffled rumble + bubbles (crossfades in when diving!)
	var target_under: float = 0.64 if submerged else 0.0

	var k: float = clampf(delta * 6.5, 0.0, 1.0)
	_loop_levels["river_ambience"] = lerpf(float(_loop_levels["river_ambience"]), target_river, k)
	_loop_levels["rapids_roar"] = lerpf(float(_loop_levels["rapids_roar"]), target_rapids, k)
	_loop_levels["waterfall_roar"] = lerpf(float(_loop_levels["waterfall_roar"]), target_wf, k)
	_loop_levels["whirlpool_swirl"] = lerpf(float(_loop_levels["whirlpool_swirl"]), target_wp, k)
	_loop_levels["underwater_loop"] = lerpf(float(_loop_levels["underwater_loop"]), target_under, k)

	_apply_loop_volumes()
	_sync_loop_playback()

func _apply_loop_volumes() -> void:
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p == null:
			continue
		var target_db: float = -80.0
		if not _muted and not (nm == "river_ambience" and _use_native_web_brook()):
			var lv: float = float(_loop_levels.get(nm, 0.0))
			target_db = linear_to_db(lv) if lv > 0.001 else -80.0
		# Only touch the Web Audio gain when the change is audible (> 0.25 dB).
		var prev_db: float = float(_loop_applied_db.get(nm, -999.0))
		if absf(target_db - prev_db) > VOLUME_UPDATE_EPS_DB or (target_db <= -80.0 and prev_db > -80.0):
			p.volume_db = target_db
			_loop_applied_db[nm] = target_db
		if p.pitch_scale != 1.0:
			p.pitch_scale = 1.0

## river_ambience plays while racing (audible) ; hazard loops only while actually audible.
## Silent loops are stopped so no idle streams burn Web Audio CPU on phones.
func _sync_loop_playback() -> void:
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p == null or p.stream == null:
			continue
		if nm == "river_ambience" and _use_native_web_brook():
			# v0.3.6 Web: never play the brook through Godot's mixer; the browser plays it natively.
			if p.playing:
				p.stop()
			continue
		var lv: float = 0.0 if _muted else float(_loop_levels.get(nm, 0.0))
		if lv > LOOP_AUDIBLE_ON and not p.playing and p.is_inside_tree():
			p.pitch_scale = 1.0
			p.play()
		elif lv <= LOOP_AUDIBLE_OFF and p.playing:
			p.stop()
	if _use_native_web_brook():
		_sync_native_web_brook()

## Stops all background loops (used when muted / leaving the race).
func stop_background() -> void:
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p != null:
			p.stop()
	if _use_native_web_brook():
		_native_brook_pause()

func is_loop_playing(nm: String) -> bool:
	var p: AudioStreamPlayer = _loop_players.get(nm, null)
	return p != null and p.playing

func is_river_ambience_loop_playing() -> bool:
	if _use_native_web_brook():
		return _native_brook_playing
	return is_loop_playing("river_ambience")

func get_loop_pitch_scale(nm: String) -> float:
	var p: AudioStreamPlayer = _loop_players.get(nm, null)
	return p.pitch_scale if p != null else -1.0

## Names of continuous loop players that are currently playing.
func get_playing_loop_names() -> Array[String]:
	var out: Array[String] = []
	for nm: String in LOOP_NAMES:
		if is_loop_playing(nm):
			out.append(nm)
	return out
