## Deterministic boat-to-boat bump / ramming contract (Greg, 22 Dec 2026).
## Pure static maths: same inputs -> same outputs on server and clients, no frame time,
## no randomness. Workstream 3 calls it from the vessel simulation; Workstream 2 runs it on
## the authoritative server (and in client prediction against the latest known remote
## states), then reconciles. Remote views never resolve bumps themselves.
##
## Model, per pair, per tick:
##  1. Water-cushion separation: when hulls overlap, push them apart along the contact
##     normal in inverse proportion to mass (soft, no jitter).
##  2. Authoritative bump impulse: if they are closing, exchange momentum along the normal
##     with restitution BUMP_RESTITUTION, scaled by mass.
##  3. Roll / capsize nudge: the sideways component of the impulse rolls the vessel; the
##     nudge is divided by the vessel's Stability, so tippy vessels can be knocked over.
class_name BumpResolver
extends RefCounted

## Bounciness of a bump (0 = dead, 1 = perfectly elastic). Water cushions the hit.
const BUMP_RESTITUTION: float = 0.35
## Fraction of the overlap corrected per tick (soft separation, avoids popping).
const SEPARATION_FRACTION: float = 0.6
## Small gap kept between hulls after separation (m).
const SEPARATION_SLOP: float = 0.01
## Roll-rate (rad/s) per (m/s) of sideways impulse for a Stability 1 vessel.
const ROLL_NUDGE_PER_IMPULSE: float = 0.25
## Extra multiplier for the vessel being rammed.
const RAMMED_ROLL_MULTIPLIER: float = 1.5

## Horizontal distance below which two vessels touch.
static func contact_distance(stats_a: VesselStats, stats_b: VesselStats) -> float:
	return stats_a.collision_radius + stats_b.collision_radius

static func are_touching(a: VesselState, stats_a: VesselStats, b: VesselState, stats_b: VesselStats) -> bool:
	var d: Vector3 = b.position - a.position
	d.y = 0.0
	return d.length() < contact_distance(stats_a, stats_b)

## Resolves the bump between a and b. Returns [event_for_a, event_for_b]; both events are
## zero (no separation, no impulse) if the vessels are not touching.
static func resolve(a: VesselState, stats_a: VesselStats, b: VesselState, stats_b: VesselStats, tick: int) -> Array[BumpEvent]:
	var ea: BumpEvent = BumpEvent.new()
	var eb: BumpEvent = BumpEvent.new()
	ea.tick = tick
	eb.tick = tick
	ea.peer_id = a.peer_id
	ea.other_peer_id = b.peer_id
	eb.peer_id = b.peer_id
	eb.other_peer_id = a.peer_id
	var out: Array[BumpEvent] = [ea, eb]

	var delta: Vector3 = b.position - a.position
	delta.y = 0.0
	var dist: float = delta.length()
	var touch: float = contact_distance(stats_a, stats_b)
	if dist >= touch:
		return out
	var n: Vector3 = delta / dist if dist > 0.0001 else Vector3.RIGHT  # from a to b
	var ma: float = maxf(stats_a.mass, 0.01)
	var mb: float = maxf(stats_b.mass, 0.01)
	var inv_sum: float = 1.0 / ma + 1.0 / mb

	# 1. Soft elastic water-cushion separation.
	var overlap: float = touch - dist + SEPARATION_SLOP
	var push: float = overlap * SEPARATION_FRACTION
	ea.separation = -n * push * (1.0 / ma) / inv_sum
	eb.separation = n * push * (1.0 / mb) / inv_sum

	# 2. Authoritative bump impulse along the normal.
	var rel: Vector3 = b.velocity - a.velocity
	rel.y = 0.0
	var closing: float = -rel.dot(n)  # > 0 when approaching
	if closing > 0.0:
		ea.impact_speed = closing
		eb.impact_speed = closing
		var j: float = (1.0 + BUMP_RESTITUTION) * closing / inv_sum
		ea.impulse = -n * j / ma
		eb.impulse = n * j / mb
		# Who is ramming: the one moving faster towards the other along n.
		var va_towards: float = a.velocity.dot(n)
		var vb_towards: float = -b.velocity.dot(n)
		ea.is_rammer = va_towards > vb_towards
		eb.is_rammer = not ea.is_rammer

		# 3. Roll / capsize nudge from the sideways part of the impulse.
		ea.roll_nudge = _roll_nudge(a, stats_a, ea.impulse, ea.is_rammer)
		eb.roll_nudge = _roll_nudge(b, stats_b, eb.impulse, eb.is_rammer)
	return out

static func _roll_nudge(s: VesselState, stats: VesselStats, impulse: Vector3, is_rammer: bool) -> float:
	var right: Vector3 = Vector3(cos(s.yaw), 0.0, -sin(s.yaw))
	var sideways: float = impulse.dot(right)
	var stability: float = maxf(stats.stability, 1.0)
	var mult: float = 1.0 if is_rammer else RAMMED_ROLL_MULTIPLIER
	# Pushed to the right -> rolls to the right (positive roll).
	return sideways * ROLL_NUDGE_PER_IMPULSE * mult / stability * 3.0

## Applies a bump event to a state (separation + impulse + roll nudge). Deterministic.
static func apply(state: VesselState, ev: BumpEvent) -> void:
	state.position += ev.separation
	state.velocity += ev.impulse
	state.roll_rate += ev.roll_nudge
	state.speed = Vector3(state.velocity.x, 0.0, state.velocity.z).length()
