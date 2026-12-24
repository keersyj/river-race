## Detailed sculpted 3D craft + athletic whitewater racer for Keersy River Race v0.3.3.
## Visual only: never feeds back into the simulation, so it cannot affect determinism.
##
## v0.3.3 overhaul:
##   - Sculpted lofted ArrayMesh hulls & procedural PBR textures (albedo/normal/roughness):
##     * Log Flume: hollowed-out carved cedar log, bark ridges & wet waterline, warm carved
##       interior trough, bench seat, footrest ribs, side grab rails, forged-iron bands + rivets,
##       bow mooring ring, and sculpted laminated teardrop wooden canoe paddle.
##     * Rubber Duck: smooth plump glossy inflatable vinyl duck body with molded cockpit,
##       graceful S-neck & head, scalloped side wings, smiling orange bill, expressive glossy eyes,
##       and playful twin duck oars.
##     * Kayak: aerodynamic whitewater slalom composite V-hull with racing livery & carbon tips,
##       elliptical cockpit coaming, black neoprene spray skirt, crossed deck bungees & pad-eyes,
##       grab toggles, stern skeg fin, and carbon-fibre double paddle with asymmetric spooned blades.
##   - Detailed whitewater racers: wetsuit torso, high-vis PFD life jacket with foam panels &
##     chest buckle straps, sculpted whitewater helmet (visor brim, ear-guards, vents, chin strap),
##     wrap-around water sunglasses/goggles (all head meshes on Pilot POV hidden layer).
class_name VesselVisual
extends Node3D

const WARN_TILT_FRACTION: float = 0.65

var vessel_id: String = "log_flume"
var stats: VesselStats = null

var _hull: Node3D = null
var _rider: Node3D = null
var _head: Node3D = null               # Racer head + helmet + goggles (hidden only from its own Pilot POV camera)
var _head_peer_id: int = 0
var _torso: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _paddle_rig: Node3D = null       # Log Flume single paddle / Kayak double paddle
var _oar_l: Node3D = null            # Rubber Duck left mini-oar
var _oar_r: Node3D = null            # Rubber Duck right mini-oar
var _boost_aura: MeshInstance3D = null
var _boost_aura_mat: StandardMaterial3D = null
var _anchor_rig: Node3D = null
var _ram_prow: Node3D = null            # Heavy Ram: 3D spiked battering prow on the bow
var _water_cannon: Node3D = null        # v0.3.3 Bow Water Cannon brass/chrome nozzle
var _water_jet: Node3D = null           # v0.3.3 High-pressure 3D foaming water jet beam
var _outboard_motor: Node3D = null      # v0.4.0 Stern 3D Outboard Motor (active for 6 s)
var _motor_prop: Node3D = null          # Spinning 3-blade brass propeller on Outboard Motor
var _motor_wash: Node3D = null          # Frothy whitewater rooster-tail prop wash behind motor
var _bow_cannon: Node3D = null          # v0.4.0 Bow cast-iron naval Cannon barrel + brass bands
var _cannon_flash: Node3D = null        # Bright muzzle flash + smoke puff on each cannonball shot
var _cannon_flash_t: float = 0.0        # Countdown for cannon muzzle flash animation
var _last_cannon_shots: int = 0
var _drink_trail: Node3D = null         # v0.4.0 Vibrant glowing electric-cyan/lime Energy Drink trail

var _rider_seat: Transform3D = Transform3D.IDENTITY
var _flash_mats: Array[StandardMaterial3D] = []
var _spray: CPUParticles3D = null
var _paddle_splash: CPUParticles3D = null
var _splash: CPUParticles3D = null
var _geyser_splash: CPUParticles3D = null
var _foam_ring: MeshInstance3D = null
var _foam_ring_mat: StandardMaterial3D = null
var _foam_ring_t: float = 1.0
var _foam_ring_scale: float = 1.0
var _dive_bubbles: CPUParticles3D = null
var _particle_scale: float = 0.7

var _state: VesselState = null
var _river: RiverFlowField = null
var _time: float = 0.0
var _paddle_phase: float = 0.0
var _was_capsized: bool = false
var _was_submerged: bool = false
var _was_airborne: bool = false
var _air_peak: float = 0.0
var _last_mine_timer: float = 0.0
var _capsize_side: float = 1.0
var _recovery_total: float = 2.5
var _last_water_y: float = 0.0


func _ready() -> void:
	add_to_group(QualitySettings.PARTICLE_GROUP)
	set_particle_scale(QualitySettings.particle_scale_for(QualitySettings.current_preset))
	if _hull == null:
		setup(vessel_id)

func setup(p_vessel_id: String) -> void:
	vessel_id = p_vessel_id if VesselRoster.has_vessel(p_vessel_id) else VesselRoster.LOG_FLUME
	stats = VesselRoster.get_stats(vessel_id)
	_recovery_total = stats.capsize_recovery_sec
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_flash_mats.clear()
	_paddle_rig = null
	_oar_l = null
	_oar_r = null
	_hull = Node3D.new()
	_hull.name = "Hull"
	add_child(_hull)
	_rider = Node3D.new()
	_rider.name = "Racer"
	add_child(_rider)
	match vessel_id:
		VesselRoster.RUBBER_DUCK:
			_build_rubber_duck()
		VesselRoster.KAYAK:
			_build_kayak()
		_:
			_build_log_flume()
	_build_racer()
	_build_paddles()
	_build_boost_aura()
	_build_anchor_rig()
	_build_ram_prow()
	_build_water_cannon()
	_build_outboard_motor()
	_build_bow_cannon()
	_build_drink_trail()
	_build_particles()
	_optimize_vessel_v042()
	set_particle_scale(_particle_scale)

# ------------------------------------------------------------------------------
# Per-frame update
# ------------------------------------------------------------------------------

func apply_state(state: VesselState, river: RiverFlowField = null) -> void:
	if state == null:
		return
	_state = state
	_river = river
	var water: float = state.position.y
	if river != null:
		water = river.sample_at_near_s(state.position, state.progress_s, state.tick).water_height
	_last_water_y = water
	var hop: float = maxf(state.position.y - water, 0.0)
	var wp: Vector3 = Vector3(state.position.x, water, state.position.z)
	if is_inside_tree():
		global_position = wp
	else:
		position = wp
	rotation = Vector3(0.0, state.yaw, 0.0)
	_animate(state, hop)

func apply_render_transform(pos: Vector3, yaw: float, roll: float) -> void:
	if _state == null:
		return
	var wp2: Vector3 = Vector3(pos.x, _last_water_y, pos.z)
	if is_inside_tree():
		global_position = wp2
	else:
		position = wp2
	rotation = Vector3(0.0, yaw, 0.0)
	var s: VesselState = _state.duplicate_state()
	s.roll = roll
	_animate(s, maxf(_state.position.y - _last_water_y, 0.0))

func _process(delta: float) -> void:
	_time += delta
	if _foam_ring != null and _foam_ring_t < 1.0:
		_foam_ring_t = minf(_foam_ring_t + delta / 0.65, 1.0)
		var sc: float = lerpf(0.65, 3.6 * _foam_ring_scale, _foam_ring_t)
		_foam_ring.scale = Vector3(sc, 0.16, sc)
		if _foam_ring_mat != null:
			_foam_ring_mat.albedo_color.a = (1.0 - _foam_ring_t) * 0.85
		_foam_ring.visible = _foam_ring_t < 0.99
	if _state != null and _state.is_paddling and not _state.capsized:
		var boosting: bool = _state.landing_boost_timer > 0.0 \
			or ((_state.active_boost_type == VesselState.ITEM_BOOST_SPEED or _state.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR or _state.active_boost_type == VesselState.ITEM_ENERGY_DRINK) and _state.active_boost_timer > 0.0) \
			or (_state.stamina < 99.0 and not _state.exhausted and _state.speed > stats.top_speed * 0.95)
		var stroke_rate: float = 11.5 if boosting else 7.8
		_paddle_phase += delta * stroke_rate

## Triggers a multi-layer whitewater splash burst (central geyser + radial droplets + expanding foam ring).
func trigger_splash(intensity: float = 1.0) -> void:
	var k: float = clampf(intensity, 0.4, 2.2)
	if _splash != null:
		_splash.initial_velocity_min = 2.6 * k
		_splash.initial_velocity_max = 5.4 * k
		_splash.restart()
		_splash.emitting = true
	if _geyser_splash != null and k >= 0.85:
		_geyser_splash.initial_velocity_min = 4.2 * k
		_geyser_splash.initial_velocity_max = 8.4 * k
		_geyser_splash.restart()
		_geyser_splash.emitting = true
	if _foam_ring != null:
		_foam_ring_t = 0.0
		_foam_ring_scale = k
		_foam_ring.visible = true
		_foam_ring.scale = Vector3(0.65, 0.16, 0.65)
		if _foam_ring_mat != null:
			_foam_ring_mat.albedo_color.a = 0.85

func _animate(state: VesselState, hop: float) -> void:
	if _hull == null:
		return

	if state.mine_hit_timer > _last_mine_timer + 0.3:
		trigger_splash(1.9)
	_last_mine_timer = state.mine_hit_timer

	_update_boost_aura(state)
	if _water_cannon != null:
		_water_cannon.visible = (state.held_item == VesselState.ITEM_WATER_CANNON) or (state.water_cannon_timer > 0.0)
	if _bow_cannon != null:
		var cannon_vis: bool = (state.held_item == VesselState.ITEM_CANNON) or (state.cannon_shots_left > 0) or (state.cannon_shot_cooldown > 0.0)
		_bow_cannon.visible = cannon_vis
		if (state.cannon_shots_left > _last_cannon_shots) or (state.cannon_shots_left < _last_cannon_shots and _last_cannon_shots > 0):
			_cannon_flash_t = 0.28
		_last_cannon_shots = state.cannon_shots_left
		if _cannon_flash != null:
			if _cannon_flash_t > 0.0:
				_cannon_flash_t = maxf(_cannon_flash_t - 0.016, 0.0)
				_cannon_flash.visible = true
				var fk: float = clampf(_cannon_flash_t / 0.28, 0.0, 1.0)
				_cannon_flash.scale = Vector3.ONE * (0.55 + (1.0 - fk) * 1.15)
			else:
				_cannon_flash.visible = false
	if _outboard_motor != null:
		var motor_on: bool = state.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR and state.active_boost_timer > 0.0
		_outboard_motor.visible = motor_on
		if motor_on:
			if _motor_prop != null:
				_motor_prop.rotation.z = _time * 42.0
			if _motor_wash != null:
				var wp: float = 0.88 + 0.26 * sin(_time * 32.0)
				_motor_wash.scale = Vector3(wp, 0.85 + 0.30 * absf(sin(_time * 22.0)), 1.05 + 0.28 * absf(sin(_time * 19.0)))
	if _drink_trail != null:
		var drink_on: bool = state.active_boost_type == VesselState.ITEM_ENERGY_DRINK and state.active_boost_timer > 0.0
		_drink_trail.visible = drink_on
		if drink_on:
			var dp: float = 0.90 + 0.22 * sin(_time * 26.0)
			_drink_trail.scale = Vector3(dp, 1.0, 0.92 + 0.26 * absf(cos(_time * 20.0)))
	if _water_jet != null:
		_water_jet.visible = state.water_cannon_timer > 0.0
		if _water_jet.visible:
			var pulse: float = 0.88 + 0.16 * sin(_time * 42.0)
			_water_jet.scale = Vector3(pulse, pulse, 1.0)

	if _anchor_rig != null:
		_anchor_rig.visible = state.anchored
		if state.anchored:
			_anchor_rig.rotation.y = sin(_time * 4.5) * 0.14
			_anchor_rig.position.y = -0.05 + sin(_time * 6.0) * 0.06

	if state.capsized:
		if not _was_capsized:
			_capsize_side = 1.0 if state.roll >= 0.0 else -1.0
			trigger_splash(1.45)
		_was_capsized = true
		_animate_capsize(state)
		_set_spray(0.0)
		_set_paddle_splash(false)
		if _dive_bubbles != null:
			_dive_bubbles.emitting = false
		_was_submerged = false
		_set_flash(0.0)
		return
	_was_capsized = false

	if hop > 0.25:
		_was_airborne = true
		_air_peak = maxf(_air_peak, hop)
	elif _was_airborne and hop <= 0.08:
		var land_k: float = clampf(0.65 + _air_peak * 0.20, 0.65, 2.1)
		trigger_splash(land_k)
		_was_airborne = false
		_air_peak = 0.0

	if state.submerged != _was_submerged:
		trigger_splash(1.15)
	_was_submerged = state.submerged

	var sub_y: float = -0.92 if state.submerged else 0.0
	var bob: float = sin(_time * 3.1 + float(state.peer_id)) * 0.03 if (hop <= 0.05 and not state.submerged) else 0.0
	var pitch: float = clampf(state.velocity.y * 0.05, -0.32, 0.35) if hop > 0.05 else 0.0
	if state.submerged:
		pitch = 0.16 if state.submerge_timer < 0.35 else -0.22
	var trick_euler: Vector3 = Vector3.ZERO
	if hop > 0.05 and state.trick_type != VesselState.TRICK_NONE:
		var tp: float = clampf(state.trick_progress, 0.0, 1.0)
		match state.trick_type:
			VesselState.TRICK_SPIN_360:
				trick_euler.y = tp * TAU
			VesselState.TRICK_BARREL_ROLL:
				trick_euler.z = tp * TAU
			VesselState.TRICK_BACKFLIP:
				trick_euler.x = tp * TAU

	var hull_basis: Basis = Basis.from_euler(Vector3(pitch, 0.0, -state.roll)) * Basis.from_euler(trick_euler)
	_hull.transform = Transform3D(hull_basis, Vector3(0.0, hop + bob + sub_y, 0.0))
	_rider.transform = _hull.transform * _rider_seat
	_rider.rotate_object_local(Vector3.BACK, state.roll * 0.35)

	_animate_paddling(state, hop)

	var tilt: float = VesselSimulation.tilt_fraction(state, stats)
	var warn: float = 0.0
	if state.mine_hit_timer > 1.0:
		warn = 1.0
	elif tilt > WARN_TILT_FRACTION and state.invuln_timer <= 0.0:
		var k: float = clampf((tilt - WARN_TILT_FRACTION) / (1.0 - WARN_TILT_FRACTION), 0.0, 1.0)
		warn = k * (0.55 + 0.45 * sin(_time * 18.0))
	_set_flash(warn)

	var spd: float = VesselSimulation.horizontal_speed_of(state)
	_set_spray(0.0 if (hop > 0.05 or state.submerged) else clampf(spd / maxf(stats.top_speed, 1.0), 0.0, 1.3))
	if _dive_bubbles != null:
		_dive_bubbles.emitting = state.submerged

func _animate_paddling(state: VesselState, hop: float) -> void:
	var active: bool = state.is_paddling and hop <= 0.08
	var s_wave: float = sin(_paddle_phase) if active else 0.0
	var c_wave: float = cos(_paddle_phase) if active else 0.0

	if _torso != null:
		if active:
			match vessel_id:
				VesselRoster.KAYAK:
					_torso.rotation = Vector3(-0.12 - absf(s_wave) * 0.08, s_wave * 0.34, s_wave * 0.08)
				VesselRoster.RUBBER_DUCK:
					_torso.rotation = Vector3(-0.10 + c_wave * 0.16, 0.0, -s_wave * 0.10)
				_:
					_torso.rotation = Vector3(-0.14 + c_wave * 0.18, s_wave * 0.22, s_wave * 0.10)
		else:
			_torso.rotation = _torso.rotation.lerp(Vector3.ZERO, 0.2)

	if _arm_l != null and _arm_r != null:
		if active:
			match vessel_id:
				VesselRoster.RUBBER_DUCK:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.32 - s_wave * 0.42, 0.0, -0.32 + c_wave * 0.16)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.32 - s_wave * 0.42, 0.0, 0.32 - c_wave * 0.16)
				VesselRoster.KAYAK:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.25 + s_wave * 0.52, 0.0, 0.10)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.25 - s_wave * 0.52, 0.0, -0.10)
				_:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.24 + c_wave * 0.44, 0.0, -0.12)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.24 + c_wave * 0.44, 0.0, 0.12)
		else:
			_arm_l.rotation = Vector3(PI * 0.5 - 0.32, 0.0, -0.12 if vessel_id == VesselRoster.RUBBER_DUCK else 0.05)
			_arm_r.rotation = Vector3(PI * 0.5 - 0.32, 0.0, 0.12 if vessel_id == VesselRoster.RUBBER_DUCK else -0.05)

	match vessel_id:
		VesselRoster.KAYAK:
			if _paddle_rig != null:
				if active:
					_paddle_rig.position = Vector3(s_wave * 0.22, 0.52 + absf(c_wave) * 0.08, -0.46 + c_wave * 0.18)
					_paddle_rig.rotation = Vector3(c_wave * 0.42, s_wave * 0.55, s_wave * 0.68)
				else:
					_paddle_rig.position = Vector3(0.0, 0.56, -0.44)
					_paddle_rig.rotation = Vector3(0.0, 0.0, 0.08)
		VesselRoster.RUBBER_DUCK:
			if _oar_l != null and _oar_r != null:
				if active:
					# v0.3.5: stroke reversed (Greg: "rowing in the wrong direction"). The blade height is
					# driven by c_wave; negating s_wave keeps the dip timing but sweeps the submerged
					# blade BACKWARD toward the stern (+Z) and the lifted blade FORWARD to the bow (-Z).
					_oar_l.rotation = Vector3(c_wave * 0.38, -0.25 + s_wave * 0.55, 0.45 + c_wave * 0.28)
					_oar_r.rotation = Vector3(c_wave * 0.38, 0.25 - s_wave * 0.55, -0.45 - c_wave * 0.28)
				else:
					_oar_l.rotation = Vector3(0.0, 0.2, 0.25)
					_oar_r.rotation = Vector3(0.0, -0.2, -0.25)
		_:
			if _paddle_rig != null:
				if active:
					var side: float = 1.0 if sin(_paddle_phase * 0.5) >= 0.0 else -1.0
					# v0.3.5: reversed so the dipped blade pulls backward toward the stern (+Z).
					_paddle_rig.position = Vector3(side * 0.72, 0.46 - c_wave * 0.16, -0.35 - s_wave * 0.35)
					_paddle_rig.rotation = Vector3(0.35 - s_wave * 0.65, 0.0, side * -0.28)
				else:
					_paddle_rig.position = Vector3(0.58, 0.54, -0.38)
					_paddle_rig.rotation = Vector3(0.12, 0.0, -1.22)

	var blade_in_water: bool = active and (absf(s_wave) > 0.55)
	_set_paddle_splash(blade_in_water)

func _update_boost_aura(state: VesselState) -> void:
	if _boost_aura == null or _boost_aura_mat == null:
		return
	var active: bool = state.active_boost_type != VesselState.ITEM_NONE and state.active_boost_timer > 0.0
	_boost_aura.visible = active
	if _ram_prow != null:
		_ram_prow.visible = active and state.active_boost_type == VesselState.ITEM_BOOST_MASS
	if not active:
		return
	var col: Color = Color(0.1, 0.9, 1.0, 0.75)
	match state.active_boost_type:
		VesselState.ITEM_OUTBOARD_MOTOR:
			col = Color(0.14, 0.96, 0.50, 0.88)
		VesselState.ITEM_ENERGY_DRINK:
			col = Color(0.45, 1.0, 0.35, 0.86)
		VesselState.ITEM_BOOST_SPEED:
			col = Color(0.12, 0.88, 1.0, 0.8)
		VesselState.ITEM_BOOST_MANOEUVRE:
			col = Color(0.20, 0.96, 0.42, 0.8)
		VesselState.ITEM_BOOST_MASS:
			col = Color(1.0, 0.68, 0.08, 0.92)
	_boost_aura_mat.albedo_color = col
	_boost_aura_mat.emission = col
	_boost_aura_mat.emission_energy_multiplier = 1.6 + 0.6 * sin(_time * 10.0)
	_boost_aura.rotation.y = _time * 3.5

func _animate_capsize(state: VesselState) -> void:
	var p: float = clampf(1.0 - state.capsize_timer / maxf(_recovery_total, 0.1), 0.0, 1.0)
	var side: float = _capsize_side
	var hull_roll: float = 0.0
	var hull_y: float = 0.0
	if p < 0.15:
		var t: float = _ease(p / 0.15)
		hull_roll = lerpf(-state.roll, side * PI, t)
		hull_y = sin(t * PI) * 0.25
	elif p < 0.45:
		hull_roll = side * PI
		hull_y = -0.08 + sin(_time * 5.0) * 0.04
	elif p < 0.65:
		var t2: float = _ease((p - 0.45) / 0.2)
		hull_roll = lerpf(side * PI, side * TAU, t2)
		hull_y = sin(t2 * PI) * 0.15
	else:
		var t3: float = (p - 0.65) / 0.35
		hull_roll = sin(t3 * TAU * 1.5) * 0.12 * (1.0 - t3)
	_hull.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -hull_roll)), Vector3(0.0, hull_y, 0.0))

	var seat: Transform3D = _rider_seat
	var in_water: Transform3D = Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)), Vector3(side * 1.5, -0.25, 0.3))
	var hang: Transform3D = Transform3D(Basis.from_euler(Vector3(-0.9, 0.0, -side * 0.3)), Vector3(side * 1.0, 0.05, 0.2))
	var rt: Transform3D
	if p < 0.12:
		var ta: float = _ease(p / 0.12)
		rt = _lerp_tf(seat, in_water, ta)
		rt.origin.y += sin(ta * PI) * 0.8
	elif p < 0.5:
		rt = in_water
		rt.origin.z = lerpf(0.3, 0.0, (p - 0.12) / 0.38)
		rt.origin.y += sin(_time * 6.0) * 0.05
	elif p < 0.7:
		rt = _lerp_tf(in_water, hang, _ease((p - 0.5) / 0.2))
	elif p < 0.95:
		var td: float = _ease((p - 0.7) / 0.25)
		rt = _lerp_tf(hang, seat, td)
		rt.origin.y += sin(td * PI) * 0.45
	else:
		rt = _lerp_tf(hang, seat, 1.0)
	_rider.transform = rt

static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _lerp_tf(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var q: Quaternion = a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, t))

func _set_flash(amount: float) -> void:
	for m: StandardMaterial3D in _flash_mats:
		m.emission_enabled = amount > 0.001
		m.emission = Color(1.0, 0.25, 0.1)
		m.emission_energy_multiplier = amount * 2.0

func _set_spray(amount: float) -> void:
	if _spray == null:
		return
	_spray.emitting = amount > 0.05 and _particle_scale > 0.0
	_spray.speed_scale = 1.0
	_spray.initial_velocity_min = 1.0 + amount * 1.5
	_spray.initial_velocity_max = 2.0 + amount * 2.5

func _set_paddle_splash(active: bool) -> void:
	if _paddle_splash == null:
		return
	_paddle_splash.emitting = active and _particle_scale > 0.0

func set_particle_scale(scale: float) -> void:
	_particle_scale = clampf(scale, 0.0, 1.0)
	if _spray != null:
		_spray.amount = maxi(1, int(round(48.0 * maxf(_particle_scale, 0.05))))
	if _paddle_splash != null:
		_paddle_splash.amount = maxi(1, int(round(20.0 * maxf(_particle_scale, 0.05))))
	if _splash != null:
		_splash.amount = maxi(1, int(round(36.0 * maxf(_particle_scale, 0.05))))
	if _geyser_splash != null:
		_geyser_splash.amount = maxi(1, int(round(28.0 * maxf(_particle_scale, 0.05))))

# ------------------------------------------------------------------------------
# Procedural construction helpers
# ------------------------------------------------------------------------------

static func _mat(color: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, flash: bool = false, node_name: String = "") -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis.from_euler(rot).scaled(scl), pos)
	parent.add_child(mi)
	if flash and mat is StandardMaterial3D:
		_flash_mats.append(mat as StandardMaterial3D)
	return mi

static func _sphere(r: float, segs: int = 16) -> SphereMesh:
	var s: SphereMesh = SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(6, segs / 2)
	return s

static func _cyl(r_top: float, r_bottom: float, h: float, segs: int = 14) -> CylinderMesh:
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = segs
	return c

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c: CapsuleMesh = CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 6
	return c

static func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b

static func _rod(parent: Node3D, p0: Vector3, p1: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.001:
		return null
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _cyl(r, r, length, 8)
	mi.material_override = mat
	var dir: Vector3 = diff / length
	var up_ref: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.95 else Vector3.UP
	var x_ax: Vector3 = up_ref.cross(dir).normalized()
	var z_ax: Vector3 = dir.cross(x_ax).normalized()
	mi.transform = Transform3D(Basis(x_ax, dir, z_ax), (p0 + p1) * 0.5)
	parent.add_child(mi)
	return mi

# ==============================================================================
# 1. LOG FLUME — Sculpted Carved Cedar Hollowed-Out Log
# ==============================================================================

func _build_log_flume() -> void:
	var bark_maps: Dictionary = VesselTextures.get_cedar_bark_maps()
	var bark_mat: StandardMaterial3D = StandardMaterial3D.new()
	bark_mat.albedo_texture = bark_maps["albedo"]
	bark_mat.normal_enabled = true
	bark_mat.normal_texture = bark_maps["normal"]
	bark_mat.normal_scale = 1.15
	bark_mat.roughness_texture = bark_maps["roughness"]
	bark_mat.roughness = 1.0

	var wood_maps: Dictionary = VesselTextures.get_carved_wood_maps()
	var inner_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_mat.albedo_texture = wood_maps["albedo"]
	inner_mat.normal_enabled = true
	inner_mat.normal_texture = wood_maps["normal"]
	inner_mat.normal_scale = 0.75
	inner_mat.roughness = 0.68

	var timber_dark: StandardMaterial3D = _mat(Color(0.34, 0.20, 0.10), 0.78)
	var iron_mat: StandardMaterial3D = _mat(Color(0.20, 0.22, 0.25), 0.34, 0.85)
	var iron_rivet: StandardMaterial3D = _mat(Color(0.38, 0.40, 0.44), 0.28, 0.88)

	# Sculpted hollowed-out cedar outer hull + warm carved interior trough
	_add(_hull, VesselMeshBuilder.get_log_flume_outer_mesh(), bark_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true, "LogOuterHull")
	_add(_hull, VesselMeshBuilder.get_log_flume_trough_mesh(), inner_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "LogInnerTrough")

	# Slatted carved wooden bench seat + supportive side brackets
	var bench: Node3D = Node3D.new()
	bench.name = "LogBenchSeat"
	_hull.add_child(bench)
	_add(bench, _box(Vector3(1.04, 0.09, 0.24)), inner_mat, Vector3(0.0, 0.66, 0.32))
	_add(bench, _box(Vector3(1.04, 0.09, 0.24)), inner_mat, Vector3(0.0, 0.66, 0.58))
	for sx: float in [-0.46, 0.46]:
		_add(bench, _box(Vector3(0.09, 0.28, 0.44)), timber_dark, Vector3(sx, 0.50, 0.45))

	# Footrest ribs / carved floorboard slats along the riding trough
	for fz: float in [-0.90, -0.52, -0.14]:
		_add(_hull, _box(Vector3(0.84, 0.06, 0.12)), timber_dark, Vector3(0.0, 0.36, fz))

	# Twin side wooden grab rails mounted on forged-iron brackets along gunwales
	for sx: float in [-1.0, 1.0]:
		var rail_name: String = "LogGrabRailL" if sx < 0.0 else "LogGrabRailR"
		var rail: Node3D = Node3D.new()
		rail.name = rail_name
		_hull.add_child(rail)
		_add(rail, _cyl(0.036, 0.036, 2.25, 10), inner_mat, Vector3(sx * 0.66, 0.87, 0.06), Vector3(PI * 0.5, 0.0, 0.0))
		for bz: float in [-0.95, 0.06, 1.05]:
			_add(rail, _cyl(0.024, 0.030, 0.14, 8), iron_mat, Vector3(sx * 0.64, 0.80, bz))

	# Forged-iron reinforcement bands wrapping bow & stern + 3D dome-headed rivets!
	var band_specs: Array = [[0.18, "LogIronBandBow"], [0.85, "LogIronBandStern"]]
	for bs: Array in band_specs:
		var t_pos: float = float(bs[0])
		var b_name: String = String(bs[1])
		_add(_hull, VesselMeshBuilder.get_log_iron_band_mesh(t_pos), iron_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, b_name)
		var pr: Dictionary = VesselMeshBuilder._log_profile(t_pos)
		var bz: float = pr["z"]
		var rx: float = float(pr["rx"]) + 0.044
		var ry: float = float(pr["ry"]) + 0.044
		var yc: float = pr["yc"]
		for ri: int in range(10):
			var ang: float = (float(ri) / 10.0) * TAU
			_add(_hull, _sphere(0.024, 8), iron_rivet, Vector3(sin(ang) * rx, yc + cos(ang) * ry, bz))

	# Front bow forged-iron mooring ring & shackle on the upturned cedar prow
	var ring_root: Node3D = Node3D.new()
	ring_root.name = "LogBowMooringRing"
	ring_root.position = Vector3(0.0, 0.58, -2.26)
	_hull.add_child(ring_root)
	_add(ring_root, _box(Vector3(0.14, 0.14, 0.10)), iron_mat, Vector3(0.0, 0.0, 0.04))
	var mooring_torus: TorusMesh = TorusMesh.new()
	mooring_torus.inner_radius = 0.075
	mooring_torus.outer_radius = 0.115
	mooring_torus.rings = 14
	mooring_torus.ring_segments = 8
	_add(ring_root, mooring_torus, iron_rivet, Vector3(0.0, -0.06, -0.05), Vector3(0.45, 0.0, 0.0))

	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.86, 0.42))

# ==============================================================================
# 2. RUBBER DUCK — Sculpted Glossy Classic Inflatable Duck
# ==============================================================================

func _build_rubber_duck() -> void:
	# Realistic glossy sunlit inflatable PVC / vinyl yellow!
	var vinyl_yellow: StandardMaterial3D = StandardMaterial3D.new()
	vinyl_yellow.albedo_color = Color(1.0, 0.82, 0.06)
	vinyl_yellow.roughness = 0.16
	vinyl_yellow.clearcoat_enabled = true
	vinyl_yellow.clearcoat = 0.88
	vinyl_yellow.clearcoat_roughness = 0.10

	var vinyl_wing: StandardMaterial3D = StandardMaterial3D.new()
	vinyl_wing.albedo_color = Color(0.99, 0.78, 0.04)
	vinyl_wing.roughness = 0.17
	vinyl_wing.clearcoat_enabled = true
	vinyl_wing.clearcoat = 0.85
	vinyl_wing.clearcoat_roughness = 0.12

	var bill_orange: StandardMaterial3D = StandardMaterial3D.new()
	bill_orange.albedo_color = Color(0.99, 0.44, 0.04)
	bill_orange.roughness = 0.18
	bill_orange.clearcoat_enabled = true
	bill_orange.clearcoat = 0.80
	bill_orange.clearcoat_roughness = 0.12

	var nostril_dark: StandardMaterial3D = _mat(Color(0.68, 0.22, 0.02), 0.35)
	var eye_white: StandardMaterial3D = _mat(Color(0.99, 0.99, 1.0), 0.12)
	var eye_black: StandardMaterial3D = StandardMaterial3D.new()
	eye_black.albedo_color = Color(0.04, 0.05, 0.08)
	eye_black.roughness = 0.05
	eye_black.clearcoat_enabled = true
	eye_black.clearcoat = 1.0
	eye_black.clearcoat_roughness = 0.04
	var catchlight: StandardMaterial3D = _mat(Color(1.0, 1.0, 1.0), 0.05)
	catchlight.emission_enabled = true
	catchlight.emission = Color(1.0, 1.0, 1.0) * 0.45

	# Sculpted plump duck body + seamless S-neck & head + scalloped wings + smiling bill
	_add(_hull, VesselMeshBuilder.get_duck_body_mesh(), vinyl_yellow, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true, "DuckBodyHull")
	_add(_hull, VesselMeshBuilder.get_duck_neck_head_mesh(), vinyl_yellow, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "DuckNeckHead")
	_add(_hull, VesselMeshBuilder.get_duck_wing_mesh(-1.0), vinyl_wing, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "DuckWingL")
	_add(_hull, VesselMeshBuilder.get_duck_wing_mesh(1.0), vinyl_wing, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "DuckWingR")
	_add(_hull, VesselMeshBuilder.get_duck_bill_mesh(), bill_orange, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "DuckBill")

	# Subtle nostril dimples on upper orange bill
	for sx: float in [-1.0, 1.0]:
		_add(_hull, _sphere(0.028, 8), nostril_dark, Vector3(sx * 0.11, 1.34, -1.64), Vector3.ZERO, Vector3(0.8, 0.5, 1.3))

	# Expressive glossy eyes with white iris ring + dark dome + twin bright catchlights!
	for sx: float in [-1.0, 1.0]:
		var eye_node: Node3D = Node3D.new()
		eye_node.name = "DuckEyeL" if sx < 0.0 else "DuckEyeR"
		eye_node.position = Vector3(sx * 0.25, 1.48, -1.50)
		eye_node.rotation = Vector3(0.0, sx * 0.42, 0.0)
		_hull.add_child(eye_node)
		_add(eye_node, _sphere(0.145, 14), eye_white, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.08, 0.55))
		_add(eye_node, _sphere(0.105, 14), eye_black, Vector3(0.0, 0.0, -0.055), Vector3.ZERO, Vector3(1.0, 1.05, 0.65))
		_add(eye_node, _sphere(0.036, 10), catchlight, Vector3(sx * 0.035, 0.042, -0.105))
		_add(eye_node, _sphere(0.018, 8), catchlight, Vector3(-sx * 0.028, -0.028, -0.108))

	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, 0.34))

# ==============================================================================
# 3. KAYAK — Sleek Whitewater / Slalom Composite Kayak
# ==============================================================================

func _build_kayak() -> void:
	var liv_maps: Dictionary = VesselTextures.get_kayak_livery_maps()
	var hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	hull_mat.albedo_texture = liv_maps["albedo"]
	hull_mat.normal_enabled = true
	hull_mat.normal_texture = liv_maps["normal"]
	hull_mat.normal_scale = 0.6
	hull_mat.roughness_texture = liv_maps["roughness"]
	hull_mat.roughness = 1.0
	hull_mat.clearcoat_enabled = true
	hull_mat.clearcoat = 0.92
	hull_mat.clearcoat_roughness = 0.08

	var carbon_maps: Dictionary = VesselTextures.get_carbon_weave_maps()
	var skirt_mat: StandardMaterial3D = StandardMaterial3D.new()
	skirt_mat.albedo_texture = carbon_maps["albedo"]
	skirt_mat.normal_enabled = true
	skirt_mat.normal_texture = carbon_maps["normal"]
	skirt_mat.roughness = 0.82

	var coaming_mat: StandardMaterial3D = _mat(Color(0.14, 0.15, 0.18), 0.28)
	var bungee_mat: StandardMaterial3D = _mat(Color(0.08, 0.09, 0.11), 0.65)
	var crimson_acc: StandardMaterial3D = _mat(Color(0.95, 0.24, 0.08), 0.25)

	# Sculpted aerodynamic V-hull composite kayak + elliptical coaming + neoprene spray skirt
	_add(_hull, VesselMeshBuilder.get_kayak_hull_mesh(), hull_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true, "KayakHull")
	_add(_hull, VesselMeshBuilder.get_kayak_coaming_mesh(), coaming_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "KayakCoaming")
	_add(_hull, VesselMeshBuilder.get_kayak_spray_skirt_mesh(), skirt_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, "KayakSpraySkirt")

	# Front & rear crossed elastic deck bungee rigging cords anchored to molded deck pad-eyes!
	var bungees: Node3D = Node3D.new()
	bungees.name = "KayakDeckBungees"
	_hull.add_child(bungees)
	var deck_rig_zones: Array = [
		[-1.52, -0.58, 0.34, 0.39],   # Foredeck bungee X
		[0.86, 1.58, 0.38, 0.32],     # Aft deck bungee X
	]
	for rz: Array in deck_rig_zones:
		var z0: float = float(rz[0])
		var z1: float = float(rz[1])
		var y0: float = float(rz[2])
		var y1: float = float(rz[3])
		var x0: float = VesselMeshBuilder._kayak_beam((z0 + 2.45) / 4.70) * 0.62
		var x1: float = VesselMeshBuilder._kayak_beam((z1 + 2.45) / 4.70) * 0.62
		var p_fl: Vector3 = Vector3(-x0, y0, z0)
		var p_fr: Vector3 = Vector3(x0, y0, z0)
		var p_rl: Vector3 = Vector3(-x1, y1, z1)
		var p_rr: Vector3 = Vector3(x1, y1, z1)
		for pp: Vector3 in [p_fl, p_fr, p_rl, p_rr]:
			_add(bungees, _sphere(0.026, 8), coaming_mat, pp)
		_rod(bungees, p_fl, p_rr, 0.011, bungee_mat)
		_rod(bungees, p_fr, p_rl, 0.011, bungee_mat)
		_rod(bungees, p_fl, p_fr, 0.011, bungee_mat)
		_rod(bungees, p_rl, p_rr, 0.011, bungee_mat)

	# Molded bow & stern grab-toggle handles
	var grab_bow: Node3D = Node3D.new()
	grab_bow.name = "KayakGrabBow"
	grab_bow.position = Vector3(0.0, 0.32, -2.14)
	_hull.add_child(grab_bow)
	_add(grab_bow, _cyl(0.020, 0.020, 0.16, 8), crimson_acc, Vector3(0.0, 0.04, 0.0), Vector3(0.0, 0.0, PI * 0.5))

	var grab_stern: Node3D = Node3D.new()
	grab_stern.name = "KayakGrabStern"
	grab_stern.position = Vector3(0.0, 0.28, 1.96)
	_hull.add_child(grab_stern)
	_add(grab_stern, _cyl(0.020, 0.020, 0.16, 8), crimson_acc, Vector3(0.0, 0.04, 0.0), Vector3(0.0, 0.0, PI * 0.5))

	# Small tracking stern skeg fin underneath the tail
	_add(_hull, _box(Vector3(0.032, 0.18, 0.44)), coaming_mat, Vector3(0.0, -0.10, 1.65), Vector3(0.28, 0.0, 0.0), Vector3.ONE, false, "KayakSkegFin")

	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.24))

# ==============================================================================
# 4. DETAILED ATHLETIC WHITEWATER RACER / PILOT (ALL 3 VESSELS)
# ==============================================================================

func _build_racer() -> void:
	var skin: StandardMaterial3D = _mat(Color(0.95, 0.77, 0.62), 0.58)
	var wetsuit: StandardMaterial3D = _mat(Color(0.11, 0.13, 0.18), 0.68)
	var sleeve_acc: StandardMaterial3D = _mat(Color(0.18, 0.22, 0.28), 0.62)
	var glove_mat: StandardMaterial3D = _mat(Color(0.08, 0.09, 0.11), 0.75)
	var strap_dark: StandardMaterial3D = _mat(Color(0.09, 0.10, 0.12), 0.72)
	var buckle_silver: StandardMaterial3D = _mat(Color(0.76, 0.79, 0.84), 0.28, 0.85)

	var pfd_col: Color = Color(0.92, 0.22, 0.14)
	var helmet_col: Color = Color(0.98, 0.82, 0.12)
	if vessel_id == VesselRoster.KAYAK:
		pfd_col = Color(0.12, 0.44, 0.96)
		helmet_col = Color(0.96, 0.28, 0.10)
	elif vessel_id == VesselRoster.RUBBER_DUCK:
		pfd_col = Color(0.16, 0.78, 0.34)
		helmet_col = Color(0.14, 0.64, 0.96)

	var pfd_mat: StandardMaterial3D = _mat(pfd_col, 0.54)
	var helmet_mat: StandardMaterial3D = StandardMaterial3D.new()
	helmet_mat.albedo_color = helmet_col
	helmet_mat.roughness = 0.20
	helmet_mat.clearcoat_enabled = true
	helmet_mat.clearcoat = 0.80
	helmet_mat.clearcoat_roughness = 0.12

	var goggle_lens: StandardMaterial3D = StandardMaterial3D.new()
	goggle_lens.albedo_color = Color(0.08, 0.18, 0.26)
	goggle_lens.roughness = 0.08
	goggle_lens.metallic = 0.68
	var goggle_frame: StandardMaterial3D = _mat(Color(0.96, 0.97, 0.99), 0.30)

	# Seated wetsuit legs (tucked cleanly inside cockpit/trough; hidden inside kayak skirt)
	if vessel_id != VesselRoster.KAYAK:
		for sx: float in [-1.0, 1.0]:
			_add(_rider, _capsule(0.10, 0.62), wetsuit, Vector3(sx * 0.14, 0.06, -0.34), Vector3(PI * 0.46, sx * 0.08, 0.0))

	# Articulated athletic torso
	_torso = Node3D.new()
	_torso.name = "Torso"
	_rider.add_child(_torso)

	# Contoured wetsuit torso core & shoulders
	_add(_torso, _capsule(0.22, 0.66), wetsuit, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, Vector3(1.18, 1.0, 0.82))
	_add(_torso, _cyl(0.09, 0.11, 0.16, 12), wetsuit, Vector3(0.0, 0.70, 0.0))  # Wetsuit collar

	# Fitted high-vis PFD Buoyancy Aid / Life Jacket (sculpted front/back foam panels + buckle straps)
	var pfd: Node3D = Node3D.new()
	pfd.name = "PFDVest"
	_torso.add_child(pfd)
	# Sculpted front & rear chest flotation panels
	_add(pfd, _box(Vector3(0.46, 0.46, 0.14)), pfd_mat, Vector3(0.0, 0.40, -0.14))
	_add(pfd, _box(Vector3(0.44, 0.46, 0.13)), pfd_mat, Vector3(0.0, 0.40, 0.14))
	# Side wrap flotation ribs
	for sx: float in [-1.0, 1.0]:
		_add(pfd, _box(Vector3(0.10, 0.42, 0.30)), pfd_mat, Vector3(sx * 0.23, 0.39, 0.0))
		# Padded PFD shoulder straps
		_add(pfd, _box(Vector3(0.11, 0.14, 0.28)), pfd_mat, Vector3(sx * 0.16, 0.64, 0.0))
	# Two dark webbing horizontal chest straps + silver quick-release buckles!
	for sy: float in [0.29, 0.46]:
		_add(pfd, _box(Vector3(0.50, 0.048, 0.36)), strap_dark, Vector3(0.0, sy, 0.0))
		_add(pfd, _box(Vector3(0.085, 0.062, 0.045)), buckle_silver, Vector3(0.0, sy, -0.21))

	# Head + Sculpted Whitewater Helmet + Sporty Wrap-Around Water Goggles (ALL inside _head for Pilot POV culling!)
	_head = Node3D.new()
	_head.name = "RacerHead"
	_torso.add_child(_head)
	# Neck & sculpted head
	_add(_head, _cyl(0.075, 0.085, 0.16, 12), skin, Vector3(0.0, 0.76, 0.0))
	_add(_head, _sphere(0.20, 16), skin, Vector3(0.0, 0.91, 0.0), Vector3.ZERO, Vector3(0.92, 1.04, 0.98))
	# Subtle nose contour facing forward (-Z)
	_add(_head, _sphere(0.036, 8), skin, Vector3(0.0, 0.89, -0.19), Vector3.ZERO, Vector3(0.8, 1.0, 1.2))
	# Sculpted whitewater helmet shell (domed shell + curved brow visor + ear-guards)
	_add(_head, VesselMeshBuilder.get_helmet_shell_mesh(), helmet_mat, Vector3(0.0, 0.93, 0.01), Vector3.ZERO, Vector3.ONE, false, "HelmetShell")
	# Top helmet drainage vents & dark chin strap
	for vx: float in [-0.07, 0.0, 0.07]:
		_add(_head, _box(Vector3(0.032, 0.025, 0.12)), strap_dark, Vector3(vx, 1.15, -0.02))
	_add(_head, _cyl(0.185, 0.185, 0.03, 14), strap_dark, Vector3(0.0, 0.79, -0.02), Vector3(0.32, 0.0, 0.0))

	# Sporty wrap-around water sunglasses / goggles (direct MeshInstance3D children of _head)
	_add(_head, _box(Vector3(0.29, 0.088, 0.075)), goggle_frame, Vector3(0.0, 0.92, -0.17), Vector3.ZERO, Vector3.ONE, false, "WaterGoggles")
	_add(_head, _box(Vector3(0.265, 0.068, 0.045)), goggle_lens, Vector3(0.0, 0.92, -0.198), Vector3.ZERO, Vector3.ONE, false, "WaterGogglesLens")
	_apply_head_layer()

	# Articulated shoulders, wetsuit upper arms, forearms & neoprene-gloved gripping hands
	_arm_l = Node3D.new()
	_arm_l.name = "ArmL"
	_arm_l.position = Vector3(-0.31, 0.58, -0.04)
	_torso.add_child(_arm_l)
	_add(_arm_l, _sphere(0.088, 12), wetsuit, Vector3.ZERO)
	_add(_arm_l, _capsule(0.066, 0.34), sleeve_acc, Vector3(0.0, -0.14, 0.0))
	_add(_arm_l, _capsule(0.056, 0.30), skin, Vector3(0.0, -0.34, -0.02), Vector3(0.12, 0.0, 0.0))
	_add(_arm_l, _sphere(0.064, 10), glove_mat, Vector3(0.0, -0.49, -0.04))

	_arm_r = Node3D.new()
	_arm_r.name = "ArmR"
	_arm_r.position = Vector3(0.31, 0.58, -0.04)
	_torso.add_child(_arm_r)
	_add(_arm_r, _sphere(0.088, 12), wetsuit, Vector3.ZERO)
	_add(_arm_r, _capsule(0.066, 0.34), sleeve_acc, Vector3(0.0, -0.14, 0.0))
	_add(_arm_r, _capsule(0.056, 0.30), skin, Vector3(0.0, -0.34, -0.02), Vector3(0.12, 0.0, 0.0))
	_add(_arm_r, _sphere(0.064, 10), glove_mat, Vector3(0.0, -0.49, -0.04))

	_rider.transform = _rider_seat

# ==============================================================================
# 5. SCULPTED VESSEL-SPECIFIC PADDLES
# ==============================================================================

func _build_paddles() -> void:
	var wood_maps: Dictionary = VesselTextures.get_carved_wood_maps()
	var ash_wood: StandardMaterial3D = StandardMaterial3D.new()
	ash_wood.albedo_texture = wood_maps["albedo"]
	ash_wood.roughness = 0.52

	var carbon_maps: Dictionary = VesselTextures.get_carbon_weave_maps()
	var carbon_shaft: StandardMaterial3D = StandardMaterial3D.new()
	carbon_shaft.albedo_texture = carbon_maps["albedo"]
	carbon_shaft.normal_enabled = true
	carbon_shaft.normal_texture = carbon_maps["normal"]
	carbon_shaft.roughness = 0.38

	var rubber_ring: StandardMaterial3D = _mat(Color(0.08, 0.09, 0.11), 0.72)
	var racing_blade: StandardMaterial3D = StandardMaterial3D.new()
	racing_blade.albedo_color = Color(0.96, 0.28, 0.08)
	racing_blade.roughness = 0.22
	racing_blade.clearcoat_enabled = true
	racing_blade.clearcoat = 0.85

	var duck_yellow: StandardMaterial3D = StandardMaterial3D.new()
	duck_yellow.albedo_color = Color(1.0, 0.84, 0.08)
	duck_yellow.roughness = 0.22
	duck_yellow.clearcoat_enabled = true
	duck_yellow.clearcoat = 0.75

	var duck_orange: StandardMaterial3D = StandardMaterial3D.new()
	duck_orange.albedo_color = Color(0.98, 0.44, 0.05)
	duck_orange.roughness = 0.24
	duck_orange.clearcoat_enabled = true
	duck_orange.clearcoat = 0.75

	match vessel_id:
		VesselRoster.KAYAK:
			# Carbon-fibre double-bladed slalom kayak paddle with drip rings & asymmetric spooned blades!
			_paddle_rig = Node3D.new()
			_paddle_rig.name = "KayakPaddle"
			_paddle_rig.position = Vector3(0.0, 0.56, -0.44)
			_torso.add_child(_paddle_rig)
			_add(_paddle_rig, _cyl(0.026, 0.026, 2.15, 12), carbon_shaft, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5))
			# Ergonomic grip wraps & rubber drip rings
			for gx: float in [-0.42, 0.42]:
				_add(_paddle_rig, _cyl(0.032, 0.032, 0.24, 10), rubber_ring, Vector3(gx, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5))
			for dx: float in [-0.94, 0.94]:
				_add(_paddle_rig, _cyl(0.054, 0.054, 0.028, 12), rubber_ring, Vector3(dx, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5))
			# Asymmetric spooned racing blades (feathered 35 deg!)
			_add(_paddle_rig, VesselMeshBuilder.get_kayak_blade_mesh(), racing_blade, Vector3(1.04, 0.0, 0.0), Vector3(0.58, 0.0, 0.0))
			_add(_paddle_rig, VesselMeshBuilder.get_kayak_blade_mesh(), racing_blade, Vector3(-1.04, 0.0, 0.0), Vector3(0.0, PI, 0.0))
		VesselRoster.RUBBER_DUCK:
			# Playful bright yellow-and-orange moulded twin paddles/oars!
			_oar_l = Node3D.new()
			_oar_l.name = "DuckOarL"
			_oar_l.position = Vector3(-0.88, 0.36, -0.15)
			_rider.add_child(_oar_l)
			_add(_oar_l, _cyl(0.030, 0.030, 1.25, 10), duck_yellow, Vector3(-0.52, -0.14, 0.0), Vector3(0.0, 0.0, PI * 0.5 + 0.35))
			_add(_oar_l, _cyl(0.038, 0.038, 0.22, 10), duck_orange, Vector3(-0.08, -0.02, 0.0), Vector3(0.0, 0.0, PI * 0.5 + 0.35))
			_add(_oar_l, VesselMeshBuilder.get_kayak_blade_mesh(), duck_orange, Vector3(-1.04, -0.32, 0.0), Vector3(0.0, PI, -0.35), Vector3(0.88, 1.12, 1.1))
			var tip_l: Node3D = Node3D.new()
			tip_l.name = "OarBladeTip"
			tip_l.position = Vector3(-1.04, -0.32, 0.0)
			_oar_l.add_child(tip_l)

			_oar_r = Node3D.new()
			_oar_r.name = "DuckOarR"
			_oar_r.position = Vector3(0.88, 0.36, -0.15)
			_rider.add_child(_oar_r)
			_add(_oar_r, _cyl(0.030, 0.030, 1.25, 10), duck_yellow, Vector3(0.52, -0.14, 0.0), Vector3(0.0, 0.0, -PI * 0.5 - 0.35))
			_add(_oar_r, _cyl(0.038, 0.038, 0.22, 10), duck_orange, Vector3(0.08, -0.02, 0.0), Vector3(0.0, 0.0, -PI * 0.5 - 0.35))
			_add(_oar_r, VesselMeshBuilder.get_kayak_blade_mesh(), duck_orange, Vector3(1.04, -0.32, 0.0), Vector3(0.0, 0.0, -0.35), Vector3(0.88, 1.12, 1.1))
			var tip_r: Node3D = Node3D.new()
			tip_r.name = "OarBladeTip"
			tip_r.position = Vector3(1.04, -0.32, 0.0)
			_oar_r.add_child(tip_r)
		_:
			# Log Flume sculpted ash-wood canoe paddle with rounded T-grip & teardrop laminated blade!
			_paddle_rig = Node3D.new()
			_paddle_rig.name = "CanoePaddle"
			_paddle_rig.position = Vector3(0.58, 0.54, -0.38)
			_torso.add_child(_paddle_rig)
			_add(_paddle_rig, _cyl(0.030, 0.036, 1.52, 12), ash_wood, Vector3(0.0, -0.15, 0.0))
			# Ergonomic rounded T-grip handle at top
			_add(_paddle_rig, _capsule(0.034, 0.22), ash_wood, Vector3(0.0, 0.62, 0.0), Vector3(0.0, 0.0, PI * 0.5))
			# Leather grip wrap on lower shaft
			_add(_paddle_rig, _cyl(0.036, 0.036, 0.22, 10), rubber_ring, Vector3(0.0, -0.12, 0.0))
			# Sculpted teardrop laminated wooden blade!
			_add(_paddle_rig, VesselMeshBuilder.get_canoe_paddle_blade_mesh(), ash_wood, Vector3(0.0, -0.88, 0.0))

func _build_boost_aura() -> void:
	_boost_aura = MeshInstance3D.new()
	_boost_aura.name = "BoostAura"
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 1.45
	tm.outer_radius = 1.75
	tm.rings = 20
	tm.ring_segments = 8
	_boost_aura.mesh = tm
	_boost_aura_mat = _mat(Color(1.0, 0.75, 0.1, 0.85), 0.2)
	_boost_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_boost_aura_mat.emission_enabled = true
	_boost_aura_mat.emission = Color(1.0, 0.75, 0.1)
	_boost_aura.material_override = _boost_aura_mat
	_boost_aura.position = Vector3(0.0, 0.45, 0.0)
	_boost_aura.visible = false
	_hull.add_child(_boost_aura)

func _build_anchor_rig() -> void:
	_anchor_rig = Node3D.new()
	_anchor_rig.name = "AnchorRig"
	_anchor_rig.position = Vector3(0.0, 0.38, 1.55)
	_anchor_rig.visible = false
	add_child(_anchor_rig)

	var iron: StandardMaterial3D = _mat(Color(0.16, 0.18, 0.22), 0.35, 0.85)
	var iron_hi: StandardMaterial3D = _mat(Color(0.42, 0.46, 0.52), 0.28, 0.88)
	var foam_mat: StandardMaterial3D = StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.78)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var stern_ring: MeshInstance3D = MeshInstance3D.new()
	var srt: TorusMesh = TorusMesh.new()
	srt.inner_radius = 0.09; srt.outer_radius = 0.17
	stern_ring.mesh = srt
	stern_ring.material_override = iron_hi
	stern_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_anchor_rig.add_child(stern_ring)

	var p_start: Vector3 = Vector3(0.0, 0.0, 0.08)
	var p_end: Vector3 = Vector3(0.0, -0.52, 2.55)
	var link_count: int = 11
	var link_tm: TorusMesh = TorusMesh.new()
	link_tm.inner_radius = 0.055; link_tm.outer_radius = 0.115
	link_tm.rings = 12; link_tm.ring_segments = 6
	for k: int in range(link_count):
		var frac: float = (float(k) + 0.5) / float(link_count)
		var pos_k: Vector3 = p_start.lerp(p_end, frac)
		pos_k.y -= sin(frac * PI) * 0.14
		var lnk: MeshInstance3D = MeshInstance3D.new()
		lnk.mesh = link_tm
		lnk.material_override = iron if (k % 2 == 0) else iron_hi
		lnk.position = pos_k
		lnk.scale = Vector3(0.95, 1.45, 0.95)
		lnk.rotation = Vector3(PI * 0.42, 0.0, 0.0 if (k % 2 == 0) else PI * 0.5)
		_anchor_rig.add_child(lnk)

	var anchor_body: Node3D = Node3D.new()
	anchor_body.name = "DroppedAnchor"
	anchor_body.position = p_end
	anchor_body.rotation = Vector3(0.58, 0.0, 0.0)
	_anchor_rig.add_child(anchor_body)

	var shackle: MeshInstance3D = MeshInstance3D.new()
	var sht: TorusMesh = TorusMesh.new()
	sht.inner_radius = 0.11; sht.outer_radius = 0.21
	shackle.mesh = sht
	shackle.material_override = iron_hi
	anchor_body.add_child(shackle)

	_add(anchor_body, _cyl(0.09, 0.12, 1.25), iron, Vector3(0.0, -0.68, 0.0))
	_add(anchor_body, _cyl(0.075, 0.075, 0.96), iron_hi, Vector3(0.0, -0.24, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	_add(anchor_body, _sphere(0.11), iron_hi, Vector3(-0.50, -0.24, 0.0))
	_add(anchor_body, _sphere(0.11), iron_hi, Vector3(0.50, -0.24, 0.0))
	_add(anchor_body, _sphere(0.16), iron, Vector3(0.0, -1.28, 0.0))

	for side: float in [-1.0, 1.0]:
		_add(anchor_body, _cyl(0.075, 0.095, 0.56), iron, Vector3(side * 0.25, -1.16, 0.0), Vector3(0.0, 0.0, side * 1.08))
		_add(anchor_body, _cyl(0.06, 0.08, 0.46), iron, Vector3(side * 0.56, -0.92, 0.0), Vector3(0.0, 0.0, side * 0.48))
		_add(anchor_body, _cyl(0.015, 0.14, 0.34), iron_hi, Vector3(side * 0.68, -0.68, 0.0), Vector3(0.0, 0.0, side * 0.24))

	var drag_wake: MeshInstance3D = MeshInstance3D.new()
	var dwt: TorusMesh = TorusMesh.new()
	dwt.inner_radius = 0.28; dwt.outer_radius = 0.62
	drag_wake.mesh = dwt
	drag_wake.scale = Vector3(1.15, 0.15, 1.85)
	drag_wake.position = Vector3(0.0, -0.34, 2.65)
	drag_wake.material_override = foam_mat
	_anchor_rig.add_child(drag_wake)

func _build_particles() -> void:
	var pm: SphereMesh = _sphere(0.08, 8)
	var foam: StandardMaterial3D = _mat(Color(0.95, 0.98, 1.0, 0.85), 0.9)
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = foam

	_spray = CPUParticles3D.new()
	_spray.name = "WakeSpray"
	_spray.emitting = false
	_spray.amount = 48
	_spray.lifetime = 0.8
	_spray.local_coords = false
	_spray.direction = Vector3(0.0, 0.6, 1.0)
	_spray.spread = 25.0
	_spray.gravity = Vector3(0.0, -6.0, 0.0)
	_spray.position = Vector3(0.0, 0.15, 1.9)
	_spray.mesh = pm
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.4
	add_child(_spray)

	_paddle_splash = CPUParticles3D.new()
	_paddle_splash.name = "PaddleSplash"
	_paddle_splash.emitting = false
	_paddle_splash.amount = 20
	_paddle_splash.lifetime = 0.45
	_paddle_splash.local_coords = false
	_paddle_splash.direction = Vector3(0.0, 0.85, 0.5)
	_paddle_splash.spread = 48.0
	_paddle_splash.initial_velocity_min = 1.4
	_paddle_splash.initial_velocity_max = 2.8
	_paddle_splash.gravity = Vector3(0.0, -8.0, 0.0)
	_paddle_splash.position = Vector3(0.0, 0.18, 0.0)
	_paddle_splash.mesh = pm
	_paddle_splash.scale_amount_min = 0.45
	_paddle_splash.scale_amount_max = 0.95
	add_child(_paddle_splash)

	_splash = CPUParticles3D.new()
	_splash.name = "CapsizeSplash"
	_splash.emitting = false
	_splash.one_shot = true
	_splash.explosiveness = 0.92
	_splash.amount = 36
	_splash.lifetime = 1.05
	_splash.local_coords = false
	_splash.direction = Vector3(0.0, 1.0, 0.0)
	_splash.spread = 68.0
	_splash.initial_velocity_min = 2.8
	_splash.initial_velocity_max = 5.6
	_splash.gravity = Vector3(0.0, -9.5, 0.0)
	_splash.scale_amount_min = 0.65
	_splash.scale_amount_max = 1.65
	_splash.position = Vector3(0.0, 0.12, 0.0)
	_splash.mesh = pm
	add_child(_splash)

	_geyser_splash = CPUParticles3D.new()
	_geyser_splash.name = "GeyserSplash"
	_geyser_splash.emitting = false
	_geyser_splash.one_shot = true
	_geyser_splash.explosiveness = 0.94
	_geyser_splash.amount = 28
	_geyser_splash.lifetime = 1.15
	_geyser_splash.local_coords = false
	_geyser_splash.direction = Vector3(0.0, 1.0, 0.0)
	_geyser_splash.spread = 22.0
	_geyser_splash.initial_velocity_min = 4.5
	_geyser_splash.initial_velocity_max = 8.5
	_geyser_splash.gravity = Vector3(0.0, -10.5, 0.0)
	_geyser_splash.scale_amount_min = 0.9
	_geyser_splash.scale_amount_max = 2.1
	_geyser_splash.position = Vector3(0.0, 0.15, 0.0)
	_geyser_splash.mesh = pm
	add_child(_geyser_splash)

	_foam_ring = MeshInstance3D.new()
	_foam_ring.name = "SplashFoamRing"
	var fm: TorusMesh = TorusMesh.new()
	fm.inner_radius = 0.72
	fm.outer_radius = 1.12
	fm.rings = 20
	fm.ring_segments = 8
	_foam_ring.mesh = fm
	_foam_ring_mat = StandardMaterial3D.new()
	_foam_ring_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.85)
	_foam_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foam_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foam_ring.material_override = _foam_ring_mat
	_foam_ring.position = Vector3(0.0, 0.08, 0.0)
	_foam_ring.visible = false
	add_child(_foam_ring)

	_dive_bubbles = CPUParticles3D.new()
	_dive_bubbles.name = "DiveBubbles"
	_dive_bubbles.emitting = false
	_dive_bubbles.amount = 36
	_dive_bubbles.lifetime = 0.95
	_dive_bubbles.local_coords = false
	_dive_bubbles.direction = Vector3(0.0, 1.0, 0.25)
	_dive_bubbles.spread = 38.0
	_dive_bubbles.initial_velocity_min = 0.8
	_dive_bubbles.initial_velocity_max = 2.0
	_dive_bubbles.gravity = Vector3(0.0, 1.4, 0.0)
	_dive_bubbles.position = Vector3(0.0, -0.35, 0.0)
	_dive_bubbles.mesh = pm
	_dive_bubbles.scale_amount_min = 0.75
	_dive_bubbles.scale_amount_max = 1.65
	add_child(_dive_bubbles)

# ------------------------------------------------------------------------------
# Pilot POV: per-racer head render layer (recursive across helmet + goggles)
# ------------------------------------------------------------------------------
static func head_layer_mask_for_peer(peer_id: int) -> int:
	var bit: int = clampi(peer_id, 1, 19)
	return 1 << bit

func set_head_owner_peer(peer_id: int) -> void:
	_head_peer_id = peer_id
	_apply_head_layer()

func _apply_head_layer() -> void:
	if _head == null or _head_peer_id <= 0:
		return
	var mask: int = head_layer_mask_for_peer(_head_peer_id)
	_apply_layer_recursive(_head, mask)

static func _apply_layer_recursive(node: Node, mask: int) -> void:
	for c: Node in node.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers = mask
		_apply_layer_recursive(c, mask)

func get_head_node() -> Node3D:
	return _head

func get_rider_seat_height() -> float:
	return _rider_seat.origin.y

# ------------------------------------------------------------------------------
# Heavy Ram: reinforced 3D battering ram / spiked prow on the bow
# ------------------------------------------------------------------------------
func _build_ram_prow() -> void:
	_ram_prow = Node3D.new()
	_ram_prow.name = "HeavyRamProw"
	_ram_prow.visible = false
	_hull.add_child(_ram_prow)
	var iron: StandardMaterial3D = _mat(Color(0.30, 0.32, 0.36), 0.35, 0.85)
	var brass: StandardMaterial3D = _mat(Color(0.95, 0.70, 0.18), 0.30, 0.80)
	brass.emission_enabled = true
	brass.emission = Color(0.9, 0.55, 0.1) * 0.35
	var bow_z: float = -2.3
	var base_y: float = 0.55
	if vessel_id == VesselRoster.RUBBER_DUCK:
		bow_z = -2.15
		base_y = 0.60
	elif vessel_id == VesselRoster.KAYAK:
		bow_z = -2.45
		base_y = 0.30
	_add(_ram_prow, _box(Vector3(1.25, 0.42, 0.55)), iron, Vector3(0.0, base_y, bow_z + 0.55))
	_add(_ram_prow, _box(Vector3(1.32, 0.10, 0.60)), brass, Vector3(0.0, base_y + 0.24, bow_z + 0.55))
	_add(_ram_prow, _cyl(0.0, 0.26, 1.25), iron, Vector3(0.0, base_y, bow_z - 0.35), Vector3(-PI / 2.0, 0.0, 0.0))
	for sx: float in [-1.0, 1.0]:
		_add(_ram_prow, _cyl(0.0, 0.15, 0.85), brass, Vector3(sx * 0.48, base_y + 0.02, bow_z - 0.05), Vector3(-PI / 2.0, sx * 0.45, 0.0))
	for sx2: float in [-0.45, 0.0, 0.45]:
		_add(_ram_prow, _sphere(0.06, 10), brass, Vector3(sx2, base_y + 0.05, bow_z + 0.26))

func is_ram_prow_visible() -> bool:
	return _ram_prow != null and _ram_prow.visible

func is_outboard_motor_visible() -> bool:
	return _outboard_motor != null and _outboard_motor.visible

func is_bow_cannon_visible() -> bool:
	return _bow_cannon != null and _bow_cannon.visible

func trigger_cannon_flash() -> void:
	_cannon_flash_t = 0.28

func _build_outboard_motor() -> void:
	_outboard_motor = Node3D.new()
	_outboard_motor.name = "OutboardMotorRig"
	_outboard_motor.visible = false
	var stern_z: float = 1.65
	var stern_y: float = 0.36
	match vessel_id:
		VesselRoster.RUBBER_DUCK:
			stern_z = 1.18
			stern_y = 0.34
		VesselRoster.KAYAK:
			stern_z = 1.98
			stern_y = 0.28
	_outboard_motor.position = Vector3(0.0, stern_y, stern_z)
	_hull.add_child(_outboard_motor)

	var cowl_gloss: StandardMaterial3D = _mat(Color(0.09, 0.11, 0.15), 0.16, 0.65)
	cowl_gloss.clearcoat_enabled = true
	cowl_gloss.clearcoat = 0.85
	var cowl_silver: StandardMaterial3D = _mat(Color(0.76, 0.80, 0.86), 0.22, 0.80)
	var stripe_red: StandardMaterial3D = _mat(Color(0.96, 0.16, 0.14), 0.22, 0.18)
	stripe_red.emission_enabled = true
	stripe_red.emission = Color(0.75, 0.10, 0.08)
	stripe_red.emission_energy_multiplier = 0.25
	var chrome: StandardMaterial3D = _mat(Color(0.88, 0.91, 0.95), 0.14, 0.92)
	var prop_brass: StandardMaterial3D = _mat(Color(0.96, 0.76, 0.22), 0.20, 0.90)
	var foam_mat: StandardMaterial3D = _mat(Color(0.94, 0.99, 1.0, 0.85), 0.18, 0.0)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.emission_enabled = true
	foam_mat.emission = Color(0.70, 0.96, 1.0)
	foam_mat.emission_energy_multiplier = 0.55

	# Heavy transom clamp bracket + twin thumbscrews
	_add(_outboard_motor, _box(Vector3(0.36, 0.26, 0.24)), chrome, Vector3(0.0, 0.02, -0.05))
	_add(_outboard_motor, _cyl(0.04, 0.04, 0.18, 8), cowl_silver, Vector3(-0.11, 0.08, -0.18), Vector3(PI * 0.5, 0.0, 0.0))
	_add(_outboard_motor, _cyl(0.04, 0.04, 0.18, 8), cowl_silver, Vector3(0.11, 0.08, -0.18), Vector3(PI * 0.5, 0.0, 0.0))
	# Sculpted aerodynamic outboard motor cowling/hood (rounded capsule-style + top cap)
	var hood_m: SphereMesh = SphereMesh.new()
	hood_m.radius = 0.27; hood_m.height = 0.54; hood_m.radial_segments = 16; hood_m.rings = 10
	var hood: MeshInstance3D = _add(_outboard_motor, hood_m, cowl_gloss, Vector3(0.0, 0.48, 0.22))
	hood.scale = Vector3(0.88, 0.88, 1.48)
	# Lower cowling pan + red/white marine racing stripes + rear air intake louver
	_add(_outboard_motor, _box(Vector3(0.42, 0.14, 0.62)), cowl_silver, Vector3(0.0, 0.28, 0.20))
	_add(_outboard_motor, _box(Vector3(0.49, 0.08, 0.58)), stripe_red, Vector3(0.0, 0.49, 0.22))
	_add(_outboard_motor, _box(Vector3(0.50, 0.03, 0.52)), chrome, Vector3(0.0, 0.55, 0.22))
	# Ergonomic throttle tiller handle reaching forward to pilot
	_add(_outboard_motor, _cyl(0.032, 0.038, 0.64, 10), cowl_gloss, Vector3(-0.20, 0.38, -0.24), Vector3(PI * 0.5, 0.22, 0.0))
	_add(_outboard_motor, _cyl(0.045, 0.045, 0.18, 10), stripe_red, Vector3(-0.27, 0.38, -0.54), Vector3(PI * 0.5, 0.22, 0.0))
	# Streamlined vertical drive shaft, anti-cavitation plate, torpedo gearcase & skeg
	_add(_outboard_motor, _box(Vector3(0.11, 0.72, 0.24)), cowl_silver, Vector3(0.0, -0.08, 0.18))
	_add(_outboard_motor, _box(Vector3(0.38, 0.035, 0.44)), cowl_gloss, Vector3(0.0, -0.24, 0.24))
	_add(_outboard_motor, _cyl(0.085, 0.105, 0.46, 12), cowl_gloss, Vector3(0.0, -0.36, 0.22), Vector3(PI * 0.5, 0.0, 0.0))
	var skeg_m: PrismMesh = PrismMesh.new()
	skeg_m.size = Vector3(0.035, 0.26, 0.24)
	_add(_outboard_motor, skeg_m, cowl_gloss, Vector3(0.0, -0.52, 0.24), Vector3(PI, 0.0, 0.0))
	# Spinning 3-blade brass marine propeller
	_motor_prop = Node3D.new()
	_motor_prop.name = "Propeller"
	_motor_prop.position = Vector3(0.0, -0.36, 0.47)
	_outboard_motor.add_child(_motor_prop)
	_add(_motor_prop, _cyl(0.055, 0.065, 0.14, 10), prop_brass, Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0))
	for bi: int in range(3):
		var ang: float = float(bi) * (TAU / 3.0)
		var blade: MeshInstance3D = _add(_motor_prop, _box(Vector3(0.085, 0.24, 0.022)), prop_brass, Vector3(cos(ang) * 0.13, sin(ang) * 0.13, 0.0))
		blade.rotation = Vector3(0.34, 0.0, ang - PI * 0.5)
	# Frothy whitewater prop-wash & rising rooster-tail plume!
	_motor_wash = Node3D.new()
	_motor_wash.name = "PropWashRoosterTail"
	_motor_wash.position = Vector3(0.0, -0.26, 0.65)
	_outboard_motor.add_child(_motor_wash)
	var w1: SphereMesh = SphereMesh.new(); w1.radius = 0.46; w1.height = 0.92
	var m1: MeshInstance3D = _add(_motor_wash, w1, foam_mat, Vector3(0.0, 0.0, 0.55))
	m1.scale = Vector3(1.05, 0.28, 1.75)
	# Arched rooster-tail spray jet
	var rt_m: CylinderMesh = CylinderMesh.new(); rt_m.top_radius = 0.36; rt_m.bottom_radius = 0.10; rt_m.height = 1.65; rt_m.radial_segments = 10
	_add(_motor_wash, rt_m, foam_mat, Vector3(0.0, 0.48, 0.98), Vector3(0.95, 0.0, 0.0))

func _build_bow_cannon() -> void:
	_bow_cannon = Node3D.new()
	_bow_cannon.name = "BowCannonRig"
	_bow_cannon.visible = false
	var bow_z: float = -1.35
	var bow_y: float = 0.44
	match vessel_id:
		VesselRoster.RUBBER_DUCK:
			bow_z = -0.96
			bow_y = 0.46
		VesselRoster.KAYAK:
			bow_z = -1.78
			bow_y = 0.34
	_bow_cannon.position = Vector3(0.0, bow_y, bow_z)
	_hull.add_child(_bow_cannon)

	var iron: StandardMaterial3D = _mat(Color(0.13, 0.14, 0.17), 0.26, 0.88)
	var brass: StandardMaterial3D = _mat(Color(0.94, 0.74, 0.20), 0.22, 0.90)
	var oak: StandardMaterial3D = _mat(Color(0.40, 0.23, 0.10), 0.68, 0.0)
	# Detailed naval oak carriage with side cheeks & wooden truck wheels
	_add(_bow_cannon, _box(Vector3(0.48, 0.12, 0.56)), oak, Vector3(0.0, 0.06, 0.06))
	_add(_bow_cannon, _box(Vector3(0.08, 0.22, 0.52)), oak, Vector3(-0.20, 0.17, 0.06))
	_add(_bow_cannon, _box(Vector3(0.08, 0.22, 0.52)), oak, Vector3(0.20, 0.17, 0.06))
	for wx: float in [-0.26, 0.26]:
		for wz: float in [-0.14, 0.24]:
			_add(_bow_cannon, _cyl(0.09, 0.09, 0.05, 10), iron, Vector3(wx, 0.06, wz), Vector3(0.0, 0.0, PI * 0.5))
	# Tapered dark cast-iron barrel + cascabel knob + twin brass reinforcement bands + muzzle swell
	_add(_bow_cannon, _cyl(0.105, 0.165, 0.96, 14), iron, Vector3(0.0, 0.27, -0.24), Vector3(PI * 0.48, 0.0, 0.0))
	_add(_bow_cannon, _sphere(0.155, 12), iron, Vector3(0.0, 0.24, 0.24))
	_add(_bow_cannon, _sphere(0.075, 10), brass, Vector3(0.0, 0.24, 0.40))
	for bz: float in [0.06, -0.28, -0.68]:
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 0.095 if bz < -0.5 else 0.125
		ring.outer_radius = 0.155 if bz < -0.5 else 0.175
		_add(_bow_cannon, ring, brass, Vector3(0.0, 0.26 + (-bz) * 0.03, bz), Vector3(PI * 0.5, 0.0, 0.0))
	# Bright muzzle flash + smoke puff node (shown briefly on each of the 5 cannonball shots!)
	_cannon_flash = Node3D.new()
	_cannon_flash.name = "CannonMuzzleFlash"
	_cannon_flash.position = Vector3(0.0, 0.30, -0.82)
	_cannon_flash.visible = false
	_bow_cannon.add_child(_cannon_flash)
	var flash_mat: StandardMaterial3D = _mat(Color(1.0, 0.78, 0.20, 0.92), 0.15, 0.0)
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.emission_enabled = true; flash_mat.emission = Color(1.0, 0.62, 0.10); flash_mat.emission_energy_multiplier = 2.8
	var smoke_mat: StandardMaterial3D = _mat(Color(0.88, 0.90, 0.92, 0.68), 0.85, 0.0)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add(_cannon_flash, _sphere(0.32, 10), flash_mat, Vector3.ZERO)
	_add(_cannon_flash, _sphere(0.46, 10), smoke_mat, Vector3(0.0, 0.16, -0.35))
	_add(_cannon_flash, _sphere(0.34, 10), smoke_mat, Vector3(-0.26, 0.10, -0.22))
	_add(_cannon_flash, _sphere(0.34, 10), smoke_mat, Vector3(0.26, 0.10, -0.22))

func _build_drink_trail() -> void:
	_drink_trail = Node3D.new()
	_drink_trail.name = "EnergyDrinkTrail"
	_drink_trail.visible = false
	_hull.add_child(_drink_trail)
	var cyan_mat: StandardMaterial3D = _mat(Color(0.18, 0.98, 1.0, 0.78), 0.15, 0.0)
	cyan_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cyan_mat.emission_enabled = true; cyan_mat.emission = Color(0.15, 0.96, 1.0); cyan_mat.emission_energy_multiplier = 2.0
	var lime_mat: StandardMaterial3D = _mat(Color(0.58, 1.0, 0.22, 0.82), 0.15, 0.0)
	lime_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lime_mat.emission_enabled = true; lime_mat.emission = Color(0.52, 1.0, 0.18); lime_mat.emission_energy_multiplier = 2.2
	# Twin electric-cyan/lime speed-ribbons streaming aft from hull sides + fizzy bubble spheres
	for sx: float in [-0.78, 0.78]:
		var rib: MeshInstance3D = _add(_drink_trail, _cyl(0.03, 0.14, 2.8, 8), cyan_mat, Vector3(sx, 0.34, 1.45), Vector3(PI * 0.5, 0.0, 0.0))
		rib.scale = Vector3(1.0, 1.0, 0.65)
		_add(_drink_trail, _cyl(0.02, 0.10, 2.2, 8), lime_mat, Vector3(sx * 0.75, 0.52, 1.15), Vector3(PI * 0.5, 0.0, 0.0))
	for bi: int in range(6):
		var bx: float = (-0.55 if bi % 2 == 0 else 0.55) * (0.7 + 0.3 * float(bi % 3))
		var bz: float = 0.6 + float(bi) * 0.42
		var by: float = 0.28 + float(bi % 3) * 0.16
		_add(_drink_trail, _sphere(0.11, 8), lime_mat if bi % 2 == 0 else cyan_mat, Vector3(bx, by, bz))

func _build_water_cannon() -> void:
	_water_cannon = Node3D.new()
	_water_cannon.name = "WaterCannonRig"
	_water_cannon.visible = false
	var bow_z: float = -1.78
	var bow_y: float = 0.78
	if vessel_id == VesselRoster.RUBBER_DUCK:
		bow_z = -1.42
		bow_y = 0.84
	elif vessel_id == VesselRoster.KAYAK:
		bow_z = -1.68
		bow_y = 0.44
	_water_cannon.position = Vector3(0.0, bow_y, bow_z)
	_hull.add_child(_water_cannon)

	var brass: StandardMaterial3D = _mat(Color(0.88, 0.68, 0.22), 0.26, 0.86)
	var chrome: StandardMaterial3D = _mat(Color(0.82, 0.86, 0.90), 0.18, 0.92)
	var hose_dark: StandardMaterial3D = _mat(Color(0.14, 0.16, 0.20), 0.55)
	_add(_water_cannon, _cyl(0.13, 0.16, 0.14, 12), hose_dark, Vector3(0.0, 0.05, 0.0))
	_add(_water_cannon, _sphere(0.12, 12), brass, Vector3(0.0, 0.18, 0.0))
	_add(_water_cannon, _cyl(0.055, 0.095, 0.56, 12), brass, Vector3(0.0, 0.24, -0.26), Vector3(PI * 0.46, 0.0, 0.0))
	_add(_water_cannon, _cyl(0.042, 0.068, 0.22, 12), chrome, Vector3(0.0, 0.28, -0.60), Vector3(PI * 0.46, 0.0, 0.0))
	var nozzle_ring: TorusMesh = TorusMesh.new()
	nozzle_ring.inner_radius = 0.042; nozzle_ring.outer_radius = 0.072
	_add(_water_cannon, nozzle_ring, brass, Vector3(0.0, 0.29, -0.70), Vector3(PI * 0.5, 0.0, 0.0))

	_water_jet = Node3D.new()
	_water_jet.name = "WaterJetBeam"
	_water_jet.position = Vector3(0.0, 0.29, -0.72)
	_water_jet.visible = false
	_water_cannon.add_child(_water_jet)
	var jet_core: StandardMaterial3D = _mat(Color(0.88, 0.98, 1.0, 0.88), 0.15)
	jet_core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jet_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var jet_outer: StandardMaterial3D = _mat(Color(0.28, 0.86, 1.0, 0.48), 0.20)
	jet_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jet_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add(_water_jet, _cyl(0.06, 0.42, 24.0, 12), jet_core, Vector3(0.0, 0.0, -12.0), Vector3(PI * 0.5, 0.0, 0.0))
	_add(_water_jet, _cyl(0.11, 0.88, 24.0, 12), jet_outer, Vector3(0.0, 0.0, -12.0), Vector3(PI * 0.5, 0.0, 0.0))

func is_submerged_visual() -> bool:
	return _was_submerged


## v0.4.2: Batch hidden/secondary power-up rigs and disable shadows on spray/foam/trails/particles.
func _optimize_vessel_v042() -> void:
	for no_sh_n: String in ["WakeSpray", "PaddleSplash", "CapsizeSplash", "GeyserSplash", "SplashFoamRing", "DiveBubbles", "BoostAura"]:
		var pn: Node = get_node_or_null(no_sh_n)
		if pn != null:
			MeshBatcher.disable_shadows_recursive(pn)
	if _hull != null:
		for rig_name: String in ["HeavyRamProw", "EnergyDrinkTrail"]:
			var rn: Node3D = _hull.get_node_or_null(rig_name) as Node3D
			if rn != null:
				MeshBatcher.batch_subtree(rn, {
					"batch_prefix": rig_name + "Batched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				MeshBatcher.disable_shadows_recursive(rn)
		var ob: Node3D = _hull.get_node_or_null("OutboardMotorRig") as Node3D
		if ob != null:
			MeshBatcher.batch_subtree(ob, {
				"preserve_names": ["Propeller", "RoosterTail"],
				"batch_prefix": "OutboardBatched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
			MeshBatcher.disable_shadows_recursive(ob)
		var bc: Node3D = _hull.get_node_or_null("BowCannonRig") as Node3D
		if bc != null:
			MeshBatcher.batch_subtree(bc, {
				"preserve_names": ["CannonMuzzleFlash"],
				"batch_prefix": "BowCannonBatched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
			MeshBatcher.disable_shadows_recursive(bc)
		var wc: Node3D = _hull.get_node_or_null("WaterCannonRig") as Node3D
		if wc != null:
			MeshBatcher.batch_subtree(wc, {
				"preserve_names": ["WaterJetBeam"],
				"batch_prefix": "WaterCannonBatched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
			MeshBatcher.disable_shadows_recursive(wc)

		# v0.4.3: Batch static hull trim, rivets, rails, eyes, bungees & grabs into 1 mesh per boat
		# while preserving every named v0.3.3 contract node & PBR main hull material.
		var powerup_rigs: Array[String] = ["HeavyRamProw", "WaterCannonRig", "OutboardMotorRig", "BowCannonRig", "EnergyDrinkTrail"]
		var main_hull_shadow: String = "LogOuterHull"
		match vessel_id:
			VesselRoster.RUBBER_DUCK:
				main_hull_shadow = "DuckBodyHull"
				var duck_preserve: Array[String] = ["DuckBodyHull", "DuckNeckHead", "DuckWingL", "DuckWingR", "DuckBill"]
				duck_preserve.append_array(powerup_rigs)
				MeshBatcher.batch_subtree(_hull, {
					"preserve_names": duck_preserve,
					"keep_empty_names": ["DuckEyeL", "DuckEyeR"],
					"batch_prefix": "DuckDetailsBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
			VesselRoster.KAYAK:
				main_hull_shadow = "KayakHull"
				var kayak_preserve: Array[String] = ["KayakHull", "KayakCoaming", "KayakSpraySkirt", "KayakSkegFin"]
				kayak_preserve.append_array(powerup_rigs)
				MeshBatcher.batch_subtree(_hull, {
					"preserve_names": kayak_preserve,
					"keep_empty_names": ["KayakDeckBungees", "KayakGrabBow", "KayakGrabStern"],
					"batch_prefix": "KayakDetailsBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
			_:
				main_hull_shadow = "LogOuterHull"
				var log_preserve: Array[String] = ["LogOuterHull", "LogInnerTrough", "LogIronBandBow", "LogIronBandStern"]
				log_preserve.append_array(powerup_rigs)
				MeshBatcher.batch_subtree(_hull, {
					"preserve_names": log_preserve,
					"keep_empty_names": ["LogBenchSeat", "LogGrabRailL", "LogGrabRailR", "LogBowMooringRing"],
					"batch_prefix": "LogDetailsBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
		# Only the primary hull casts a directional shadow on Medium/High; all trim/details have shadows OFF.
		MeshBatcher.disable_shadows_recursive(_hull)
		var primary_hull: GeometryInstance3D = _hull.get_node_or_null(main_hull_shadow) as GeometryInstance3D
		if primary_hull != null:
			primary_hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var ar: Node3D = get_node_or_null("AnchorRig") as Node3D
	if ar != null:
		var da: Node3D = ar.get_node_or_null("DroppedAnchor") as Node3D
		if da != null:
			MeshBatcher.batch_subtree(da, {
				"batch_prefix": "DroppedAnchorBatched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
		MeshBatcher.batch_subtree(ar, {
			"preserve_names": ["DroppedAnchor"],
			"batch_prefix": "AnchorRigBatched",
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})
		MeshBatcher.disable_shadows_recursive(ar)

	# v0.4.3: Batch pilot torso/PFD/legs and paddles/oars while preserving all v0.3.3 contract nodes.
	if _rider != null:
		var torso: Node3D = _rider.get_node_or_null("Torso") as Node3D
		if torso != null:
			var head: Node3D = torso.get_node_or_null("RacerHead") as Node3D
			if head != null:
				MeshBatcher.batch_subtree(head, {
					"preserve_names": ["HelmetShell", "WaterGoggles"],
					"batch_prefix": "RacerHeadBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				MeshBatcher.disable_shadows_recursive(head)
			for arm_n: String in ["ArmL", "ArmR"]:
				var arm: Node3D = torso.get_node_or_null(arm_n) as Node3D
				if arm != null:
					MeshBatcher.batch_subtree(arm, { "batch_prefix": arm_n + "Batched", "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF })
					MeshBatcher.disable_shadows_recursive(arm)
			if _paddle_rig != null:
				MeshBatcher.batch_subtree(_paddle_rig, {
					"batch_prefix": _paddle_rig.name + "Batched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				MeshBatcher.disable_shadows_recursive(_paddle_rig)
			MeshBatcher.batch_subtree(torso, {
				"preserve_names": ["RacerHead", "ArmL", "ArmR", "KayakPaddle", "CanoePaddle"],
				"keep_empty_names": ["PFDVest"],
				"batch_prefix": "TorsoBatched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
			})
		for oar_node: Node3D in [_oar_l, _oar_r]:
			if oar_node != null:
				MeshBatcher.batch_subtree(oar_node, {
					"keep_empty_names": ["OarBladeTip"],
					"batch_prefix": oar_node.name + "Batched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				MeshBatcher.disable_shadows_recursive(oar_node)
		MeshBatcher.batch_subtree(_rider, {
			"preserve_names": ["Torso", "DuckOarL", "DuckOarR"],
			"batch_prefix": "RiderLegsBatched",
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})
