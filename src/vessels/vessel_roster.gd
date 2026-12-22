## Starter 3-boat playtest roster for Keersy River Race (Workstream 3, src/vessels/).
## Built on the 5 key vessel attributes:
##   Stability (capsize resistance), Straight-line speed, Manoeuvrability, Mass (bumps / collisions),
##   and Jump Height (v0.3.0: hop height + underwater dive depth).
## Ratings are 1..5 and are mapped onto the physical VesselStats used by VesselSimulation.
class_name VesselRoster
extends RefCounted

const LOG_FLUME: String = "log_flume"
const RUBBER_DUCK: String = "rubber_duck"
const KAYAK: String = "kayak"

## Starter roster order (vessel select).
const STARTER_IDS: Array[String] = [LOG_FLUME, RUBBER_DUCK, KAYAK]

## 5 key attributes as 1..5 ratings, plus display name.
const RATINGS: Dictionary = {
	LOG_FLUME: {"display_name": "Log Flume", "stability": 4.5, "speed": 2.8, "manoeuvrability": 3.0, "mass": 4.5, "jump_height": 2.5},
	RUBBER_DUCK: {"display_name": "Rubber Duck", "stability": 3.5, "speed": 3.0, "manoeuvrability": 3.5, "mass": 2.5, "jump_height": 4.0},
	KAYAK: {"display_name": "Kayak", "stability": 2.0, "speed": 4.5, "manoeuvrability": 4.5, "mass": 1.5, "jump_height": 4.5},
}

## Top speed (m/s) = TOP_SPEED_BASE + TOP_SPEED_PER_RATING * speed rating.
const TOP_SPEED_BASE: float = 6.0
const TOP_SPEED_PER_RATING: float = 2.0
## Acceleration (m/s^2) = ACCEL_BASE + ACCEL_PER_MANOEUVRE * manoeuvrability rating.
const ACCEL_BASE: float = 2.5
const ACCEL_PER_MANOEUVRE: float = 0.8
## Max yaw rate (rad/s) = TURN_BASE + TURN_PER_RATING * manoeuvrability rating.
const TURN_BASE: float = 0.6
const TURN_PER_RATING: float = 0.35
## Collision mass = MASS_PER_RATING * mass rating (relative units used by BumpResolver).
const MASS_PER_RATING: float = 100.0

static func has_vessel(vessel_id: String) -> bool:
	return RATINGS.has(vessel_id)

static func ids() -> Array[String]:
	return STARTER_IDS.duplicate()

## Returns a fresh VesselStats for the given id, or null for unknown ids.
static func get_stats(vessel_id: String) -> VesselStats:
	if not RATINGS.has(vessel_id):
		return null
	var r: Dictionary = RATINGS[vessel_id]
	var stability: float = float(r["stability"])
	var speed: float = float(r["speed"])
	var manoeuvre: float = float(r["manoeuvrability"])
	var mass_rating: float = float(r["mass"])
	var jump_rating: float = float(r.get("jump_height", 3.0))
	var s: VesselStats = VesselStats.new()
	s.vessel_id = vessel_id
	s.display_name = str(r["display_name"])
	s.stability = stability
	s.top_speed = TOP_SPEED_BASE + TOP_SPEED_PER_RATING * speed
	s.acceleration = ACCEL_BASE + ACCEL_PER_MANOEUVRE * manoeuvre
	s.turn_rate = TURN_BASE + TURN_PER_RATING * manoeuvre
	s.mass = MASS_PER_RATING * mass_rating
	s.capsize_roll_limit = VesselStats.roll_limit_for_stability(stability)
	s.jump_height_rating = jump_rating
	s.jump_impulse = VesselStats.jump_impulse_for_rating(jump_rating)
	# Climb-back recovery ~2-3 s: big heavy vessels take longer to right (SPEC 3.5.3).
	s.capsize_recovery_sec = clampf(1.75 + 0.25 * mass_rating, 2.0, 3.0)
	match vessel_id:
		LOG_FLUME:
			s.collision_radius = 1.8
			s.current_sensitivity = 0.8
			s.wave_bonus = 1.0
		RUBBER_DUCK:
			s.collision_radius = 1.4
			s.current_sensitivity = 0.9
			s.wave_bonus = 1.0
		KAYAK:
			s.collision_radius = 1.2
			s.current_sensitivity = 0.7
			s.wave_bonus = 1.0
	return s

## 5 key attribute ratings (1..5) for UI stat bars: stability, speed, manoeuvrability, mass, jump_height.
static func get_ratings(vessel_id: String) -> Dictionary:
	if not RATINGS.has(vessel_id):
		return {}
	return (RATINGS[vessel_id] as Dictionary).duplicate()

static func all_stats() -> Array[VesselStats]:
	var out: Array[VesselStats] = []
	for id: String in STARTER_IDS:
		out.append(get_stats(id))
	return out
