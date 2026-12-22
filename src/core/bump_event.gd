## Result of one boat-to-boat bump for ONE of the two vessels (BumpResolver.resolve()).
## Boat bumping / ramming is a Sprint 0 test requirement (Greg, 22 Dec 2026) and updated in
## v0.2.0 so collision outcomes are stochastic (seeded deterministically from tick & peer IDs)
## with vessel Mass, Stability, and ramming speed determining the probability of winning.
class_name BumpEvent
extends RefCounted

## Simulation tick on which the server resolved the bump.
var tick: int = 0
## The vessel this event applies to.
var peer_id: int = 0
## The other vessel involved.
var other_peer_id: int = 0
## Positional separation to apply to this vessel (world space, horizontal).
var separation: Vector3 = Vector3.ZERO
## Authoritative velocity change (m/s, world space) for this vessel.
var impulse: Vector3 = Vector3.ZERO
## Roll-rate nudge (rad/s) added to this vessel's balance; may lead to a capsize.
var roll_nudge: float = 0.0
## Speed (m/s) at which the hulls closed along the contact normal (0 if separating).
var impact_speed: float = 0.0
## True if this vessel was the one doing the ramming (closing faster towards the other).
var is_rammer: bool = false
## Deterministic stochastic roll in [0, 1) used to decide the collision outcome.
var outcome_roll: float = 0.0
## This vessel's probability of winning the collision exchange (determined by vessel attributes).
var win_probability: float = 0.5
## True if this vessel won the stochastic collision exchange.
var won_collision: bool = false
## True if this vessel won as the statistical underdog (e.g. Kayak upsetting a Log Flume!).
var is_upset: bool = false
## Deferred roll torque applied during violent post-bump water deceleration / splashdown (v0.3.1).
var decel_roll_torque: float = 0.0
## Vertical airborne launch speed (m/s) when a heavy vessel rams a lighter vessel (v0.3.1).
var launch_vy: float = 0.0
