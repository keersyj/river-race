## Deterministic vessel simulation for Keersy River Race v0.2.0 (src/vessels/).
##
## step() is a pure function: same (prev, input, stats, river, wakes, course, dt) -> same result,
## bit for bit. Client prediction and the authoritative server call it identically.
class_name VesselSimulation
extends RefCounted

# --- Handling -----------------------------------------------------------------
const GRIP: float = 4.5
const DRIFT_GRIP_MULT: float = 0.35
const DRIFT_TURN_MULT: float = 1.3
const TURN_RESPONSE: float = 9.0
const DRIFT_SPEED_MULT: float = 0.95
const COAST_DRAG: float = 0.6
const BRAKE_MULT: float = 1.6
const REVERSE_FRACTION: float = 0.25
const LOW_SPEED_STEER: float = 0.35
const FULL_STEER_SPEED: float = 3.0

# --- v0.5.0 Energy & Effort System (replaces Boost button & old stamina) ------
const ENERGY_MAX: float = 100.0
const STAMINA_MAX: float = ENERGY_MAX
const EFFORT_SUSTAIN: float = 1.0 / 3.0
const EFFORT_TWO_THIRDS: float = 2.0 / 3.0
const ENERGY_RECOVER_RATE: float = 25.0          # 0 -> 100 in 4.0 s at effort <= 1/3
const ENERGY_DRAIN_TWO_THIRDS: float = 100.0 / 12.0  # 100 -> 0 in 12.0 s at effort = 2/3
const ENERGY_DRAIN_FULL: float = 25.0            # 100 -> 0 in 4.0 s at effort = 1.0
const STAMINA_REFILL_RATE: float = ENERGY_RECOVER_RATE
const STAMINA_DRAIN_RATE: float = ENERGY_DRAIN_FULL
const STAMINA_RECOVER_THRESHOLD: float = ENERGY_MAX  # v0.5.1: 1/3 cap lifts only once energy is back to 100%
const BOOST_BUTTON_BONUS: float = 0.0            # Legacy boost button removed in v0.5.0

# --- Hop & Jump Tricks (v0.2.0) -----------------------------------------------
const HOP_SPEED: float = 4.2
const HOP_GRAVITY: float = 16.0
const HOP_TURN_MULT: float = 1.2
const TRICK_MIN_HEIGHT: float = 0.15
const TRICK_DUR_ROLL: float = 0.52
const TRICK_DUR_SPIN: float = 0.68
const TRICK_DUR_FLIP: float = 0.82
const LANDING_BOOST_BONUS: float = 4.0
# --- v0.3.0: Stamina-Cost Jumping & Hold-Jump Underwater Dive ----------------
const HOP_STAMINA_COST: float = 8.0
const HOP_EXHAUSTED_SCALE: float = 0.72
const DIVE_MIN_PEAK_HEIGHT: float = 0.45
const DIVE_BASE_SEC: float = 0.55
const DIVE_SEC_PER_M: float = 0.22
const DIVE_MIN_SEC: float = 0.65
const DIVE_MAX_SEC: float = 2.60
const DIVE_GLIDE_BONUS: float = 1.2
const WATERFALL_LIP_LAUNCH_VY: float = 3.2

# --- Power-Up Stat Multipliers & Hazards (v0.2.0) -----------------------------
const SPEED_BOOST_MULT: float = 1.35
const OUTBOARD_MOTOR_SPEED_MULT: float = 1.48
const OUTBOARD_MOTOR_ACCEL_MULT: float = 1.60
const OUTBOARD_MOTOR_BONUS: float = 3.2
const ENERGY_DRINK_SPEED_MULT: float = 1.24
const ENERGY_DRINK_ACCEL_MULT: float = 1.25
const ENERGY_DRINK_BONUS: float = 1.3
const MANOEUVRE_TURN_MULT: float = 1.45
const MANOEUVRE_STABILITY_BONUS: float = 1.5
const SHALLOW_DRAG_SPEED_MULT: float = 0.50
const SHALLOW_EXTRA_DRAG: float = 4.6
const ANCHOR_SPEED_MULT: float = 0.55
const CLEAR_HOLD_DURATION_SEC: float = 2.5
const MINE_COOLDOWN_SEC: float = 1.6

# --- River --------------------------------------------------------------------
const FLOW_COUPLING: float = 1.2
const BANK_MARGIN: float = 2.5
const BANK_PUSH: float = 7.0
const BANK_OUTSIDE_PUSH: float = 14.0
const BANK_SCRAPE_DRAG: float = 1.5
const BANK_ROLL_KICK: float = 0.9
const BANK_HIT_MIN_SPEED: float = 2.0

# --- Roll / balance -----------------------------------------------------------
const ROLL_SPRING_BASE: float = 10.0
const ROLL_SPRING_PER_STABILITY: float = 4.0
const ROLL_DAMP_BASE: float = 2.5
const ROLL_DAMP_PER_STABILITY: float = 0.7
const CORNER_ROLL_GAIN: float = 0.18
const DRIFT_ROLL_MULT: float = 1.35
const TURBULENCE_ROLL_GAIN: float = 3.0
const LEAN_TORQUE: float = 4.0
const COUNTER_STEER_TORQUE: float = 1.2
const WAKE_NUDGE_TIME: float = 0.25
const CROSS_FLOW_ROLL_GAIN: float = 0.15

# --- Wakes (gameplay) ---------------------------------------------------------
const SURF_ACCEL_BONUS: float = 3.0

# --- Capsize ------------------------------------------------------------------
const POST_RECOVERY_INVULN_SEC: float = 1.5
const CAPSIZE_DRIFT_FRACTION: float = 0.7
const CAPSIZE_DRAG: float = 1.2


## v0.2.1 Tidal Bore: bow alignment (fwd · downstream tangent) needed for a clean launch.
const BORE_BOW_ALIGN: float = 0.55
const BORE_LAUNCH_VY: float = 8.2
const BORE_BROADSIDE_ROLL_RATE: float = 7.0
const BORE_BROADSIDE_SLOW: float = 3.0

static func forward_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

static func right_of(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))

static func make_initial_state(peer_id: int, pos: Vector3, yaw: float, river: RiverFlowField) -> VesselState:
	var s: VesselState = VesselState.new()
	s.peer_id = peer_id
	s.position = pos
	s.yaw = yaw
	s.section = 1
	s.stamina = STAMINA_MAX
	if river != null:
		var rs: RiverSample = river.sample_at_tick(pos, 0)
		s.position.y = rs.water_height
		s.progress_s = rs.progress_s
	return s

static func is_airborne(s: VesselState, river: RiverFlowField) -> bool:
	if s.velocity.y > 0.001:
		return true
	var water: float = 0.0
	if river != null:
		water = river.sample_at_near_s(s.position, s.progress_s, s.tick).water_height
	return s.position.y > water + 0.001

static func height_above_water(s: VesselState, river: RiverFlowField) -> float:
	var water: float = 0.0
	if river != null:
		water = river.sample_at_near_s(s.position, s.progress_s, s.tick).water_height
	return maxf(s.position.y - water, 0.0)

static func horizontal_speed_of(s: VesselState) -> float:
	return Vector3(s.velocity.x, 0.0, s.velocity.z).length()

static func tilt_fraction(s: VesselState, stats: VesselStats) -> float:
	return absf(s.roll) / maxf(stats.capsize_roll_limit, 0.01)

static func recovery_progress(s: VesselState, stats: VesselStats) -> float:
	if not s.capsized:
		return 0.0
	var total: float = maxf(stats.capsize_recovery_sec, 0.01)
	return clampf(1.0 - s.capsize_timer / total, 0.0, 1.0)

## v0.5.0: Net energy change rate (units/sec) as a smooth function of effort in [0, 1].
##   effort <= 1/3  -> +25.0 / s (sustainable indefinitely; empty -> full in 4.0 s)
##   effort = 2/3   -> -100/12 / s (full -> empty in 12.0 s)
##   effort = 1.0   -> -25.0 / s (full -> empty in 4.0 s)
static func energy_rate_for_effort(effort: float) -> float:
	var e: float = clampf(effort, 0.0, 1.0)
	if e <= EFFORT_SUSTAIN:
		return ENERGY_RECOVER_RATE
	if e <= EFFORT_TWO_THIRDS:
		var t: float = (e - EFFORT_SUSTAIN) / (EFFORT_TWO_THIRDS - EFFORT_SUSTAIN)
		return lerpf(ENERGY_RECOVER_RATE, -ENERGY_DRAIN_TWO_THIRDS, t)
	var t2: float = (e - EFFORT_TWO_THIRDS) / (1.0 - EFFORT_TWO_THIRDS)
	return lerpf(-ENERGY_DRAIN_TWO_THIRDS, -ENERGY_DRAIN_FULL, t2)

## v0.5.0: Maps |throttle| in [0, 1] to a smooth speed multiplier on top_speed.
##   0    -> 0.00 (drift with current)
##   1/3  -> 0.55 (modest sustainable cruise)
##   2/3  -> 0.95 (strong race pace)
##   1.0  -> 1.32 (strong sprint burst)
static func throttle_speed_factor(abs_throttle: float) -> float:
	var a: float = clampf(abs_throttle, 0.0, 1.0)
	if a <= EFFORT_SUSTAIN:
		return lerpf(0.0, 0.55, a / EFFORT_SUSTAIN)
	if a <= EFFORT_TWO_THIRDS:
		return lerpf(0.55, 0.95, (a - EFFORT_SUSTAIN) / (EFFORT_TWO_THIRDS - EFFORT_SUSTAIN))
	return lerpf(0.95, 1.32, (a - EFFORT_TWO_THIRDS) / (1.0 - EFFORT_TWO_THIRDS))

static func _trick_duration(t_type: int) -> float:
	match t_type:
		VesselState.TRICK_BARREL_ROLL: return TRICK_DUR_ROLL
		VesselState.TRICK_SPIN_360: return TRICK_DUR_SPIN
		VesselState.TRICK_BACKFLIP: return TRICK_DUR_FLIP
		_: return 0.6


static func step(prev: VesselState, input: VesselInput, stats: VesselStats, river: RiverFlowField, wakes: WakeField, course: CourseConfig, dt: float) -> VesselState:
	var s: VesselState = prev.duplicate_state()
	s.tick = prev.tick + 1
	if dt <= 0.0:
		return s
	if input == null:
		input = VesselInput.new()

	if s.landing_boost_timer > 0.0:
		s.landing_boost_timer = maxf(s.landing_boost_timer - dt, 0.0)
	if s.landing_popup_timer > 0.0:
		s.landing_popup_timer = maxf(s.landing_popup_timer - dt, 0.0)
		if s.landing_popup_timer <= 0.0:
			s.last_landing_result = VesselState.LANDING_NONE
	if s.active_boost_timer > 0.0:
		s.active_boost_timer = maxf(s.active_boost_timer - dt, 0.0)
		if s.active_boost_timer <= 0.0:
			s.active_boost_type = VesselState.ITEM_NONE
	if s.hook_timer > 0.0:
		s.hook_timer = maxf(s.hook_timer - dt, 0.0)
		if s.hook_timer <= 0.0:
			s.hook_target_peer = 0
			s.hooked_by_peer = 0
	if s.anchor_timer > 0.0:
		s.anchor_timer = maxf(s.anchor_timer - dt, 0.0)
		if s.anchor_timer <= 0.0:
			s.anchored = false
	if s.mine_hit_timer > 0.0:
		s.mine_hit_timer = maxf(s.mine_hit_timer - dt, 0.0)
	s.water_cannon_timer = maxf(prev.water_cannon_timer - dt, 0.0)
	s.water_blind_timer = maxf(prev.water_blind_timer - dt, 0.0)
	if s.bump_skid_timer > 0.0:
		s.bump_skid_timer = maxf(s.bump_skid_timer - dt, 0.0)
		if s.bump_skid_timer <= 0.0001:
			s.bump_decel_torque = 0.0
	if s.dodge_popup_timer > 0.0:
		s.dodge_popup_timer = maxf(s.dodge_popup_timer - dt, 0.0)
		if s.dodge_popup_timer <= 0.0:
			s.dodge_popup_item = VesselState.ITEM_NONE
	if s.submerged:
		s.submerge_timer = maxf(s.submerge_timer - dt, 0.0)
		if s.submerge_timer <= 0.0001:
			s.submerged = false
			s.submerge_timer = 0.0
			s.peak_air_height = 0.0

	var rs: RiverSample = _sample_river(river, prev.position, prev.tick, prev.progress_s if prev.tick > 0 else -1.0)
	var fwd: Vector3 = forward_of(s.yaw)
	var right: Vector3 = right_of(s.yaw)
	var vel: Vector3 = Vector3(prev.velocity.x, 0.0, prev.velocity.z)
	var vel_before_step: Vector3 = vel
	var flow: Vector3 = Vector3(rs.flow_velocity.x, 0.0, rs.flow_velocity.z)
	if river != null and river.has_method(&"bore_surge_at"):
		flow += river.call(&"bore_surge_at", rs, prev.tick)

	var has_speed_boost: bool = s.active_boost_type == VesselState.ITEM_BOOST_SPEED and s.active_boost_timer > 0.0
	var has_motor_boost: bool = s.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR and s.active_boost_timer > 0.0
	var has_drink_boost: bool = s.active_boost_type == VesselState.ITEM_ENERGY_DRINK and s.active_boost_timer > 0.0
	var has_manoeuvre_boost: bool = s.active_boost_type == VesselState.ITEM_BOOST_MANOEUVRE and s.active_boost_timer > 0.0
	var has_mass_boost: bool = s.active_boost_type == VesselState.ITEM_BOOST_MASS and s.active_boost_timer > 0.0

	var stability: float = maxf(stats.stability + (MANOEUVRE_STABILITY_BONUS if has_manoeuvre_boost else 0.0), 0.5)
	var stab_scale: float = 3.0 / stability
	var vy: float = prev.velocity.y
	var airborne: bool = vy > 0.001 or prev.position.y > rs.water_height + 0.001

	if s.capsized:
		airborne = false
		vy = 0.0
		s.is_paddling = false
		s.submerged = false
		s.submerge_timer = 0.0
		s.peak_air_height = 0.0
		s.air_time = 0.0
		s.air_height = 0.0
		s.trick_type = VesselState.TRICK_NONE
		s.trick_progress = 0.0
		s.trick_count = 0
		s.stamina = minf(s.stamina + STAMINA_REFILL_RATE * dt, STAMINA_MAX)
		if s.exhausted and s.stamina >= STAMINA_RECOVER_THRESHOLD:
			s.exhausted = false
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

		# --- v0.3.3: Solid Bridge Pier collision — bounce to a dead standstill! ---
		if not s.finished and river != null and river.has_method(&"get_bridge_piers"):
			var piers: Array = river.call(&"get_bridge_piers")
			for pier: Dictionary in piers:
				var p_pos: Vector3 = pier["pos"]
				var p_tan: Vector3 = pier["tangent"]
				var p_right: Vector3 = pier["right"]
				var hx: float = float(pier["half_x"])
				var hz: float = float(pier["half_z"])
				var d_p: Vector3 = s.position - p_pos
				d_p.y = 0.0
				var lx: float = d_p.dot(p_right)
				var lz: float = d_p.dot(p_tan)
				var cx: float = clampf(lx, -hx, hx)
				var cz: float = clampf(lz, -hz, hz)
				var dx: float = lx - cx
				var dz: float = lz - cz
				var dist2: float = dx * dx + dz * dz
				var rad: float = stats.collision_radius
				if dist2 < rad * rad:
					var n_world: Vector3
					var push_dist: float
					if dist2 > 1e-6:
						var dist: float = sqrt(dist2)
						n_world = (p_right * (dx / dist) + p_tan * (dz / dist)).normalized()
						push_dist = (rad - dist) + 0.08
					else:
						# Inside pier box: push out along nearest face
						var pen_x: float = hx - absf(lx)
						var pen_z: float = hz - absf(lz)
						if pen_x < pen_z:
							n_world = p_right * (1.0 if lx >= 0.0 else -1.0)
							push_dist = pen_x + rad + 0.08
						else:
							n_world = p_tan * (1.0 if lz >= 0.0 else -1.0)
							push_dist = pen_z + rad + 0.08
					s.position.x += n_world.x * push_dist
					s.position.z += n_world.z * push_dist
					var impact_spd: float = maxf(-vel.dot(n_world), vel.length())
					# Kill forward momentum completely and apply a small recoil bounce away from the pier!
					var recoil: float = clampf(impact_spd * 0.14, 0.25, 1.35)
					vel = n_world * recoil
					var jolt_s: float = 1.0 if n_world.dot(right) >= 0.0 else -1.0
					s.roll_rate += jolt_s * clampf(impact_spd * 0.22, 0.8, 2.8) * stab_scale
					break
		vel = _resolve_boulder_and_tree_collisions(s, vel, right, stats, river, stab_scale, false)
	else:
		if s.invuln_timer > 0.0:
			s.invuln_timer = maxf(s.invuln_timer - dt, 0.0)

		var throttle: float = clampf(input.throttle, -1.0, 1.0)
		var steer: float = clampf(input.steer, -1.0, 1.0)
		var lean: float = clampf(input.lean, -1.0, 1.0)
		if s.finished:
			throttle = 0.0
			steer = 0.0
			lean = 0.0

		# --- Hook / Anchor Hold-to-Remove (Jasper's exact rule!) ---
		var has_attachment: bool = (s.hooked_by_peer > 0) or s.anchored
		var is_clearing: bool = false
		if has_attachment and not s.finished:
			if input.clear_held and throttle <= 0.05:
				is_clearing = true
				s.clear_progress = minf(s.clear_progress + dt / CLEAR_HOLD_DURATION_SEC, 1.0)
				if s.clear_progress >= 1.0:
					s.anchored = false
					s.anchor_timer = 0.0
					s.hooked_by_peer = 0
					s.hook_timer = 0.0
					s.clear_progress = 0.0
					is_clearing = false
			elif throttle > 0.05:
				s.clear_progress = maxf(s.clear_progress - dt * 1.5, 0.0)
		else:
			s.clear_progress = 0.0

		# --- v0.5.0 Energy Bar & Effort Cap (replaces Boost button) ---
		if s.exhausted and s.stamina >= STAMINA_RECOVER_THRESHOLD:
			s.exhausted = false
		# v0.5.1: steering and throttle are independent. No unit-circle normalization, so
		# steering never reduces throttle, and effort / energy depends only on |throttle|.
		# The exhaustion cap applies only to throttle; steering keeps full strength.
		if s.exhausted and absf(throttle) > EFFORT_SUSTAIN:
			throttle = signf(throttle) * EFFORT_SUSTAIN
		var effort: float = 0.0 if (s.finished or is_clearing) else absf(throttle)
		var energy_rate: float = energy_rate_for_effort(effort)
		s.stamina = clampf(s.stamina + energy_rate * dt, 0.0, ENERGY_MAX)
		if s.stamina <= 0.001 and energy_rate < 0.0:
			s.stamina = 0.0
			s.exhausted = true
		elif s.exhausted and s.stamina >= STAMINA_RECOVER_THRESHOLD:
			s.exhausted = false
		var can_boost: bool = (not s.exhausted) and effort > EFFORT_TWO_THIRDS

		# --- Hop & Jump Ramps ---
		var carried: Vector3 = flow * stats.current_sensitivity * (ANCHOR_SPEED_MULT if s.anchored else 1.0)
		var rel: Vector3 = vel - carried
		var v_fwd: float = rel.dot(fwd)
		var v_lat: float = rel.dot(right)

		if not airborne and not s.submerged and not s.finished:
			if river != null and river.has_method(&"sample_waterfall_lip"):
				var wf: Dictionary = river.call(&"sample_waterfall_lip", prev.position)
				if not wf.is_empty() and vel.dot(rs.tangent) > 2.5:
					airborne = true
					vy = maxf(vy, WATERFALL_LIP_LAUNCH_VY)
					s.air_time = 0.0
					s.peak_air_height = 0.0
					s.trick_type = VesselState.TRICK_NONE
					s.trick_progress = 0.0
					s.trick_count = 0
			if not airborne and river != null and river.has_method(&"sample_ramp"):
				var ramp: Dictionary = river.call(&"sample_ramp", prev.position)
				if not ramp.is_empty() and vel.dot(fwd) > 2.5:
					airborne = true
					var spd_scale: float = clampf(vel.dot(fwd) / maxf(stats.top_speed * 0.7, 1.0), 0.78, 1.15)
					vy = float(ramp["launch_vy"]) * spd_scale
					s.air_time = 0.0
					s.peak_air_height = 0.0
					s.trick_type = VesselState.TRICK_NONE
					s.trick_progress = 0.0
					s.trick_count = 0
			if not airborne and input.hop_pressed:
				airborne = true
				var base_imp: float = stats.jump_impulse if stats.jump_impulse > 0.1 else HOP_SPEED
				if s.stamina >= HOP_STAMINA_COST and not s.exhausted:
					s.stamina = maxf(s.stamina - HOP_STAMINA_COST, 0.0)
					vy = base_imp
				else:
					s.stamina = maxf(s.stamina - HOP_STAMINA_COST, 0.0)
					vy = base_imp * HOP_EXHAUSTED_SCALE
				s.air_time = 0.0
				s.peak_air_height = 0.0
				s.trick_type = VesselState.TRICK_NONE
				s.trick_progress = 0.0
				s.trick_count = 0

		# --- v0.2.1 Tidal Bore Wave: bow-first / hop = clean launch; broadside = heavy roll slam ---
		if river != null and river.has_method(&"bore_strength_at") and not s.finished:
			var bore_tick: int = prev.tick
			var bore_b: float = float(river.call(&"bore_strength_at", rs.progress_s, bore_tick))
			var bore_crest_s: float = float(river.call(&"bore_s_at_tick", bore_tick))
			# Rising (upstream-facing) front face of the crest, where the wave hits an oncoming boat.
			var on_front: bool = bore_b >= 0.22 and bore_b <= 0.85 and rs.progress_s <= bore_crest_s
			if on_front:
				var bow_align: float = fwd.dot(rs.tangent)
				if input.hop_pressed or bow_align >= BORE_BOW_ALIGN:
					# Clean launch over the crest: big air, ready for a mid-air trick.
					if not airborne or vy < BORE_LAUNCH_VY:
						if not airborne:
							s.air_time = 0.0
							s.trick_type = VesselState.TRICK_NONE
							s.trick_progress = 0.0
							s.trick_count = 0
						airborne = true
						vy = maxf(vy, BORE_LAUNCH_VY * (1.12 if input.hop_pressed else 1.0))
					s.roll_rate *= 0.6
				elif not airborne:
					# Broadside / skew: the wall of water slams the hull sideways.
					var river_right: Vector3 = Vector3.UP.cross(rs.tangent).normalized()
					var side_amt: float = fwd.dot(river_right)
					var slam_sign: float = signf(side_amt) if absf(side_amt) > 0.05 else 1.0
					var skew: float = clampf(1.0 - maxf(bow_align, 0.0) / BORE_BOW_ALIGN, 0.35, 1.0)
					s.roll_rate += slam_sign * BORE_BROADSIDE_ROLL_RATE * skew * stab_scale * bore_b * dt * 12.0
					vel += -rs.tangent * BORE_BROADSIDE_SLOW * bore_b * dt * 6.0

		# --- Mid-Air Tricks ---
		var cur_height: float = maxf(prev.position.y - rs.water_height, 0.0)
		if airborne:
			s.air_time += dt
			if cur_height > TRICK_MIN_HEIGHT and s.trick_type == VesselState.TRICK_NONE and not s.finished:
				if absf(lean) > 0.3:
					s.trick_type = VesselState.TRICK_BARREL_ROLL
					s.trick_progress = 0.0
				elif input.drift_held:
					s.trick_type = VesselState.TRICK_SPIN_360
					s.trick_progress = 0.0
				elif input.backflip_pressed and s.air_time > 0.14:
					# v0.4.1: Backflip is on its own key (B); Space / Jump only hops & dives.
					s.trick_type = VesselState.TRICK_BACKFLIP
					s.trick_progress = 0.0
			if s.trick_type != VesselState.TRICK_NONE:
				s.trick_progress += dt / _trick_duration(s.trick_type)
				if s.trick_progress >= 1.0:
					s.trick_count = mini(s.trick_count + 1, 7)
					s.trick_type = VesselState.TRICK_NONE
					s.trick_progress = 0.0

		# --- Paddling state ---
		s.is_paddling = (not airborne) and (not s.submerged) and (not s.finished) and (throttle > 0.05) and (not is_clearing)

		# --- Drift / carve ---
		var drifting: bool = input.drift_held and not airborne and not s.finished and vel.dot(fwd) > 3.0

		# --- Wakes ---
		var surf_boost: float = 0.0
		var wake_roll: float = 0.0
		if wakes != null and not airborne and not s.submerged:
			var ws: WakeSample = wakes.sample_wake(prev.position, s.yaw, s.peer_id, stats, prev.tick)
			if ws != null and ws.in_wake:
				surf_boost = maxf(ws.surf_boost, 0.0)
				wake_roll = ws.roll_nudge

		# --- Forward speed & acceleration ---
		var spd_mult: float = 1.0
		if has_motor_boost:
			spd_mult = OUTBOARD_MOTOR_SPEED_MULT
		elif has_speed_boost:
			spd_mult = SPEED_BOOST_MULT
		elif has_drink_boost:
			spd_mult = ENERGY_DRINK_SPEED_MULT
		var top_spd: float = stats.top_speed * spd_mult
		if s.anchored:
			top_spd *= ANCHOR_SPEED_MULT
		var bonus: float = (DIVE_GLIDE_BONUS if s.submerged else 0.0) \
			+ (LANDING_BOOST_BONUS if s.landing_boost_timer > 0.0 else 0.0) \
			+ (OUTBOARD_MOTOR_BONUS if has_motor_boost else (ENERGY_DRINK_BONUS if has_drink_boost else 0.0)) \
			+ surf_boost
		var shallow_f: float = rs.shallow_factor if (not airborne and not s.submerged) else 0.0
		if shallow_f > 0.01:
			top_spd *= lerpf(1.0, SHALLOW_DRAG_SPEED_MULT, shallow_f)
			bonus *= lerpf(1.0, 0.40, shallow_f)
		if s.anchored:
			bonus *= 0.45
		var accel_mult: float = OUTBOARD_MOTOR_ACCEL_MULT if has_motor_boost else (SPEED_BOOST_MULT if has_speed_boost else (ENERGY_DRINK_ACCEL_MULT if has_drink_boost else 1.0))
		var accel: float = stats.acceleration * accel_mult \
			+ (SURF_ACCEL_BONUS if surf_boost > 0.0 else 0.0)

		if throttle > 0.0 and not is_clearing:
			var target: float = top_spd * throttle_speed_factor(throttle) + bonus
			if drifting:
				target *= DRIFT_SPEED_MULT
			if v_fwd > target:
				v_fwd = move_toward(v_fwd, target, accel * 0.8 * dt)
			else:
				v_fwd = move_toward(v_fwd, target, accel * dt)
		elif throttle < 0.0 and not is_clearing:
			var rtarget: float = -top_spd * REVERSE_FRACTION * throttle_speed_factor(absf(throttle))
			if v_fwd > 0.2:
				v_fwd = move_toward(v_fwd, 0.0, accel * BRAKE_MULT * dt)
			else:
				v_fwd = move_toward(v_fwd, rtarget, accel * dt)
		else:
			var drag_rate: float = (COAST_DRAG * (0.65 if s.submerged else 1.0) * absf(v_fwd) + accel * 0.25) * (1.8 if s.anchored else 1.0)
			if v_fwd > bonus:
				v_fwd = move_toward(v_fwd, bonus, drag_rate * dt)
			else:
				v_fwd = move_toward(v_fwd, bonus, accel * 0.5 * dt)

		# --- Shallow riverbed bottom-drag (hull scraping sandbar/pebbles!) ---
		if shallow_f > 0.01 and v_fwd > top_spd * 0.55:
			v_fwd = move_toward(v_fwd, top_spd * 0.55, SHALLOW_EXTRA_DRAG * shallow_f * dt)

		# --- Lateral grip ---
		var grip: float = GRIP * (DRIFT_GRIP_MULT if drifting else 1.0)
		if airborne:
			grip *= 0.45
		v_lat *= exp(-grip * dt)

		# --- Steering ---
		var speed_authority: float = lerpf(LOW_SPEED_STEER, 1.0, clampf(absf(v_fwd) / FULL_STEER_SPEED, 0.0, 1.0))
		var turn_mult: float = (DRIFT_TURN_MULT if drifting else 1.0) 			* (HOP_TURN_MULT if airborne else 1.0) 			* (MANOEUVRE_TURN_MULT if has_manoeuvre_boost else 1.0)
		var reverse_sign: float = -1.0 if v_fwd < -0.2 else 1.0
		var target_yaw_rate: float = -steer * stats.turn_rate * turn_mult * speed_authority * reverse_sign
		var yaw_rate: float = lerpf(s.yaw_rate, target_yaw_rate, clampf(TURN_RESPONSE * dt, 0.0, 1.0))
		var new_yaw: float = wrapf(s.yaw + yaw_rate * dt, -PI, PI)
		s.yaw_rate = yaw_rate

		var rel_world: Vector3 = fwd * v_fwd + right * v_lat
		fwd = forward_of(new_yaw)
		right = right_of(new_yaw)
		s.yaw = new_yaw
		v_fwd = rel_world.dot(fwd)
		v_lat = rel_world.dot(right)

		vel = carried + fwd * v_fwd + right * v_lat
		var follow: float = clampf(FLOW_COUPLING * (0.35 if s.anchored else 1.0) * dt, 0.0, 1.0)
		vel += (flow * (ANCHOR_SPEED_MULT if s.anchored else 1.0) - carried) * follow

		# --- Floating River Mine collision check ---
		if not airborne and s.mine_hit_timer <= 0.0 and not s.finished and river != null and river.has_method(&"get_river_mines"):
			var mines: Array = river.call(&"get_river_mines")
			for mine: Dictionary in mines:
				var mp: Vector3 = mine["pos"]
				var d_m: Vector3 = prev.position - mp
				d_m.y = 0.0
				var hit_r: float = float(mine["radius"]) + stats.collision_radius
				if d_m.length() < hit_r:
					s.mine_hit_timer = MINE_COOLDOWN_SEC
					var away: Vector3 = d_m.normalized() if d_m.length() > 0.01 else -fwd
					if has_mass_boost or s.invuln_timer > 0.0:
						vel += away * 2.2
						s.roll_rate += 1.0 * stab_scale
					else:
						vel = vel * 0.45 + away * 5.0 - fwd * 3.0
						var kick_s: float = 1.0 if d_m.dot(right) >= 0.0 else -1.0
						s.roll += kick_s * 0.35 * stab_scale
						s.roll_rate += kick_s * 5.8 * stab_scale
						vy = 3.2
						airborne = true
					break

		# --- Bank pushback ---
		var bank_res: Array = _bank_push(river, rs, prev.position, vel, dt)
		vel = bank_res[0]
		var bank_hit_speed: float = bank_res[1]
		s.position.x = prev.position.x + vel.x * dt
		s.position.z = prev.position.z + vel.z * dt

		# --- v0.3.3: Solid Bridge Pier collision — bounce to a dead standstill! ---
		if not s.finished and river != null and river.has_method(&"get_bridge_piers"):
			var piers: Array = river.call(&"get_bridge_piers")
			for pier: Dictionary in piers:
				var p_pos: Vector3 = pier["pos"]
				var p_tan: Vector3 = pier["tangent"]
				var p_right: Vector3 = pier["right"]
				var hx: float = float(pier["half_x"])
				var hz: float = float(pier["half_z"])
				var d_p: Vector3 = s.position - p_pos
				d_p.y = 0.0
				var lx: float = d_p.dot(p_right)
				var lz: float = d_p.dot(p_tan)
				var cx: float = clampf(lx, -hx, hx)
				var cz: float = clampf(lz, -hz, hz)
				var dx: float = lx - cx
				var dz: float = lz - cz
				var dist2: float = dx * dx + dz * dz
				var rad: float = stats.collision_radius
				if dist2 < rad * rad:
					var n_world: Vector3
					var push_dist: float
					if dist2 > 1e-6:
						var dist: float = sqrt(dist2)
						n_world = (p_right * (dx / dist) + p_tan * (dz / dist)).normalized()
						push_dist = (rad - dist) + 0.08
					else:
						var pen_x: float = hx - absf(lx)
						var pen_z: float = hz - absf(lz)
						if pen_x < pen_z:
							n_world = p_right * (1.0 if lx >= 0.0 else -1.0)
							push_dist = pen_x + rad + 0.08
						else:
							n_world = p_tan * (1.0 if lz >= 0.0 else -1.0)
							push_dist = pen_z + rad + 0.08
					s.position.x += n_world.x * push_dist
					s.position.z += n_world.z * push_dist
					var impact_spd: float = maxf(-vel.dot(n_world), vel.length())
					var recoil: float = clampf(impact_spd * 0.14, 0.25, 1.35)
					vel = n_world * recoil
					var jolt_s: float = 1.0 if n_world.dot(right) >= 0.0 else -1.0
					s.roll_rate += jolt_s * clampf(impact_spd * 0.22, 0.8, 2.8) * stab_scale
					break
		vel = _resolve_boulder_and_tree_collisions(s, vel, right, stats, river, stab_scale, airborne)

		# --- Vertical motion ---
		if airborne:
			vy -= HOP_GRAVITY * dt

		# --- Roll / balance ---
		var spring: float = ROLL_SPRING_BASE + ROLL_SPRING_PER_STABILITY * stability
		var damp: float = ROLL_DAMP_BASE + ROLL_DAMP_PER_STABILITY * stability
		var roll_acc: float = -spring * s.roll - damp * s.roll_rate
		roll_acc += v_fwd * yaw_rate * CORNER_ROLL_GAIN * (DRIFT_ROLL_MULT if drifting else 1.0) * stab_scale
		if rs.turbulence > 0.0 and not airborne:
			var phase: float = float(s.tick) * 0.21 + prev.position.x * 0.37 + prev.position.z * 0.23 + float(s.peer_id) * 1.7
			var wobble: float = sin(phase) * 0.7 + sin(phase * 2.3 + 1.1) * 0.3
			roll_acc += wobble * rs.turbulence * (0.35 if s.submerged else 1.0) * TURBULENCE_ROLL_GAIN * stab_scale
		if not airborne:
			roll_acc += flow.dot(right) * CROSS_FLOW_ROLL_GAIN * stab_scale
			roll_acc += wake_roll / WAKE_NUDGE_TIME
		if bank_hit_speed > BANK_HIT_MIN_SPEED:
			var away_b: float = _toward_centre_lateral_sign(rs, prev.position)
			s.roll_rate += away_b * BANK_ROLL_KICK * bank_hit_speed / 10.0 * stab_scale

		# --- v0.3.1: Strong Whirlpool outer-rim slingshot boost + inner-core capsize torque ---
		if not airborne and not s.finished and river != null and river.has_method(&"sample_whirlpool_zone"):
			var wp_z: Dictionary = river.call(&"sample_whirlpool_zone", prev.position)
			var zone: String = str(wp_z.get("zone", "none"))
			var w_int: float = float(wp_z.get("intensity", 0.0))
			var w_dir: float = float(wp_z.get("spin_dir", 1.0))
			var swirl_dn: float = float(wp_z.get("swirl_downstream", 0.0))
			if zone == "rim" and w_int > 0.20 and swirl_dn > 0.20:
				s.landing_boost_timer = maxf(s.landing_boost_timer, 0.55)
				vel += rs.tangent * (4.5 * w_int * swirl_dn * dt)
			elif zone == "core":
				var escape_mult: float = 0.42 if can_boost else 1.0
				roll_acc += w_dir * (14.5 + 11.5 * w_int) * stab_scale * escape_mult
				s.yaw_rate += w_dir * (3.8 * w_int) * dt

		# --- v0.5.5: Mountain Torrent trapping eddies (orbital spin until player paddles out) ---
		if not airborne and not s.finished and river != null and river.has_method(&"sample_eddy_zone"):
			var ed_z: Dictionary = river.call(&"sample_eddy_zone", prev.position)
			if bool(ed_z.get("in_eddy", false)):
				var ed_int: float = float(ed_z.get("intensity", 0.0))
				var ed_dir: float = float(ed_z.get("spin_dir", 1.0))
				var spin_damp: float = 0.35 if absf(throttle) >= 0.60 else 1.0
				s.yaw_rate += ed_dir * (2.5 * ed_int * spin_damp) * dt

		# --- v0.5.5: Mountain Torrent standing waves (hold & capsize if slow; punch cleanly if fast) ---
		if not airborne and not s.finished and s.invuln_timer <= 0.0 and river != null and river.has_method(&"sample_standing_wave"):
			var sw_z: Dictionary = river.call(&"sample_standing_wave", prev.position)
			if bool(sw_z.get("in_wave", false)):
				var w_int: float = float(sw_z.get("intensity", 0.0))
				var hold_str: float = float(sw_z.get("hold_strength", 1.0))
				var w_tan: Vector3 = sw_z.get("tangent", rs.tangent)
				var down_spd: float = vel.dot(w_tan)
				var punch_spd: float = stats.top_speed * 1.12
				var is_punching: bool = down_spd >= punch_spd or (throttle >= 0.78 and down_spd >= stats.top_speed * 0.88)
				if is_punching:
					vel -= w_tan * (3.2 * w_int * hold_str * dt)
					roll_acc += sin(float(s.tick) * 0.35 + float(s.peer_id)) * 2.2 * w_int * stab_scale
				else:
					var retain_target: float = -1.2
					var retain_pull: float = maxf(down_spd - retain_target, 0.0) * (5.4 * w_int * hold_str)
					vel -= w_tan * minf(retain_pull * dt, maxf(down_spd - retain_target, 0.0))
					var wave_roll_dir: float = 1.0 if s.roll > 0.03 else (-1.0 if s.roll < -0.03 else (1.0 if (s.peer_id % 2 == 0) else -1.0))
					roll_acc += wave_roll_dir * (24.0 + 18.0 * w_int) * hold_str * maxf(stab_scale, 0.75)

		# --- v0.3.1: Post-bump violent water deceleration drives capsize ---
		if s.bump_skid_timer > 0.0 and absf(s.bump_decel_torque) > 0.1 and not airborne:
			var decel_mag: float = (vel_before_step - vel).length() / maxf(dt, 0.001)
			var decel_scale: float = clampf(decel_mag / 5.5, 0.45, 2.8)
			roll_acc += s.bump_decel_torque * decel_scale

		roll_acc += lean * LEAN_TORQUE
		roll_acc += steer * COUNTER_STEER_TORQUE

		s.roll_rate += roll_acc * dt
		s.roll += s.roll_rate * dt

	# --- Vertical position & Jump Trick Landing Resolution ---
	var rs_after: RiverSample = _sample_river(river, s.position, s.tick, rs.progress_s)
	if airborne:
		s.position.y = prev.position.y + vy * dt
		var h_now: float = maxf(s.position.y - rs_after.water_height, 0.0)
		s.peak_air_height = maxf(s.peak_air_height, h_now)
		if vy < 0.0 and s.position.y <= rs_after.water_height:
			airborne = false
			vy = 0.0
			s.position.y = rs_after.water_height
			var landed_peak: float = s.peak_air_height
			# v0.3.1: Splashdown arrest after a heavy bump launch triggers violent roll tip!
			if s.bump_skid_timer > 0.0 and absf(s.bump_decel_torque) > 0.1 and not s.capsized and not s.finished:
				s.roll_rate += s.bump_decel_torque * 0.72
			if not s.capsized and not s.finished:
				var incomplete_trick: bool = (s.trick_type != VesselState.TRICK_NONE) and (s.trick_progress > 0.15) and (s.trick_progress < 0.85)
				var vel_horiz: Vector3 = Vector3(vel.x, 0.0, vel.z)
				var yaw_skew: bool = vel_horiz.length() > 3.5 and forward_of(s.yaw).dot(vel_horiz.normalized()) < 0.72
				var roll_skew: bool = absf(s.roll) > stats.capsize_roll_limit * 0.55
				if incomplete_trick or (s.air_time > 0.35 and (yaw_skew or roll_skew)):
					s.last_landing_result = VesselState.LANDING_SKEW
					s.landing_popup_timer = 1.8
					var kdir: float = signf(s.roll) if absf(s.roll) > 0.05 else (1.0 if (s.tick % 2 == 0) else -1.0)
					s.roll += kdir * 0.45 * stab_scale
					s.roll_rate += kdir * 5.2 * stab_scale
				elif s.trick_count > 0 or (s.trick_type != VesselState.TRICK_NONE and s.trick_progress >= 0.85):
					var completed: int = s.trick_count + (1 if (s.trick_type != VesselState.TRICK_NONE and s.trick_progress >= 0.85) else 0)
					var refill: float = clampf(18.0 * float(completed) + s.air_time * 14.0, 20.0, 55.0)
					s.stamina = minf(s.stamina + refill, STAMINA_MAX)
					if s.exhausted and s.stamina >= STAMINA_RECOVER_THRESHOLD:
						s.exhausted = false
					s.landing_boost_timer = clampf(1.2 + 0.65 * float(completed) + s.air_time * 0.45, 1.5, 3.2)
					s.last_landing_result = VesselState.LANDING_CLEAN
					s.landing_popup_timer = 1.8
				# v0.3.0: Hold Jump on landing to plunge underwater!
				if input.hop_held and landed_peak >= DIVE_MIN_PEAK_HEIGHT and s.last_landing_result != VesselState.LANDING_SKEW:
					s.submerged = true
					s.submerge_timer = clampf(DIVE_BASE_SEC + landed_peak * DIVE_SEC_PER_M, DIVE_MIN_SEC, DIVE_MAX_SEC)
					s.peak_air_height = landed_peak
				else:
					s.peak_air_height = 0.0
			else:
				s.peak_air_height = 0.0
			s.air_time = 0.0
			s.air_height = 0.0
			s.trick_type = VesselState.TRICK_NONE
			s.trick_progress = 0.0
			s.trick_count = 0
		else:
			s.air_height = h_now
	else:
		s.position.y = rs_after.water_height
		vy = 0.0
		s.air_height = 0.0

	# --- Capsize check ---
	if not s.capsized:
		var limit: float = stats.capsize_roll_limit
		if s.invuln_timer > 0.0:
			var safe: float = limit * 0.85
			if absf(s.roll) > safe:
				s.roll = signf(s.roll) * safe
				s.roll_rate *= 0.5
		elif absf(s.roll) > limit and not s.finished:
			s.capsized = true
			s.submerged = false
			s.submerge_timer = 0.0
			s.peak_air_height = 0.0
			s.capsize_timer = stats.capsize_recovery_sec
			s.roll_rate = 0.0
			s.bump_skid_timer = 0.0
			s.bump_decel_torque = 0.0
			s.is_paddling = false
			airborne = false
			vy = 0.0
			s.position.y = rs_after.water_height
			s.air_height = 0.0
			s.air_time = 0.0
			s.trick_type = VesselState.TRICK_NONE
			s.trick_progress = 0.0
			s.trick_count = 0

	s.air_vel_y = vy
	s.velocity = Vector3(vel.x, vy, vel.z)
	s.speed = Vector3(vel.x, 0.0, vel.z).length()

	# --- Progress / sections / finish ---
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


# ==============================================================================
# Internals
# ==============================================================================

static func _sample_river(river: RiverFlowField, pos: Vector3, tick: int, s_hint: float = -1.0) -> RiverSample:
	if river == null:
		var r: RiverSample = RiverSample.new()
		r.in_river = true
		r.bank_distance = 1000.0
		return r
	var rs: RiverSample = river.sample_at_near_s(pos, s_hint, tick) if s_hint >= 0.0 else river.sample_at_tick(pos, tick)
	if rs == null:
		rs = RiverSample.new()
		rs.in_river = true
		rs.bank_distance = 1000.0
	return rs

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

static func _toward_centre_lateral_sign(rs: RiverSample, pos: Vector3) -> float:
	var to_centre: Vector3 = rs.nearest_center - pos
	to_centre.y = 0.0
	var right: Vector3 = Vector3.UP.cross(rs.tangent)
	var d: float = to_centre.dot(right)
	return -signf(d) if absf(d) > 0.0001 else 0.0


static func _resolve_boulder_and_tree_collisions(s: VesselState, vel: Vector3, right: Vector3, stats: VesselStats, river: RiverFlowField, stab_scale: float, airborne: bool) -> Vector3:
	if s.finished or river == null:
		return vel
	var rad: float = stats.collision_radius
	if river.has_method(&"get_river_boulders"):
		var boulders: Array = river.call(&"get_river_boulders")
		for b: Dictionary in boulders:
			var b_pos: Vector3 = b["pos"]
			var b_rad: float = float(b["radius"])
			var b_h: float = float(b.get("height", 2.2))
			if airborne and s.position.y > b_pos.y + b_h * 0.75:
				continue
			var dx: float = s.position.x - b_pos.x
			var dz: float = s.position.z - b_pos.z
			var min_d: float = rad + b_rad
			var d2: float = dx * dx + dz * dz
			if d2 < min_d * min_d:
				var dist: float = sqrt(maxf(d2, 1e-8))
				var n_world: Vector3 = Vector3(dx / dist, 0.0, dz / dist) if dist > 1e-4 else right
				var push_d: float = (min_d - dist) + 0.08
				s.position.x += n_world.x * push_d
				s.position.z += n_world.z * push_d
				var vn: float = vel.dot(n_world)
				var v_tang: Vector3 = vel - n_world * vn
				var impact: float = maxf(-vn, 0.0)
				var bounce: float = clampf(impact * 0.30, 0.65, 2.8)
				var side_s: float = 1.0 if n_world.dot(right) >= -0.10 else -1.0
				var glance_dir: Vector3 = right * side_s
				var glance: float = 4.2 if v_tang.length() < 3.0 else 0.0
				s.position.x += glance_dir.x * (0.22 if glance > 0.0 else 0.0)
				s.position.z += glance_dir.z * (0.22 if glance > 0.0 else 0.0)
				vel = v_tang * 0.85 + n_world * bounce + glance_dir * glance
				var jolt_s: float = 1.0 if n_world.dot(right) >= 0.0 else -1.0
				s.roll_rate += jolt_s * clampf(impact * 0.24, 0.7, 2.6) * stab_scale
	if river.has_method(&"get_fallen_trees"):
		var trees: Array = river.call(&"get_fallen_trees")
		for ft: Dictionary in trees:
			var t_pos: Vector3 = ft["pos"]
			var axis: Vector3 = ft["axis"]
			var t_norm: Vector3 = ft["normal"]
			var half_l: float = float(ft["half_len"])
			var t_rad: float = float(ft["radius"])
			if airborne and s.position.y > t_pos.y + t_rad * 1.9:
				continue
			var d_t: Vector3 = s.position - t_pos
			d_t.y = 0.0
			var proj: float = clampf(d_t.dot(axis), -half_l, half_l)
			var closest: Vector3 = t_pos + axis * proj
			var dx: float = s.position.x - closest.x
			var dz: float = s.position.z - closest.z
			var min_d: float = rad + t_rad
			var d2: float = dx * dx + dz * dz
			if d2 < min_d * min_d:
				var dist: float = sqrt(maxf(d2, 1e-8))
				var n_world: Vector3 = Vector3(dx / dist, 0.0, dz / dist) if dist > 1e-4 else t_norm
				var push_d: float = (min_d - dist) + 0.10
				s.position.x += n_world.x * push_d
				s.position.z += n_world.z * push_d
				var vn: float = vel.dot(n_world)
				var v_tang: Vector3 = vel - n_world * vn
				var impact: float = maxf(-vn, 0.0)
				var bounce: float = clampf(impact * 0.28, 0.75, 2.6)
				vel = v_tang * 0.72 + n_world * bounce
				var jolt_s: float = 1.0 if n_world.dot(right) >= 0.0 else -1.0
				s.roll_rate += jolt_s * clampf(impact * 0.26, 0.8, 2.8) * stab_scale
	return vel
