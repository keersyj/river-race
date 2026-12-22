## Procedural WebGL2/Desktop Sound Effects & Dynamic River Ambience Manager (src/audio/).
## v0.3.5: the continuous river_ambience noise loop is RETIRED (it sounded like glitchy
## static / a failing speaker on Android Chrome). Background river sound is now a gentle
## discrete "splish... splash..." water-lap scheduler that fires soft one-shot lap clips
## with clean silence between them. Hazard layers (rapids, waterfall, whirlpool, underwater)
## only start playing while they are actually audible, and a polyphonic pool plays the
## one-shot action SFX. Headless-safe and Android Web Audio API unlock friendly.
class_name SfxManager
extends Node

const SFX_DIR: String = "res://assets/sfx/"
const ONE_SHOT_POOL_SIZE: int = 12

## Loops that may still play (only while audible). river_ambience is deliberately NOT here.
const LOOP_NAMES: Array[String] = [
	"rapids_roar",
	"waterfall_roar",
	"whirlpool_swirl",
	"underwater_loop",
]

## Kept for asset/back-compat listings only; never played since v0.3.5.
const RETIRED_LOOP_NAMES: Array[String] = [
	"river_ambience",
]

const GENTLE_LAP_NAMES: Array[String] = [
	"gentle_splish_1",
	"gentle_splish_2",
	"gentle_splash_1",
	"gentle_splash_2",
]

const LAP_INTERVAL_SLOW_S: float = 1.15   # gap between laps when drifting / slow
const LAP_INTERVAL_FAST_S: float = 0.55   # gap between laps at racing speed
const LAP_VOLUME_SLOW: float = 0.20
const LAP_VOLUME_FAST: float = 0.40
const LAP_FULL_SPEED_MPS: float = 16.0
const LOOP_AUDIBLE_ON: float = 0.004
const LOOP_AUDIBLE_OFF: float = 0.002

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

# v0.3.5 gentle discrete splish-splash background scheduler state
var _lap_players: Array[AudioStreamPlayer] = []
var _lap_cursor: int = 0
var _lap_timer: float = 0.45
var _lap_active: bool = false
var _lap_speed: float = 0.0
var _lap_duck: float = 1.0
var _lap_fire_count: int = 0
var _last_lap_name: String = ""
var _last_lap_index: int = -1

func _ready() -> void:
	ensure_initialized()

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
	for nm: String in RETIRED_LOOP_NAMES:
		var st: AudioStreamWAV = _load_wav(nm, false)
		if st != null:
			_streams[nm] = st
	for nm: String in ONE_SHOT_NAMES:
		var st: AudioStreamWAV = _load_wav(nm, false)
		if st != null:
			_streams[nm] = st
	for nm: String in GENTLE_LAP_NAMES:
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
		add_child(p)
		_loop_players[nm] = p
		_loop_levels[nm] = 0.0
		# v0.3.5: hazard loops are NOT started here; they start only while audible.
	_loop_levels["river_ambience"] = 0.0

	# Two dedicated lap players so overlapping soft laps never cut each other off.
	for i: int in range(2):
		var lp: AudioStreamPlayer = AudioStreamPlayer.new()
		lp.name = "GentleLap_%d" % i
		add_child(lp)
		_lap_players.append(lp)

	for i: int in range(ONE_SHOT_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "OneShot_%d" % i
		add_child(p)
		_one_shot_pool.append(p)

## Call on first user tap / keypress so Android Chrome Web Audio API unlocks seamlessly.
func unlock_audio() -> void:
	if _muted:
		return
	_sync_loop_playback()

func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		for lp: AudioStreamPlayer in _lap_players:
			lp.stop()
		_lap_active = false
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
	ensure_initialized()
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

	# 1. Background river sound (v0.3.5): NO continuous loop. Drive the gentle discrete
	#    splish-splash scheduler instead; it is silent when muted.
	_lap_active = not _muted
	_lap_speed = maxf(st.speed, 0.0)
	_lap_duck = 0.35 if submerged else 1.0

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
	_loop_levels["river_ambience"] = 0.0
	_loop_levels["rapids_roar"] = lerpf(float(_loop_levels["rapids_roar"]), target_rapids, k)
	_loop_levels["waterfall_roar"] = lerpf(float(_loop_levels["waterfall_roar"]), target_wf, k)
	_loop_levels["whirlpool_swirl"] = lerpf(float(_loop_levels["whirlpool_swirl"]), target_wp, k)
	_loop_levels["underwater_loop"] = lerpf(float(_loop_levels["underwater_loop"]), target_under, k)

	_apply_loop_volumes()

func _apply_loop_volumes() -> void:
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p == null:
			continue
		if _muted:
			p.volume_db = -80.0
		else:
			var lv: float = float(_loop_levels.get(nm, 0.0))
			p.volume_db = linear_to_db(lv) if lv > 0.001 else -80.0

	_sync_loop_playback()

## Starts a hazard loop only once it becomes audible and stops it once it fades out,
## so silent loops never run (and never crackle) in the background.
func _sync_loop_playback() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p == null or p.stream == null:
			continue
		var lv: float = 0.0 if _muted else float(_loop_levels.get(nm, 0.0))
		if lv > LOOP_AUDIBLE_ON and not p.playing:
			p.play()
		elif lv < LOOP_AUDIBLE_OFF and p.playing:
			p.stop()

func _process(delta: float) -> void:
	_tick_gentle_laps(delta)

## Gentle discrete "splish... splash..." background scheduler. Fires one soft lap clip
## every ~0.55-1.15 s (quicker & a little livelier at speed), with clean silence between.
func _tick_gentle_laps(delta: float) -> void:
	if not _lap_active or _muted:
		return
	_lap_timer -= delta
	if _lap_timer > 0.0:
		return
	_fire_gentle_lap()
	var spd_fac: float = clampf(_lap_speed / LAP_FULL_SPEED_MPS, 0.0, 1.0)
	var base: float = lerpf(LAP_INTERVAL_SLOW_S, LAP_INTERVAL_FAST_S, spd_fac)
	_lap_timer = base * _rng.randf_range(0.88, 1.12)

func _fire_gentle_lap() -> void:
	if GENTLE_LAP_NAMES.is_empty() or _lap_players.is_empty():
		return
	# Pick a varied clip, never the same one twice in a row.
	var idx: int = _rng.randi_range(0, GENTLE_LAP_NAMES.size() - 1)
	if idx == _last_lap_index:
		idx = (idx + 1 + _rng.randi_range(0, GENTLE_LAP_NAMES.size() - 2)) % GENTLE_LAP_NAMES.size()
	_last_lap_index = idx
	var nm: String = GENTLE_LAP_NAMES[idx]
	_last_lap_name = nm
	_lap_fire_count += 1
	var st: AudioStreamWAV = _streams.get(nm, null)
	if st == null:
		return
	var spd_fac: float = clampf(_lap_speed / LAP_FULL_SPEED_MPS, 0.0, 1.0)
	var vol: float = lerpf(LAP_VOLUME_SLOW, LAP_VOLUME_FAST, spd_fac) * _lap_duck * _rng.randf_range(0.85, 1.0)
	var p: AudioStreamPlayer = _lap_players[_lap_cursor]
	_lap_cursor = (_lap_cursor + 1) % _lap_players.size()
	p.stream = st
	p.volume_db = linear_to_db(clampf(vol, 0.001, 1.0))
	p.pitch_scale = _rng.randf_range(0.95, 1.05)
	if DisplayServer.get_name() != "headless":
		p.play()

## Stops all background laps & loops (used when muted / leaving the race).
func stop_background() -> void:
	_lap_active = false
	for lp: AudioStreamPlayer in _lap_players:
		lp.stop()
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p != null:
			p.stop()

func is_gentle_lap_scheduler_active() -> bool:
	return _lap_active and not _muted

func get_gentle_lap_fire_count() -> int:
	return _lap_fire_count

func get_last_gentle_lap_name() -> String:
	return _last_lap_name

## True if the retired continuous river_ambience noise loop is playing (must always be false).
func is_river_ambience_loop_playing() -> bool:
	var p: AudioStreamPlayer = get_node_or_null("Loop_river_ambience") as AudioStreamPlayer
	return p != null and p.playing

## Names of continuous loop players that are currently playing.
func get_playing_loop_names() -> Array[String]:
	var out: Array[String] = []
	for nm: String in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(nm, null)
		if p != null and p.playing:
			out.append(nm)
	if is_river_ambience_loop_playing():
		out.append("river_ambience")
	return out
