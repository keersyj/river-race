## Keersy River Race v0.5.1 — Deterministic Circle Controller state.
## Shared by P1, split-screen P2, and unit tests.
##
## Coordinate convention:
##   pointer.x = steer (-1 left .. +1 right)
##   pointer.y = forward/back (+1 full forward .. -1 full back/brake)
##
## Keyboard rules (Greg, v0.5.1):
##   - Steering is momentary (pre-0.5.0 behaviour): holding Left / Right gives full steer
##     (-1 / +1) only while held; releasing returns steering to 0 immediately.
##   - Forward / reverse is a discrete throttle level -3..+3 in steps of 1/3.
##     A press steps one level instantly; while held it steps one more level every 1.0 s
##     (from zero: 1/3 immediately, 2/3 at 1 s, full at 2 s). Three quick taps reach full.
##     The opposite key steps back one level at a time through zero into the other direction.
##     The level stays where it is left and clamps at full in either direction.
##   - The displayed pointer sits at the selected throttle level, offset sideways while steering.
##
## Touch / gamepad sticks (v0.5.1): axes are decoupled with a circle-to-square map so a
## diagonal push can give full throttle and full steering together.
class_name CircleControllerState
extends RefCounted

const TAP_STEP: float = 1.0 / 3.0
const HOLD_STEP_SEC: float = 1.0
const MAX_LEVEL: int = 3

var pointer: Vector2 = Vector2.ZERO
## What the circle controller draws. Keyboard: the selected (steer, throttle level).
## Touch / gamepad: the raw stick position, so the knob follows the thumb.
var display_pointer: Vector2 = Vector2.ZERO
## Discrete keyboard throttle level, -3..+3 (level * 1/3 = throttle).
var throttle_level: int = 0
var _prev_up: bool = false
var _prev_down: bool = false
var _up_t: float = 0.0
var _down_t: float = 0.0

func reset() -> void:
	pointer = Vector2.ZERO
	display_pointer = Vector2.ZERO
	throttle_level = 0
	_prev_up = false
	_prev_down = false
	_up_t = 0.0
	_down_t = 0.0

## Advances keyboard state by one fixed tick (dt seconds).
func step_keys(up: bool, down: bool, left: bool, right: bool, dt: float) -> Vector2:
	# --- Forward / reverse: discrete levels ---
	if up and not _prev_up:
		throttle_level = mini(throttle_level + 1, MAX_LEVEL)
		_up_t = 0.0
	elif up and _prev_up:
		_up_t += dt
		if _up_t >= HOLD_STEP_SEC - 0.000001:
			_up_t -= HOLD_STEP_SEC
			throttle_level = mini(throttle_level + 1, MAX_LEVEL)
	if not up:
		_up_t = 0.0
	_prev_up = up

	if down and not _prev_down:
		throttle_level = maxi(throttle_level - 1, -MAX_LEVEL)
		_down_t = 0.0
	elif down and _prev_down:
		_down_t += dt
		if _down_t >= HOLD_STEP_SEC - 0.000001:
			_down_t -= HOLD_STEP_SEC
			throttle_level = maxi(throttle_level - 1, -MAX_LEVEL)
	if not down:
		_down_t = 0.0
	_prev_down = down

	# --- Steering: momentary, full while held, 0 on release ---
	var steer: float = (1.0 if right else 0.0) - (1.0 if left else 0.0)
	pointer = Vector2(steer, float(throttle_level) / float(MAX_LEVEL))
	display_pointer = pointer
	return pointer

func get_throttle() -> float:
	return float(throttle_level) / float(MAX_LEVEL)

## Sets the keyboard throttle level directly (e.g. after a touch / gamepad override ends).
func set_throttle_level(level: int) -> void:
	throttle_level = clampi(level, -MAX_LEVEL, MAX_LEVEL)
	pointer.y = get_throttle()
	display_pointer = pointer

## Directly sets the pointer (mobile thumb / gamepad), each axis clamped to [-1, 1].
func set_pointer_direct(v: Vector2) -> Vector2:
	pointer = Vector2(clampf(v.x, -1.0, 1.0), clampf(v.y, -1.0, 1.0))
	display_pointer = pointer
	return pointer

## v0.5.1: circle-to-square map. A stick clamped to the unit circle is expanded so that
## a full diagonal push gives (|x|, |y|) = (1, 1): full throttle and full steering together.
## Axis-aligned pushes are unchanged; magnitude grows smoothly with stick deflection.
## Touch / gamepad: simulation uses the decoupled axes; the display keeps the raw stick.
func set_stick(raw: Vector2) -> Vector2:
	var r: Vector2 = raw
	if r.length() > 1.0:
		r = r.normalized()
	display_pointer = r
	pointer = decouple_stick(r)
	return pointer

static func decouple_stick(v: Vector2) -> Vector2:
	var len: float = v.length()
	if len < 0.0001:
		return Vector2.ZERO
	if len > 1.0:
		v = v / len
		len = 1.0
	var m: float = maxf(absf(v.x), absf(v.y))
	return v * (len / m)

## Effort is |throttle| only (v0.5.1: steering costs no energy).
func get_effort() -> float:
	return clampf(absf(pointer.y), 0.0, 1.0)

## Returns the effective pointer: when exhausted, throttle is capped at 1/3 (steering unchanged).
func get_effective_pointer(exhausted: bool) -> Vector2:
	if exhausted and absf(pointer.y) > TAP_STEP:
		return Vector2(pointer.x, signf(pointer.y) * TAP_STEP)
	return pointer
