## Keersy River Race v0.5.0 — Deterministic Circle Controller state.
## Shared by P1, split-screen P2, and unit tests.
##
## Coordinate convention:
##   pointer.x = steer (-1 left .. +1 right)
##   pointer.y = forward/back (+1 full forward .. -1 full back/brake)
##   effort    = pointer.length() clamped to [0, 1]
##
## Keyboard rules (Greg, v0.5.0):
##   - One short tap moves the pointer by exactly 1/3 of full effort along that direction.
##   - Holding a key moves smoothly, reaching full (1.0) from 0 in 1.0 second without
##     double-counting the initial 1/3 tap (hold-grace window = 1/3 s).
##   - The pointer stays where it is left when keys are released; the opposite key brings it back.
class_name CircleControllerState
extends RefCounted

const TAP_STEP: float = 1.0 / 3.0
const HOLD_RATE: float = 1.0
const HOLD_DELAY: float = 1.0 / 3.0
const ZERO_SNAP: float = 0.02

const _DIR_UP: int = 0
const _DIR_DOWN: int = 1
const _DIR_LEFT: int = 2
const _DIR_RIGHT: int = 3

var pointer: Vector2 = Vector2.ZERO
var _prev: Array[bool] = [false, false, false, false]
var _hold_t: Array[float] = [0.0, 0.0, 0.0, 0.0]

func reset() -> void:
	pointer = Vector2.ZERO
	for i: int in range(4):
		_prev[i] = false
		_hold_t[i] = 0.0

## Advances keyboard pointer state by one fixed tick (dt seconds).
func step_keys(up: bool, down: bool, left: bool, right: bool, dt: float) -> Vector2:
	var eff_up: bool = up and not down
	var eff_down: bool = down and not up
	var eff_left: bool = left and not right
	var eff_right: bool = right and not left

	var y_delta: float = _step_dir(_DIR_UP, eff_up, dt) - _step_dir(_DIR_DOWN, eff_down, dt)
	var x_delta: float = _step_dir(_DIR_RIGHT, eff_right, dt) - _step_dir(_DIR_LEFT, eff_left, dt)

	if absf(y_delta) > 0.0:
		var prev_y: float = pointer.y
		var ny: float = clampf(prev_y + y_delta, -1.0, 1.0)
		if absf(ny) < ZERO_SNAP and prev_y * y_delta < 0.0:
			ny = 0.0
		pointer.y = ny

	if absf(x_delta) > 0.0:
		var prev_x: float = pointer.x
		var nx: float = clampf(prev_x + x_delta, -1.0, 1.0)
		if absf(nx) < ZERO_SNAP and prev_x * x_delta < 0.0:
			nx = 0.0
		pointer.x = nx

	if pointer.length_squared() > 1.0:
		pointer = pointer.normalized()
	return pointer

func _step_dir(idx: int, pressed: bool, dt: float) -> float:
	var delta: float = 0.0
	if pressed:
		if not _prev[idx]:
			# Rising edge: immediate exact 1/3 tap step; start hold-grace timer at dt.
			delta = TAP_STEP
			_hold_t[idx] = dt
		else:
			var prev_t: float = _hold_t[idx]
			var next_t: float = prev_t + dt
			_hold_t[idx] = next_t
			if next_t > HOLD_DELAY:
				var move_dt: float = next_t - maxf(prev_t, HOLD_DELAY)
				delta = HOLD_RATE * move_dt
	else:
		_hold_t[idx] = 0.0
	_prev[idx] = pressed
	return delta

## Directly sets the pointer (e.g. mobile thumb drag or gamepad analog stick), clamped to unit circle.
func set_pointer_direct(v: Vector2) -> Vector2:
	if v.length_squared() > 1.0:
		pointer = v.normalized()
	else:
		pointer = v
	return pointer

## Effort is distance from centre, in [0, 1].
func get_effort() -> float:
	return clampf(pointer.length(), 0.0, 1.0)

## Returns the effective pointer after applying the empty-energy 1/3 cap when exhausted.
func get_effective_pointer(exhausted: bool) -> Vector2:
	if exhausted and pointer.length() > TAP_STEP:
		return pointer.normalized() * TAP_STEP
	return pointer
