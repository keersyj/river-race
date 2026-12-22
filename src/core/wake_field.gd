## Shared interface for gameplay wakes (Greg, 22 Dec 2026).
## Wakes are gameplay: they are surfable for a boost, and crossing a wake sideways nudges
## the vessel's roll / stability. Only the decorative foam and spray on top are cosmetic
## and may be scaled by quality presets; the gameplay wake itself is identical on every preset.
##
## Determinism contract: a wake is fully defined by the source vessel's tick-stamped
## position, heading and speed history, so server and clients evaluate the same wake at the
## same tick. Implementers (Workstream 1 renders, Workstream 3 simulates; agree ownership
## with the integrator) must not use particles, shaders or frame time as input.
class_name WakeField
extends RefCounted

## Seconds a wake stays surfable after it is made.
const WAKE_LIFETIME_SEC: float = 4.0
## Half-angle (rad) below which riding a wake counts as surfing it in line.
const SURF_ALIGN_MAX_ANGLE: float = PI / 6.0
## Angle (rad) above which crossing a wake counts as sideways.
const SIDEWAYS_MIN_ANGLE: float = PI / 3.0
## Base surf boost (m/s) at full wake strength, before wave_bonus.
const SURF_BOOST_BASE: float = 2.5
## Base roll-rate nudge (rad/s) for a fully sideways crossing at full strength, Stability 1.
const SIDEWAYS_ROLL_BASE: float = 0.9

## Records a vessel's state for this tick so its wake can be evaluated later.
func record(_state: VesselState, _stats: VesselStats) -> void:
	push_error("WakeField.record() not implemented")

## Samples the combined wake effect at pos for a vessel with the given heading and stats.
## Default implementation returns no wake.
func sample_wake(_pos: Vector3, _heading_yaw: float, _sampler_peer_id: int, _stats: VesselStats, _tick: int) -> WakeSample:
	return WakeSample.new()

## Drops history older than WAKE_LIFETIME_SEC.
func prune(_current_tick: int) -> void:
	pass

## Helper: classifies a crossing angle for surfing vs sideways nudge.
static func alignment_factor(crossing_angle: float) -> float:
	# 1 when perfectly in line, 0 at SURF_ALIGN_MAX_ANGLE and beyond.
	return clampf(1.0 - crossing_angle / SURF_ALIGN_MAX_ANGLE, 0.0, 1.0)

static func sideways_factor(crossing_angle: float) -> float:
	# 0 below SIDEWAYS_MIN_ANGLE, 1 at a right-angle crossing.
	return clampf((crossing_angle - SIDEWAYS_MIN_ANGLE) / (PI / 2.0 - SIDEWAYS_MIN_ANGLE), 0.0, 1.0)

## Smallest angle (0..PI/2) between a heading and a wake direction (wakes have no front/back).
static func crossing_angle_between(heading_yaw: float, wake_yaw: float) -> float:
	var d: float = absf(wrapf(heading_yaw - wake_yaw, -PI, PI))
	return PI - d if d > PI / 2.0 else d
