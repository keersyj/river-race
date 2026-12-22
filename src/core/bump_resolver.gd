## Deterministic stochastic boat-to-boat bump / ramming resolver (Greg, 22 Dec 2026).
## Pure static maths: same (a, stats_a, b, stats_b, tick) -> identical outputs on server and
## clients, no frame time, no unseeded RNG. Uses a seeded SplitMix32 hash of (tick, min_id, max_id)
## so collision outcomes are genuinely stochastic while remaining 100% server-authoritative and
## reproducible in 60 Hz netcode & tests.
##
## Model, per pair, per tick:
##  1. Water-cushion separation: when hulls overlap, push them apart along the contact normal
##     in inverse proportion to effective mass (including Heavy Ram boost).
##  2. Authoritative bump impulse: exchange momentum along the normal with restitution.
##  3. Stochastic roll / capsize exchange weighted by vessel attributes AND impact angle:
##     - Effective Mass, Stability, and ramming momentum determine win probability (clamped to
##       [MIN_UPSET_PROB, 1 - MIN_UPSET_PROB] so even a Kayak ALWAYS has a real upset chance!).
##     - Broadside / T-bone hits (normal aligned with target's side, attacker bow-first) strongly
##       raise the target's capsize probability and roll impulse, whereas rear-end shunts mostly
##       push forward with a much lower capsize probability.
class_name BumpResolver
extends RefCounted

const BUMP_RESTITUTION: float = 0.35
const SEPARATION_FRACTION: float = 0.6
const SEPARATION_SLOP: float = 0.01
const ROLL_NUDGE_PER_IMPULSE: float = 0.25
const RAMMED_ROLL_MULTIPLIER: float = 1.5

## Minimum upset probability so a light/unstable vessel (e.g. Kayak) always has a real chance
## to capsize a heavier opponent in a collision.
const MIN_UPSET_PROB: float = 0.16
## Mass multiplier when Heavy Ram (ITEM_BOOST_MASS) power-up is active.
const MASS_BOOST_MULT: float = 2.5
## Extra roll multiplier applied to the loser of the stochastic exchange.
const LOSER_ROLL_MULT: float = 2.5
## Reduced roll multiplier applied to the winner of the stochastic exchange.
const WINNER_ROLL_MULT: float = 0.45
## Extra decisive upset kick (rad/s per m/s closing speed) when an underdog wins.
const UPSET_DECISIVE_KICK: float = 0.55

static func _forward_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

static func _right_of(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))

static func contact_distance(stats_a: VesselStats, stats_b: VesselStats) -> float:
	return stats_a.collision_radius + stats_b.collision_radius

static func are_touching(a: VesselState, stats_a: VesselStats, b: VesselState, stats_b: VesselStats) -> bool:
	var d: Vector3 = b.position - a.position
	d.y = 0.0
	return d.length() < contact_distance(stats_a, stats_b)

static func effective_mass(s: VesselState, stats: VesselStats) -> float:
	var m: float = maxf(stats.mass, 0.01)
	if s.active_boost_type == VesselState.ITEM_BOOST_MASS and s.active_boost_timer > 0.0:
		m *= MASS_BOOST_MULT
	return m

static func effective_stability(s: VesselState, stats: VesselStats) -> float:
	var st: float = maxf(stats.stability, 1.0)
	if s.active_boost_type == VesselState.ITEM_BOOST_MANOEUVRE and s.active_boost_timer > 0.0:
		st += 1.5
	return st

## Deterministic uniform float in [0.0, 1.0) from (tick, id_lo, id_hi).
static func _stochastic_roll(tick: int, id_a: int, id_b: int) -> float:
	var lo: int = mini(id_a, id_b)
	var hi: int = maxi(id_a, id_b)
	var x: int = ((tick * 0x9E3779B9) ^ (lo * 0x85EBCA6B) ^ (hi * 0xC2B2AE35)) & 0xFFFFFFFF
	x = ((x ^ (x >> 16)) * 0x7FEB352D) & 0xFFFFFFFF
	x = ((x ^ (x >> 15)) * 0x846CA68B) & 0xFFFFFFFF
	x = (x ^ (x >> 16)) & 0xFFFFFFFF
	return float(x & 0xFFFFFF) / 16777216.0

## Computes collision win probability for A against B from vessel attributes, ramming state,
## and impact angle (broadside T-bone vs rear/bow shunt).
static func compute_win_probability(a: VesselState, stats_a: VesselStats, b: VesselState, stats_b: VesselStats, a_is_rammer: bool, contact_normal: Vector3 = Vector3.ZERO) -> float:
	var ma: float = effective_mass(a, stats_a)
	var mb: float = effective_mass(b, stats_b)
	var sa: float = effective_stability(a, stats_a)
	var sb: float = effective_stability(b, stats_b)
	var power_a: float = (ma * 0.70 + sa * 0.30) * (1.15 if a_is_rammer else 0.90)
	var power_b: float = (mb * 0.70 + sb * 0.30) * (0.90 if a_is_rammer else 1.15)

	if contact_normal.length_squared() > 0.001:
		var n: Vector3 = contact_normal.normalized()
		# How broadside each hull is exposed to the collision normal (1 = T-bone side, 0 = bow/stern).
		var b_broadside: float = absf(n.dot(_right_of(b.yaw)))
		var a_broadside: float = absf(n.dot(_right_of(a.yaw)))
		# Bow alignment of each vessel toward the opponent (1 = clean bow-first ram).
		var a_bow: float = clampf(_forward_of(a.yaw).dot(n), 0.0, 1.0)
		var b_bow: float = clampf(_forward_of(b.yaw).dot(-n), 0.0, 1.0)
		# Clean bow-to-broadside T-bone boosts the attacker and exposes the defender.
		power_a *= (1.0 + 0.30 * b_broadside * a_bow) * (1.0 - 0.18 * a_broadside)
		power_b *= (1.0 + 0.30 * a_broadside * b_bow) * (1.0 - 0.18 * b_broadside)

	var raw_p: float = power_a / maxf(power_a + power_b, 0.001)
	return clampf(raw_p, MIN_UPSET_PROB, 1.0 - MIN_UPSET_PROB)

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
	var ma: float = effective_mass(a, stats_a)
	var mb: float = effective_mass(b, stats_b)
	var inv_sum: float = 1.0 / ma + 1.0 / mb

	# 1. Soft elastic water-cushion separation.
	var overlap: float = touch - dist + SEPARATION_SLOP
	var push: float = overlap * SEPARATION_FRACTION
	ea.separation = -n * push * (1.0 / ma) / inv_sum
	eb.separation = n * push * (1.0 / mb) / inv_sum

	# 2. Authoritative bump impulse along the normal.
	var rel: Vector3 = b.velocity - a.velocity
	rel.y = 0.0
	var closing: float = -rel.dot(n)
	if closing > 0.0:
		ea.impact_speed = closing
		eb.impact_speed = closing
		# v0.3.1: Strong mass-ratio launch boost (strictly horizontal momentum-conserving!)
		# plus upward airborne launch_vy when a heavy vessel rams a lighter vessel!
		var ratio_b_hit: float = clampf(ma / mb, 0.5, 4.0)
		var ratio_a_hit: float = clampf(mb / ma, 0.5, 4.0)
		var mass_mismatch: float = maxf(ratio_b_hit, ratio_a_hit)
		var boost_j: float = 1.0 + 0.40 * maxf(mass_mismatch - 1.0, 0.0)
		var j: float = (1.0 + BUMP_RESTITUTION) * closing * boost_j / inv_sum
		ea.impulse = -n * (j / ma)
		eb.impulse = n * (j / mb)
		if closing >= 1.5 and ratio_b_hit >= 1.35:
			eb.launch_vy = clampf(1.9 + closing * 0.48 * clampf(ratio_b_hit - 0.8, 0.35, 2.6), 2.3, 6.8)
		if closing >= 1.5 and ratio_a_hit >= 1.35:
			ea.launch_vy = clampf(1.9 + closing * 0.48 * clampf(ratio_a_hit - 0.8, 0.35, 2.6), 2.3, 6.8)
		var va_towards: float = a.velocity.dot(n)
		var vb_towards: float = -b.velocity.dot(n)
		ea.is_rammer = va_towards > vb_towards
		eb.is_rammer = not ea.is_rammer

		# 3. Stochastic collision outcome weighted by vessel attributes & impact angle.
		var p_a: float = compute_win_probability(a, stats_a, b, stats_b, ea.is_rammer, n)
		var u: float = _stochastic_roll(tick, a.peer_id, b.peer_id)
		var a_wins: bool = u < p_a
		ea.outcome_roll = u
		eb.outcome_roll = u
		ea.win_probability = p_a
		eb.win_probability = 1.0 - p_a
		ea.won_collision = a_wins
		eb.won_collision = not a_wins
		ea.is_upset = a_wins and (p_a < 0.50)
		eb.is_upset = (not a_wins) and (p_a > 0.50)

		# Broadside exposure scales capsize risk: T-bone = huge roll, rear shunt = low roll.
		var b_broadside: float = absf(n.dot(_right_of(b.yaw)))
		var a_broadside: float = absf(n.dot(_right_of(a.yaw)))
		var angle_mult_b: float = 0.20 + 1.65 * b_broadside
		var angle_mult_a: float = 0.20 + 1.65 * a_broadside

		var base_ra: float = _roll_nudge(a, stats_a, ea.impulse, ea.is_rammer)
		var base_rb: float = _roll_nudge(b, stats_b, eb.impulse, eb.is_rammer)
		if closing < 1.2:
			# Gentle side-by-side grazing stays smooth without chain-flipping
			ea.roll_nudge = base_ra * 0.5
			eb.roll_nudge = base_rb * 0.5
		elif a_wins:
			ea.roll_nudge = base_ra * WINNER_ROLL_MULT
			var dir_b: float = signf(base_rb) if absf(base_rb) > 0.01 else 1.0
			var extra_b: float = (UPSET_DECISIVE_KICK * closing * dir_b) if ea.is_upset else 0.0
			eb.roll_nudge = (base_rb * LOSER_ROLL_MULT + extra_b) * angle_mult_b
		else:
			eb.roll_nudge = base_rb * WINNER_ROLL_MULT
			var dir_a: float = signf(base_ra) if absf(base_ra) > 0.01 else -1.0
			var extra_a: float = (UPSET_DECISIVE_KICK * closing * dir_a) if eb.is_upset else 0.0
			ea.roll_nudge = (base_ra * LOSER_ROLL_MULT + extra_a) * angle_mult_a
		# v0.3.1: Defer capsize torque to post-bump water deceleration / splashdown arrest
		ea.decel_roll_torque = ea.roll_nudge * 2.2
		eb.decel_roll_torque = eb.roll_nudge * 2.2
	return out

static func _roll_nudge(s: VesselState, stats: VesselStats, impulse: Vector3, is_rammer: bool) -> float:
	var right: Vector3 = _right_of(s.yaw)
	var sideways: float = impulse.dot(right)
	var stability: float = effective_stability(s, stats)
	var mult: float = 1.0 if is_rammer else RAMMED_ROLL_MULTIPLIER
	return sideways * ROLL_NUDGE_PER_IMPULSE * mult / stability * 3.0

static func apply(state: VesselState, ev: BumpEvent) -> void:
	state.position += ev.separation
	state.velocity += ev.impulse
	if ev.launch_vy > 0.0:
		state.velocity.y = maxf(state.velocity.y, ev.launch_vy)
	# Apply only a moderate initial impact stagger (25%) so contact NEVER instantly capsizes on frame 1;
	# the violent post-bump water deceleration / splashdown applies the full decel_roll_torque!
	state.roll_rate += ev.roll_nudge * 0.25
	if absf(ev.decel_roll_torque) > 0.15:
		state.bump_skid_timer = 1.15
		state.bump_decel_torque = ev.decel_roll_torque
	state.speed = Vector3(state.velocity.x, 0.0, state.velocity.z).length()
