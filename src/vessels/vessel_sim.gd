## Deterministic vessel simulation for Keersy River Race (Workstream 3, src/vessels/).
##
## step() is a pure function: same (prev, input, stats, river, wakes, course, dt) -> same result,
## bit for bit. Client prediction and the authoritative server call it identically.
## It never reads frame time, the scene tree or unseeded randomness, and never mutates prev.
## Every piece of state the next tick depends on is stored in VesselState itself, so a
## reconciliation replay from a server snapshot reproduces exactly the same future.
##
## Conventions (matching BumpResolver):
##   forward(yaw) = (-sin yaw, 0, -cos yaw);  right(yaw) = (cos yaw, 0, -sin yaw)
##   steer +1 = right; positive yaw turns LEFT, so steering right gives a negative yaw rate.
##   roll + = right side down (as in BumpResolver roll nudges); lean +1 = lean right.
##
## Hop: position.y is the hull height; velocity.y is the vertical hop velocity. Airborne when
## position.y is above the water or velocity.y > 0. The airtime itself is the hop cooldown.
class_name VesselSimulation
extends RefCounted

# --- Handling -----------------------------------------------------------------
## Lateral grip (1/s): how quickly sideways slip is killed.
const GRIP: float = 4.5
## Grip multiplier while drifting (lower = more sideways slide).
const DRIFT_GRIP_MULT: float = 0.35
## Turn-rate multiplier while drifting.
const DRIFT_TURN_MULT: float = 1.3
## Turn response (1/s) towards the target yaw rate.
const TURN_RESPONSE: float = 9.0
## Speed fraction kept while drifting.
const DRIFT_SPEED_MULT: float = 0.95
## Coasting drag (1/s) with no throttle.
const COAST_DRAG: float = 0.6
## Braking deceleration as a multiple of acceleration.
const BRAKE_MULT: float = 1.6
## Reverse top speed as a fraction of top speed.
const REVERSE_FRACTION: float = 0.25
## Steering authority at zero speed (fraction) and speed at which steering is full.
const LOW_SPEED_STEER: float = 0.35
const FULL_STEER_SPEED: float = 3.0

# --- Boost button (F / Right-Click), Sprint 0 -------------------------------------
## While held, raises the target speed (power-up boosts will layer on later).
const BOOST_BUTTON_BONUS: float = 3.0

# --- Hop (Space) ----------------------------------------------------------------
const HOP_SPEED: float = 4.2      # m/s upward
const HOP_GRAVITY: float = 16.0   # m/s^2
const HOP_TURN_MULT: float = 1.2

# --- River ----------------------------------------------------------------------
## How quickly the part of the current not already carried pulls the vessel (1/s).
const FLOW_COUPLING: float = 1.2
## Bank pushback starts within this distance (m) of a bank.
const BANK_MARGIN: float = 2.5
const BANK_PUSH: float = 7.0          # m/s^2 at the bank line
const BANK_OUTSIDE_PUSH: float = 14.0 # extra m/s^2 per metre outside
const BANK_SCRAPE_DRAG: float = 1.5   # 1/s speed loss while scraping a bank
const BANK_ROLL_KICK: float = 0.9     # rad/s roll-rate kick when hitting a bank at speed
const BANK_HIT_MIN_SPEED: float = 2.0 # m/s into the bank before a roll kick

# --- Roll / balance -------------------------------------------------------------
const ROLL_SPRING_BASE: float = 10.0
const ROLL_SPRING_PER_STABILITY: float = 4.0
const ROLL_DAMP_BASE: float = 2.5
const ROLL_DAMP_PER_STABILITY: float = 0.7
## Outward lean from cornering: roll accel per (m/s * rad/s).
const CORNER_ROLL_GAIN: float = 0.18
## Extra outward lean while drifting.
const DRIFT_ROLL_MULT: float = 1.35
## Turbulence wobble strength (rad/s^2 at turbulence 1, Stability 3).
const TURBULENCE_ROLL_GAIN: float = 3.0
## Counter-lean (Q/E) authority (rad/s^2).
const LEAN_TORQUE: float = 4.0
## Counter-steer authority (rad/s^2 at full steer).
const COUNTER_STEER_TORQUE: float = 1.2
## Wake sideways roll nudge is a roll-rate (rad/s); applied as an acceleration over this time.
const WAKE_NUDGE_TIME: float = 0.25
## Sideways river flow across the hull rocks the boat (eddy lines), rad/s^2 per m/s at Stability 3.
const CROSS_FLOW_ROLL_GAIN: float = 0.15

# --- Wakes (gameplay) -----------------------------------------------------------
const SURF_ACCEL_BONUS: float = 3.0

# --- Capsize --------------------------------------------------------------------
const POST_RECOVERY_INVULN_SEC: float = 1.5
## While capsized the hull drifts with this fraction of the current.
const CAPSIZE_DRIFT_FRACTION: float = 0.7
const CAPSIZE_DRAG: float = 1.2


# ================================================================================
# Public helpers
# ================================================================================

static func forward_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

static func right_of(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))

## Creates a vessel at rest on the water at pos, facing yaw.
static func make_initial_state(peer_id: int, pos: Vector3, yaw: float, river: RiverFlowField) -> VesselState:
	var s: VesselState = VesselState.new()
	s.peer_id = peer_id
	s.position = pos
	s.yaw = yaw
	s.section = 1
	if river != null:
		var rs: RiverSample = river.sample_at_tick(pos, 0)
		s.position.y = rs.water_height
		s.progress_s = rs.progress_s
	return s

## True if the vessel is airborne from a hop (or a drop).
static func is_airborne(s: VesselState, river: RiverFlowField) -> bool:
	if s.velocity.y > 0.001:
		return true
	var water: float = 0.0
	if river != null:
		water = river.sample_at_tick(s.position, s.tick).water_height
	return s.position.y > water + 0.001

## Height (m) of the hull above the water.
static func height_above_water(s: VesselState, river: RiverFlowField) -> float:
	var water: float = 0.0
	if river != null:
		water = river.sample_at_tick(s.position, s.tick).water_height
	return maxf(s.position.y - water, 0.0)

## Horizontal speed (m/s).
static func horizontal_speed_of(s: VesselState) -> float:
	return Vector3(s.velocity.x, 0.0, s.velocity.z).length()

## 0..1+ tilt as a fraction of the capsize limit (HUD balance meter / warning flash).
static func tilt_fraction(s: VesselState, stats: VesselStats) -> float:
	return absf(s.roll) / maxf(stats.capsize_roll_limit, 0.01)

## 0..1 progress through the climb-back-on-board recovery (0 when not capsized).
static func recovery_progress(s: VesselState, stats: VesselStats) -> float:
	if not s.capsized:
		return 0.0
	var total: float = maxf(stats.capsize_recovery_sec, 0.01)
	return clampf(1.0 - s.capsize_timer / total, 0.0, 1.0)


# ================================================================================
# The step
# ================================================================================

static func step(prev: VesselState, input: VesselInput, stats: VesselStats, river: RiverFlowField, wakes: WakeField, course: CourseConfig, dt: float) -> VesselState:
	var s: VesselState = prev.duplicate_state()
	s.tick = prev.tick + 1
	if dt <= 0.0:
		return s
	if input == null:
		input = VesselInput.new()

	var rs: RiverSample = _sample_river(river, prev.position, prev.tick)
	var fwd: Vector3 = forward_of(s.yaw)
	var right: Vector3 = right_of(s.yaw)
	var vel: Vector3 = Vector3(prev.velocity.x, 0.0, prev.velocity.z)
	var flow: Vector3 = Vector3(rs.flow_velocity.x, 0.0, rs.flow_velocity.z)
	var stability: float = maxf(stats.stability, 0.5)
	var stab_scale: float = 3.0 / stability
	var vy: float = prev.velocity.y
	var airborne: bool = vy > 0.001 or prev.position.y > rs.water_height + 0.001

	if s.capsized:
		# --- Capsized: controls locked, drift gently with the current (SPEC 3.5.3).
		airborne = false
		vy = 0.0
		var target_v: Vector3 = flow * CAPSIZE_DRIFT_FRACTION
		vel = vel.lerp(target_v, clampf(CAPSIZE_DRAG * dt, 0.0, 1.0))
		s.yaw_rate = move_toward(s.yaw_rate, 0.0, 2.0 * dt)
		s.yaw = wrapf(s.yaw + s.yaw_rate * dt, -PI, PI)
		s.roll = move_toward(s.roll, 0.0, 3.0 * dt)
		s.roll_rate = 0.0
		s.capsize_timer -= dt
		if s.capsize_timer <= 0.00001:
			s.capsize_timer = 0.0
			s.capsized = false
			s.roll = 0.0
			s.roll_rate = 0.0
			s.invuln_timer = POST_RECOVERY_INVULN_SEC
		var bank_c: Array = _bank_push(river, rs, prev.position, vel, dt)
		vel = bank_c[0]
		s.position.x = prev.position.x + vel.x * dt
		s.position.z = prev.position.z + vel.z * dt
	else:
		if s.invuln_timer > 0.0:
			s.invuln_timer = maxf(s.invuln_timer - dt, 0.0)

		var throttle: float = clampf(input.throttle, -1.0, 1.0)
		var steer: float = clampf(input.steer, -1.0, 1.0)
		var lean: float = clampf(input.lean, -1.0, 1.0)
		if s.finished:
			# After the finish, coast: no more player control.
			throttle = 0.0
			steer = 0.0
			lean = 0.0

		# --- Hop.
		if input.hop_pressed and not airborne and not s.finished:
			airborne = true
			vy = HOP_SPEED

		# --- Drift / carve (Shift): held while moving forward.
		var drifting: bool = input.drift_held and not airborne and not s.finished and vel.dot(fwd) > 3.0

		# --- Wakes (gameplay).
		var surf_boost: float = 0.0
		var wake_roll: float = 0.0
		if wakes != null and not airborne:
			var ws: WakeSample = wakes.sample_wake(prev.position, s.yaw, s.peer_id, stats, prev.tick)
			if ws != null and ws.in_wake:
				surf_boost = maxf(ws.surf_boost, 0.0)
				wake_roll = ws.roll_nudge

		# --- Forward / lateral decomposition relative to the carried current.
		var carried: Vector3 = flow * stats.current_sensitivity
		var rel: Vector3 = vel - carried
		var v_fwd: float = rel.dot(fwd)
		var v_lat: float = rel.dot(right)

		var bonus: float = (BOOST_BUTTON_BONUS if (input.boost_pressed and not s.finished) else 0.0) + surf_boost
		var accel: float = stats.acceleration + (SURF_ACCEL_BONUS if surf_boost > 0.0 else 0.0)
		if throttle > 0.0:
			var target: float = stats.top_speed * throttle + bonus
			if drifting:
				target *= DRIFT_SPEED_MULT
			if v_fwd > target:
				v_fwd = move_toward(v_fwd, target, accel * 0.8 * dt)
			else:
				v_fwd = move_toward(v_fwd, target, accel * dt)
		elif throttle < 0.0:
			var rtarget: float = stats.top_speed * REVERSE_FRACTION * throttle
			if v_fwd > 0.2:
				v_fwd = move_toward(v_fwd, 0.0, accel * BRAKE_MULT * dt)
			else:
				v_fwd = move_toward(v_fwd, rtarget, accel * dt)
		else:
			if v_fwd > bonus:
				v_fwd = move_toward(v_fwd, bonus, (COAST_DRAG * v_fwd + accel * 0.25) * dt)
			else:
				v_fwd = move_toward(v_fwd, bonus, accel * 0.5 * dt)

		# --- Lateral grip (drift = slide).
		var grip: float = GRIP * (DRIFT_GRIP_MULT if drifting else 1.0)
		if airborne:
			grip *= 0.5
		v_lat *= exp(-grip * dt)

		# --- Steering.
		var speed_authority: float = lerpf(LOW_SPEED_STEER, 1.0, clampf(absf(v_fwd) / FULL_STEER_SPEED, 0.0, 1.0))
		var turn_mult: float = (DRIFT_TURN_MULT if drifting else 1.0) * (HOP_TURN_MULT if airborne else 1.0)
		var reverse_sign: float = -1.0 if v_fwd < -0.2 else 1.0
		var target_yaw_rate: float = -steer * stats.turn_rate * turn_mult * speed_authority * reverse_sign
		var yaw_rate: float = lerpf(s.yaw_rate, target_yaw_rate, clampf(TURN_RESPONSE * dt, 0.0, 1.0))
		var new_yaw: float = wrapf(s.yaw + yaw_rate * dt, -PI, PI)
		s.yaw_rate = yaw_rate

		# Hull rotates, momentum does not: re-express relative velocity in the new heading.
		var rel_world: Vector3 = fwd * v_fwd + right * v_lat
		fwd = forward_of(new_yaw)
		right = right_of(new_yaw)
		s.yaw = new_yaw
		v_fwd = rel_world.dot(fwd)
		v_lat = rel_world.dot(right)

		vel = carried + fwd * v_fwd + right * v_lat
		# The un-carried part of the current still drags the hull along over time.
		var follow: float = clampf(FLOW_COUPLING * dt, 0.0, 1.0)
		vel += (flow - carried) * follow

		# --- Bank pushback.
		var bank_res: Array = _bank_push(river, rs, prev.position, vel, dt)
		vel = bank_res[0]
		var bank_hit_speed: float = bank_res[1]
		s.position.x = prev.position.x + vel.x * dt
		s.position.z = prev.position.z + vel.z * dt

		# --- Hop vertical motion.
		if airborne:
			vy -= HOP_GRAVITY * dt

		# --- Roll / balance.
		var spring: float = ROLL_SPRING_BASE + ROLL_SPRING_PER_STABILITY * stability
		var damp: float = ROLL_DAMP_BASE + ROLL_DAMP_PER_STABILITY * stability
		var roll_acc: float = -spring * s.roll - damp * s.roll_rate
		# Cornering: outward lean (turning right = negative yaw_rate -> negative roll = left side down).
		roll_acc += v_fwd * yaw_rate * CORNER_ROLL_GAIN * (DRIFT_ROLL_MULT if drifting else 1.0) * stab_scale
		# Turbulence wobble (deterministic function of tick, position and peer).
		if rs.turbulence > 0.0:
			var phase: float = float(s.tick) * 0.21 + prev.position.x * 0.37 + prev.position.z * 0.23 + float(s.peer_id) * 1.7
			var wobble: float = sin(phase) * 0.7 + sin(phase * 2.3 + 1.1) * 0.3
			roll_acc += wobble * rs.turbulence * TURBULENCE_ROLL_GAIN * stab_scale
		# Cross flow across the hull.
		roll_acc += flow.dot(right) * CROSS_FLOW_ROLL_GAIN * stab_scale
		# Sideways wake crossing.
		roll_acc += wake_roll / WAKE_NUDGE_TIME
		# Bank hit at speed: knocked away from the bank.
		if bank_hit_speed > BANK_HIT_MIN_SPEED:
			var away: float = _toward_centre_lateral_sign(rs, prev.position)
			s.roll_rate += away * BANK_ROLL_KICK * bank_hit_speed / 10.0 * stab_scale
		# Player balance: lean +1 = lean right = positive roll. Counter-lean opposes the tilt.
		roll_acc += lean * LEAN_TORQUE
		# Counter-steer shifts weight (steer right -> lean right).
		roll_acc += steer * COUNTER_STEER_TORQUE

		s.roll_rate += roll_acc * dt
		s.roll += s.roll_rate * dt

		# --- Capsize check (Greg: capsizing is the main delay risk).
		var limit: float = stats.capsize_roll_limit
		if s.invuln_timer > 0.0:
			# Post-recovery protection: cannot be chain-flipped; tilt is clamped below the limit.
			var safe: float = limit * 0.85
			if absf(s.roll) > safe:
				s.roll = signf(s.roll) * safe
				s.roll_rate *= 0.5
		elif absf(s.roll) > limit and not s.finished:
			s.capsized = true
			s.capsize_timer = stats.capsize_recovery_sec
			s.roll_rate = 0.0
			airborne = false
			vy = 0.0

	# --- Vertical position.
	var rs_after: RiverSample = _sample_river(river, s.position, s.tick)
	if airborne:
		s.position.y = prev.position.y + vy * dt
		if vy < 0.0 and s.position.y <= rs_after.water_height:
			airborne = false
			vy = 0.0
			s.position.y = rs_after.water_height
	else:
		s.position.y = rs_after.water_height
		vy = 0.0
	s.velocity = Vector3(vel.x, vy, vel.z)
	s.speed = Vector3(vel.x, 0.0, vel.z).length()

	# --- Progress / sections / finish (point-to-point, 3 timed sections).
	s.progress_s = rs_after.progress_s
	if course != null:
		s.section = course.section_for_progress(s.progress_s)
		if course.is_loop:
			s.section = maxi(prev.section, 1)
		if not s.finished and course.is_past_finish(s.progress_s):
			s.finished = true
			s.finish_time = float(s.tick) * dt
	else:
		s.section = maxi(prev.section, 1)
	return s


# ================================================================================
# Internals
# ================================================================================

static func _sample_river(river: RiverFlowField, pos: Vector3, tick: int) -> RiverSample:
	if river == null:
		var r: RiverSample = RiverSample.new()
		r.in_river = true
		r.bank_distance = 1000.0
		return r
	var rs: RiverSample = river.sample_at_tick(pos, tick)
	if rs == null:
		rs = RiverSample.new()
		rs.in_river = true
		rs.bank_distance = 1000.0
	return rs

## Gentle bank pushback that keeps boats inside the channel.
## Returns [new_velocity, speed component into the bank].
static func _bank_push(river: RiverFlowField, rs: RiverSample, pos: Vector3, vel: Vector3, dt: float) -> Array:
	if river == null or rs.bank_distance > BANK_MARGIN:
		return [vel, 0.0]
	var to_centre: Vector3 = rs.nearest_center - pos
	to_centre.y = 0.0
	if to_centre.length() < 0.001:
		return [vel, 0.0]
	to_centre = to_centre.normalized()
	var depth: float = BANK_MARGIN - rs.bank_distance
	var push: float = BANK_PUSH * clampf(depth / BANK_MARGIN, 0.0, 1.0)
	if rs.bank_distance < 0.0:
		push += BANK_OUTSIDE_PUSH * -rs.bank_distance
	var hit: float = 0.0
	var toward_bank: float = -vel.dot(to_centre)
	if toward_bank > 0.0:
		hit = toward_bank
		var near: float = clampf(1.0 - rs.bank_distance / BANK_MARGIN, 0.0, 1.0)
		vel += to_centre * toward_bank * clampf(4.0 * near * dt * 10.0, 0.0, 1.0)
		vel *= maxf(1.0 - BANK_SCRAPE_DRAG * dt * near, 0.0)
	vel += to_centre * push * dt
	return [vel, hit]

## +1 if the centreline lies to the vessel's right, -1 if to its left (roll away from the bank).
static func _toward_centre_lateral_sign(rs: RiverSample, pos: Vector3) -> float:
	var to_centre: Vector3 = rs.nearest_center - pos
	to_centre.y = 0.0
	var right: Vector3 = Vector3.UP.cross(rs.tangent)
	var d: float = to_centre.dot(right)
	return -signf(d) if absf(d) > 0.0001 else 0.0
