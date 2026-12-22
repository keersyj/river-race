## Per-vessel handling, jump height, and capsize stats (SPEC §4).
## Speeds are in m/s, rates in rad/s, angles in radians, times in seconds.
## Stability directly sets the capsize threshold (Greg: capsizing is the main delay risk).
class_name VesselStats
extends Resource

@export var vessel_id: String = "log_flume"
@export var display_name: String = "Log Flume"
## Top speed on flat water with full throttle.
@export var top_speed: float = 12.0
## Forward acceleration at full throttle.
@export var acceleration: float = 4.0
## Maximum yaw rate.
@export var turn_rate: float = 1.2
## Stability rating 1 (very tippy) .. 5 (very stable). Higher = harder to capsize.
@export var stability: float = 5.0
## Multiplier on surf boosts from waves, bores and wakes (Wave-Riding Bonus).
@export var wave_bonus: float = 1.0
## How strongly the river current carries the vessel (0 = ignores current, 1 = fully carried).
@export var current_sensitivity: float = 0.8
## Roll angle (rad) at which the vessel capsizes; derived from stability.
@export var capsize_roll_limit: float = 0.95
## Seconds the climb-back-on-board recovery takes; controls stay locked until it ends.
@export var capsize_recovery_sec: float = 2.5
## Collision mass used for boat-to-boat bumps (BumpResolver) and iceberg weight checks.
@export var mass: float = 3.0
## Collision radius (m) of the vessel footprint used for bumps.
@export var collision_radius: float = 1.6
## v0.3.0: 5th vessel attribute — Jump Height rating (1..5) and physical vertical hop impulse (m/s).
@export var jump_height_rating: float = 3.0
@export var jump_impulse: float = 4.7

## Classic Sprint 0 starter: high stability, solid speed, heavy timber hop.
static func log_flume() -> VesselStats:
	var s: VesselStats = VesselStats.new()
	s.vessel_id = "log_flume"
	s.display_name = "Log Flume"
	s.top_speed = 12.0
	s.acceleration = 4.0
	s.turn_rate = 1.2
	s.stability = 5.0
	s.wave_bonus = 1.0
	s.current_sensitivity = 0.8
	s.capsize_roll_limit = roll_limit_for_stability(5.0)
	s.capsize_recovery_sec = 3.0
	s.mass = 3.0
	s.collision_radius = 1.8
	s.jump_height_rating = 2.5
	s.jump_impulse = jump_impulse_for_rating(2.5)
	return s

## Greg's basic starter vessel: balanced, friendly, bouncy inflatable hop.
static func rubber_duck() -> VesselStats:
	var s: VesselStats = VesselStats.new()
	s.vessel_id = "rubber_duck"
	s.display_name = "Rubber Duck"
	s.top_speed = 10.5
	s.acceleration = 5.0
	s.turn_rate = 1.6
	s.stability = 3.0
	s.wave_bonus = 1.0
	s.current_sensitivity = 0.8
	s.capsize_roll_limit = roll_limit_for_stability(3.0)
	s.capsize_recovery_sec = 2.5
	s.mass = 1.5
	s.collision_radius = 1.4
	s.jump_height_rating = 4.0
	s.jump_impulse = jump_impulse_for_rating(4.0)
	return s

## Maps a Stability rating (1..5) to a capsize roll limit in radians.
static func roll_limit_for_stability(stability_rating: float) -> float:
	return lerpf(0.35, 0.95, clampf((stability_rating - 1.0) / 4.0, 0.0, 1.0))

## Maps a Jump Height rating (1..5) to vertical hop impulse (m/s).
static func jump_impulse_for_rating(jump_rating: float) -> float:
	return lerpf(3.2, 6.2, clampf((jump_rating - 1.0) / 4.0, 0.0, 1.0))
