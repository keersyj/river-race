## Client-side prediction buffer + server reconciliation for the local vessel.
##
## The local client applies its own input immediately (zero perceived input lag) and stores
## every unacknowledged input together with the predicted state AFTER that input:
##   predicted_after(T) = step(state_at(T), input(T)), and predicted_after(T).tick == T + 1.
##
## Reconciliation: when the authoritative snapshot for the local vessel arrives with
## server_state.tick == S (the state at the start of server tick S, i.e. after input S-1),
## the prediction made for tick S is compared with it. If the error exceeds a small
## threshold the client snaps its simulation to the server state and replays the buffered
## inputs S .. current_tick-1 through the shared step callable. The visual difference
## between the old and new rendered pose is kept as an error offset that decays smoothly to
## zero, so corrections never visibly jolt.
class_name PredictionBuffer
extends RefCounted

## Position error (m) above which the prediction is corrected.
var position_threshold: float = 0.02
## Velocity error (m/s) above which the prediction is corrected.
var velocity_threshold: float = 0.05
## Angle error (rad) above which the prediction is corrected.
var angle_threshold: float = 0.01
## Exponential decay time constant (s) of the visual error offset.
var smoothing_half_life_sec: float = 0.08
## Corrections larger than this (m) are applied instantly (respawn / teleport), not smoothed.
var max_smoothed_correction: float = 4.0
## Keep at most this many ticks of history.
var max_history_ticks: int = 240

## Predicted state before any input was applied.
var initial_state: VesselState = null

## Latest predicted state (at tick current_tick).
var current_state: VesselState = null
## Sequence number of the next local input to be applied.
var current_tick: int = 0

var _inputs: Dictionary = {}   # input tick -> VesselInput
var _after: Dictionary = {}    # input tick -> predicted VesselState after that input
var _visual_offset: Vector3 = Vector3.ZERO
var _visual_yaw_offset: float = 0.0
var _visual_roll_offset: float = 0.0

# Stats for tests / HUD.
var corrections: int = 0
var snapshots_processed: int = 0
var stale_snapshots: int = 0
var max_correction_m: float = 0.0
var total_correction_m: float = 0.0
var last_correction_m: float = 0.0
var replayed_ticks: int = 0

func reset(initial_state: VesselState) -> void:
	current_state = initial_state.duplicate_state()
	self.initial_state = initial_state.duplicate_state()
	current_tick = 0   # input sequence counter (not the simulation tick)
	_inputs.clear()
	_after.clear()
	_visual_offset = Vector3.ZERO
	_visual_yaw_offset = 0.0
	_visual_roll_offset = 0.0
	corrections = 0
	snapshots_processed = 0
	stale_snapshots = 0
	max_correction_m = 0.0
	total_correction_m = 0.0
	last_correction_m = 0.0
	replayed_ticks = 0

## Quantises an input exactly as it will be received by the server (8-byte wire format), so
## client prediction and server simulation use bit-identical inputs.
static func quantize(input: VesselInput) -> VesselInput:
	var q: VesselInput = VesselInput.deserialize(input.serialize())
	q.tick = input.tick
	return q

## Records the local input for the current tick and predicts the next state.
## step_fn: Callable(state: VesselState, input: VesselInput, tick: int) -> VesselState.
## The callable must not modify the state it is given.
func predict(input: VesselInput, step_fn: Callable) -> VesselState:
	var q: VesselInput = quantize(input)
	q.tick = current_tick
	var next: VesselState = step_fn.call(current_state.duplicate_state(), q, current_state.tick)
	if next == null:
		next = current_state.duplicate_state()
	if next.tick <= current_state.tick:
		next.tick = current_state.tick + 1
	_inputs[current_tick] = q
	_after[current_tick] = next.duplicate_state()
	current_state = next
	current_tick += 1
	_prune()
	return current_state

func get_input(tick: int) -> VesselInput:
	return _inputs.get(tick, null)

## Predicted state at tick t (start of tick t). Null if not in history.
func get_predicted_at(t: int) -> VesselState:
	if t == current_tick:
		return current_state
	if _after.has(t - 1):
		return _after[t - 1]
	return null

## Server reconciliation with an authoritative state for the local vessel.
## Returns the position correction (m) applied (0 if the prediction was within threshold).
func reconcile(server_state: VesselState, step_fn: Callable) -> float:
	var s: int = server_state.tick
	if current_state == null:
		reset(server_state)
		return 0.0
	if s > current_tick:
		# Server is ahead of the client (client fell behind): adopt server state.
		snapshots_processed += 1
		var before_ahead: VesselState = _visual_state_raw()
		current_state = server_state.duplicate_state()
		current_tick = s
		_apply_visual_continuity(before_ahead)
		corrections += 1
		return before_ahead.position.distance_to(current_state.position)
	# Find the buffered prediction whose simulation tick == S and reconcile by its sequence.
	if initial_state != null and initial_state.tick == s:
		return reconcile_after_input(server_state, -1, step_fn)
	var best_seq: int = -2147483648
	for k: int in _after.keys():
		if (_after[k] as VesselState).tick == s and k > best_seq:
			best_seq = k
	if best_seq == -2147483648:
		snapshots_processed += 1
		stale_snapshots += 1
		return 0.0
	return reconcile_after_input(server_state, best_seq, step_fn)

## Reconciliation keyed by the last input sequence the server applied for this client.
## ack_input_seq == -1 means the server has not applied any of this client's inputs yet.
func reconcile_after_input(server_state: VesselState, ack_input_seq: int, step_fn: Callable) -> float:
	snapshots_processed += 1
	if current_state == null:
		reset(server_state)
		return 0.0
	var predicted: VesselState = null
	if ack_input_seq < 0:
		predicted = initial_state
	else:
		predicted = _after.get(ack_input_seq, null)
		if ack_input_seq == current_tick - 1:
			predicted = current_state
	if predicted == null:
		stale_snapshots += 1
		return 0.0
	var s: int = ack_input_seq + 1
	if not _needs_correction(predicted, server_state):
		last_correction_m = 0.0
		_drop_acknowledged(s)
		return 0.0

	var before: VesselState = _visual_state_raw()
	var err: float = predicted.position.distance_to(server_state.position)
	var replayed: VesselState = server_state.duplicate_state()
	for t: int in range(s, current_tick):
		var inp: VesselInput = _inputs.get(t, null)
		if inp == null:
			inp = VesselInput.create(t, 0.0, 0.0, 0.0, false)
		var nxt: VesselState = step_fn.call(replayed.duplicate_state(), inp, replayed.tick)
		if nxt == null:
			nxt = replayed.duplicate_state()
		if nxt.tick <= replayed.tick:
			nxt.tick = replayed.tick + 1
		_after[t] = nxt.duplicate_state()
		replayed = nxt
		replayed_ticks += 1
	current_state = replayed
	corrections += 1
	last_correction_m = err
	max_correction_m = maxf(max_correction_m, err)
	total_correction_m += err
	_apply_visual_continuity(before)
	_drop_acknowledged(s)
	return err

func _needs_correction(p: VesselState, s: VesselState) -> bool:
	if p.position.distance_to(s.position) > position_threshold:
		return true
	if p.velocity.distance_to(s.velocity) > velocity_threshold:
		return true
	if absf(wrapf(p.yaw - s.yaw, -PI, PI)) > angle_threshold:
		return true
	if absf(wrapf(p.roll - s.roll, -PI, PI)) > angle_threshold:
		return true
	if p.capsized != s.capsized or p.finished != s.finished:
		return true
	return false

func _drop_acknowledged(s: int) -> void:
	# Keep one extra state (s-1 -> predicted at s) for late comparisons.
	for k: int in _inputs.keys():
		if k < s - 2 or k < current_tick - max_history_ticks:
			_inputs.erase(k)
	for k: int in _after.keys():
		if k < s - 2 or k < current_tick - max_history_ticks:
			_after.erase(k)

func _prune() -> void:
	for k: int in _inputs.keys():
		if k < current_tick - max_history_ticks:
			_inputs.erase(k)
	for k: int in _after.keys():
		if k < current_tick - max_history_ticks:
			_after.erase(k)

func _visual_state_raw() -> VesselState:
	var v: VesselState = current_state.duplicate_state()
	v.position += _visual_offset
	v.yaw += _visual_yaw_offset
	v.roll += _visual_roll_offset
	return v

## After the simulation state changed, choose offsets so the rendered pose is unchanged.
func _apply_visual_continuity(before_visual: VesselState) -> void:
	var diff: Vector3 = before_visual.position - current_state.position
	if diff.length() > max_smoothed_correction:
		_visual_offset = Vector3.ZERO
		_visual_yaw_offset = 0.0
		_visual_roll_offset = 0.0
		return
	_visual_offset = diff
	_visual_yaw_offset = wrapf(before_visual.yaw - current_state.yaw, -PI, PI)
	_visual_roll_offset = wrapf(before_visual.roll - current_state.roll, -PI, PI)

## Decays the visual error offset. Call once per rendered frame / tick.
func decay_visual(dt: float) -> void:
	var k: float = exp(-maxf(dt, 0.0) * log(2.0) / maxf(smoothing_half_life_sec, 0.001))
	_visual_offset *= k
	_visual_yaw_offset *= k
	_visual_roll_offset *= k
	if _visual_offset.length() < 0.0005:
		_visual_offset = Vector3.ZERO
	if absf(_visual_yaw_offset) < 0.0002:
		_visual_yaw_offset = 0.0
	if absf(_visual_roll_offset) < 0.0002:
		_visual_roll_offset = 0.0

func get_visual_offset() -> Vector3:
	return _visual_offset

## Rendered state: predicted state plus the decaying visual error offset.
func get_visual_state() -> VesselState:
	if current_state == null:
		return null
	return _visual_state_raw()

func buffered_input_count() -> int:
	return _inputs.size()
