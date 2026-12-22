## Jitter-buffered snapshot interpolator for remote vessels.
##
## Remote boats are rendered slightly in the past (GameConfig.INTERP_DELAY_SNAPSHOTS
## snapshot intervals behind the newest received snapshot) and blended between the two
## surrounding snapshots with VesselState.lerp_state(), so 30 Hz snapshots at 150 ms ping
## with jitter and 2% loss still look smooth. If snapshots stop arriving, the boat is
## extrapolated along its latest velocity for at most GameConfig.MAX_EXTRAPOLATION_MS and
## then eases to a stop, so it never freezes abruptly or teleports; when fresh snapshots
## arrive the rendered pose blends back onto the interpolated track.
##
## Time base: "snapshot tick" = VesselState.tick of received snapshots. The playback clock
## advances one tick per simulation tick and is gently slewed (max +/-10%) to stay
## interp delay behind the newest snapshot, which absorbs arrival jitter.
class_name RemoteInterpolator
extends RefCounted

var interp_delay_ticks: float = GameConfig.INTERP_DELAY_SNAPSHOTS * float(GameConfig.SNAPSHOT_INTERVAL_TICKS)
var max_extrapolation_ticks: float = float(GameConfig.MAX_EXTRAPOLATION_MS) / 1000.0 * float(GameConfig.TICK_RATE)
## Max history kept (snapshots).
var max_snapshots: int = 64

var _snaps: Array[VesselState] = []   # sorted ascending by tick
var _play_tick: float = -1.0
var _newest_tick: int = -1
var _last_output: VesselState = null
var _blend_offset: Vector3 = Vector3.ZERO
var _blend_yaw: float = 0.0
var _was_extrapolating: bool = false

# Stats
var received: int = 0
var stale_dropped: int = 0
var extrapolation_frames: int = 0
var max_extrapolation_used_ticks: float = 0.0

func clear() -> void:
	_snaps.clear()
	_play_tick = -1.0
	_newest_tick = -1
	_last_output = null
	_blend_offset = Vector3.ZERO
	_blend_yaw = 0.0

## Adds a snapshot for this remote vessel. Older / duplicate snapshots are ignored.
func push_snapshot(state: VesselState) -> void:
	received += 1
	if state.tick <= _newest_tick and _newest_tick >= 0:
		# Allow late packets only if they fill a gap older than newest but newer than oldest.
		if state.tick <= _snaps[0].tick or _has_tick(state.tick):
			stale_dropped += 1
			return
		var inserted: bool = false
		for i: int in range(_snaps.size()):
			if _snaps[i].tick > state.tick:
				_snaps.insert(i, state.duplicate_state())
				inserted = true
				break
		if not inserted:
			_snaps.append(state.duplicate_state())
		return
	_snaps.append(state.duplicate_state())
	_newest_tick = state.tick
	if _play_tick < 0.0:
		_play_tick = float(_newest_tick) - interp_delay_ticks
	while _snaps.size() > max_snapshots:
		_snaps.remove_at(0)

func _has_tick(t: int) -> bool:
	for s: VesselState in _snaps:
		if s.tick == t:
			return true
	return false

func has_data() -> bool:
	return not _snaps.is_empty()

func newest_tick() -> int:
	return _newest_tick

func playback_tick() -> float:
	return _play_tick

## Advances the playback clock by dt_ticks (1.0 per 60 Hz tick) and returns the rendered state.
func advance(dt_ticks: float = 1.0) -> VesselState:
	if _snaps.is_empty():
		return null
	# Slew playback clock towards target (newest - delay).
	var target: float = float(_newest_tick) - interp_delay_ticks
	var err: float = target - _play_tick
	var rate: float = 1.0 + clampf(err * 0.05, -0.1, 0.1)
	if err > interp_delay_ticks * 3.0 + max_extrapolation_ticks:
		# Long stall then burst: snap clock forward but keep visual continuity via blend.
		_play_tick = target
	else:
		_play_tick += dt_ticks * rate
	var raw: VesselState = _sample(_play_tick)
	var extrapolating: bool = _play_tick > float(_newest_tick)
	if _last_output != null and (_was_extrapolating and not extrapolating):
		# Coming back from extrapolation: keep the rendered pose continuous.
		_blend_offset = (_last_output.position + Vector3.ZERO) - raw.position
		_blend_yaw = wrapf(_last_output.yaw - raw.yaw, -PI, PI)
		if _blend_offset.length() > 4.0:
			_blend_offset = Vector3.ZERO
			_blend_yaw = 0.0
	_was_extrapolating = extrapolating
	var k: float = exp(-dt_ticks * GameConfig.TICK_DT * log(2.0) / 0.08)
	_blend_offset *= k
	_blend_yaw *= k
	var out: VesselState = raw.duplicate_state()
	out.position += _blend_offset
	out.yaw = wrapf(out.yaw + _blend_yaw, -PI, PI)
	_last_output = out
	return out

func _sample(t: float) -> VesselState:
	var oldest: VesselState = _snaps[0]
	var newest: VesselState = _snaps[_snaps.size() - 1]
	if t <= float(oldest.tick):
		return oldest.duplicate_state()
	if t <= float(newest.tick):
		for i: int in range(_snaps.size() - 1):
			var a: VesselState = _snaps[i]
			var b: VesselState = _snaps[i + 1]
			if t >= float(a.tick) and t <= float(b.tick):
				var span: float = float(b.tick - a.tick)
				var f: float = 0.0 if span <= 0.0 else (t - float(a.tick)) / span
				return VesselState.lerp_state(a, b, f)
		return newest.duplicate_state()
	# Extrapolation.
	var over: float = t - float(newest.tick)
	var used: float = minf(over, max_extrapolation_ticks)
	extrapolation_frames += 1
	max_extrapolation_used_ticks = maxf(max_extrapolation_used_ticks, used)
	var s: VesselState = newest.duplicate_state()
	var dt: float = used * GameConfig.TICK_DT
	# Past the extrapolation cap, decay the velocity so the boat eases to a stop.
	var fade: float = 1.0
	if over > max_extrapolation_ticks:
		fade = exp(-(over - max_extrapolation_ticks) * GameConfig.TICK_DT / 0.15)
	s.position += newest.velocity * dt * fade
	s.yaw = wrapf(newest.yaw + newest.yaw_rate * dt * fade, -PI, PI)
	s.roll = wrapf(newest.roll + newest.roll_rate * dt * fade, -PI, PI)
	return s

func is_extrapolating() -> bool:
	return _was_extrapolating

func last_state() -> VesselState:
	return _last_output
