## Stylised procedural 3D craft + seated racer for Keersy River Race v0.2.0.
## Visual only: never feeds back into the simulation, so it cannot affect determinism.
##
## v0.2.0 additions:
##   - Animated paddling on ALL 3 vessels (Log Flume canoe paddle, Rubber Duck twin oars,
##     Kayak double-bladed figure-8 stroke) + racer torso lean/twist & paddle water splashes.
##   - Mid-air jump trick animations (360 Spin, Barrel Roll, Backflip).
##   - Glowing stat-boost auras (Speed Surge cyan, Turbo Carve green, Heavy Ram gold shield).
##   - Visible 3D trailing chain + dark iron anchor when anchored by a rival!
class_name VesselVisual
extends Node3D

const WARN_TILT_FRACTION: float = 0.65

var vessel_id: String = "log_flume"
var stats: VesselStats = null

var _hull: Node3D = null
var _rider: Node3D = null
var _head: Node3D = null               # Racer head + helmet (hidden only from its own Pilot POV camera)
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
var _ram_prow: Node3D = null            # v0.2.1 Heavy Ram: 3D spiked battering prow on the bow       # Trailing chain + dark iron anchor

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
	_build_particles()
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
		water = river.sample_at_tick(state.position, state.tick).water_height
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
		var boosting: bool = _state.landing_boost_timer > 0.0 			or (_state.active_boost_type == VesselState.ITEM_BOOST_SPEED and _state.active_boost_timer > 0.0) 			or (_state.stamina < 99.0 and not _state.exhausted and _state.speed > stats.top_speed * 0.95)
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

	# Trigger huge multi-layer water blast geyser when hit by a river mine
	if state.mine_hit_timer > _last_mine_timer + 0.3:
		trigger_splash(1.9)
	_last_mine_timer = state.mine_hit_timer

	# Update stat boost aura
	_update_boost_aura(state)

	# Update trailing iron anchor visual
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

	# v0.3.1 Landing splash burst (scales dramatically for 9-11 m waterfall plunges!)
	if hop > 0.25:
		_was_airborne = true
		_air_peak = maxf(_air_peak, hop)
	elif _was_airborne and hop <= 0.08:
		var land_k: float = clampf(0.65 + _air_peak * 0.20, 0.65, 2.1)
		trigger_splash(land_k)
		_was_airborne = false
		_air_peak = 0.0

	# v0.3.0 Underwater Dive transition splashes & depth offset
	if state.submerged != _was_submerged:
		trigger_splash(1.15)
	_was_submerged = state.submerged

	# Normal racing + underwater dive + mid-air trick pose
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

	# Animate paddling on all 3 vessels!
	_animate_paddling(state, hop)

	# Tilt telegraph: flash warning colour when close to capsizing (or red flash on mine hit)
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
					_torso.rotation = Vector3(-0.10 + c_wave * 0.16, 0.0, s_wave * 0.10)
				_:
					# Log Flume: strong forward lean & side pull
					_torso.rotation = Vector3(-0.14 + c_wave * 0.18, s_wave * 0.22, s_wave * 0.10)
		else:
			_torso.rotation = _torso.rotation.lerp(Vector3.ZERO, 0.2)

	if _arm_l != null and _arm_r != null:
		if active:
			match vessel_id:
				VesselRoster.RUBBER_DUCK:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.3 + s_wave * 0.45, 0.0, -0.25 + c_wave * 0.18)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.3 + s_wave * 0.45, 0.0, 0.25 - c_wave * 0.18)
				VesselRoster.KAYAK:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.25 + s_wave * 0.52, 0.0, 0.12)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.25 - s_wave * 0.52, 0.0, -0.12)
				_:
					_arm_l.rotation = Vector3(PI * 0.5 - 0.25 + c_wave * 0.45, 0.0, -0.1)
					_arm_r.rotation = Vector3(PI * 0.5 - 0.25 + c_wave * 0.45, 0.0, 0.1)
		else:
			_arm_l.rotation = Vector3(PI * 0.5 - 0.3, 0.0, 0.0)
			_arm_r.rotation = Vector3(PI * 0.5 - 0.3, 0.0, 0.0)

	# Vessel-specific paddle / oar rigs
	match vessel_id:
		VesselRoster.KAYAK:
			if _paddle_rig != null:
				if active:
					# Authentic alternating figure-8 kayak stroke!
					_paddle_rig.position = Vector3(s_wave * 0.22, 0.52 + absf(c_wave) * 0.08, -0.45 + c_wave * 0.18)
					_paddle_rig.rotation = Vector3(c_wave * 0.42, s_wave * 0.55, s_wave * 0.68)
				else:
					_paddle_rig.position = Vector3(0.0, 0.56, -0.42)
					_paddle_rig.rotation = Vector3(0.0, 0.0, 0.08)
		VesselRoster.RUBBER_DUCK:
			if _oar_l != null and _oar_r != null:
				if active:
					# Twin mini-oars dipping and sweeping rhythmically!
					_oar_l.rotation = Vector3(c_wave * 0.38, -0.25 - s_wave * 0.55, 0.45 + c_wave * 0.28)
					_oar_r.rotation = Vector3(c_wave * 0.38, 0.25 + s_wave * 0.55, -0.45 - c_wave * 0.28)
				else:
					_oar_l.rotation = Vector3(0.0, 0.2, 0.25)
					_oar_r.rotation = Vector3(0.0, -0.2, -0.25)
		_:
			# Log Flume chunky wooden canoe paddle alternating strong strokes
			if _paddle_rig != null:
				if active:
					var side: float = 1.0 if sin(_paddle_phase * 0.5) >= 0.0 else -1.0
					_paddle_rig.position = Vector3(side * 0.72, 0.46 - c_wave * 0.16, -0.35 + s_wave * 0.35)
					_paddle_rig.rotation = Vector3(0.35 + s_wave * 0.65, 0.0, side * -0.28)
				else:
					_paddle_rig.position = Vector3(0.55, 0.55, -0.38)
					_paddle_rig.rotation = Vector3(0.1, 0.0, -1.35)

	# Emit water droplets when the paddle blade dips into the water!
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
		VesselState.ITEM_BOOST_SPEED:
			col = Color(0.12, 0.88, 1.0, 0.8)
		VesselState.ITEM_BOOST_MANOEUVRE:
			col = Color(0.20, 0.96, 0.42, 0.8)
		VesselState.ITEM_BOOST_MASS:
			col = Color(1.0, 0.68, 0.08, 0.92)
	_boost_aura_mat.albedo_color = col
	_boost_aura_mat.emission = Color(col.r, col.g, col.b) * (1.2 + 0.4 * sin(_time * 12.0))
	var pulse: float = 1.0 + 0.08 * sin(_time * 10.0)
	_boost_aura.scale = Vector3(pulse, 1.0, pulse)

func _animate_capsize(state: VesselState) -> void:
	var p: float = VesselSimulation.recovery_progress(state, stats)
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

static func _mat(color: Color, rough: float = 0.6) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, flash: bool = false) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis.from_euler(rot).scaled(scl), pos)
	parent.add_child(mi)
	if flash and mat is StandardMaterial3D:
		_flash_mats.append(mat as StandardMaterial3D)
	return mi

static func _sphere(r: float) -> SphereMesh:
	var s: SphereMesh = SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s

static func _cyl(r_top: float, r_bottom: float, h: float) -> CylinderMesh:
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	return c

static func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b

func _build_log_flume() -> void:
	var wood: StandardMaterial3D = _mat(Color(0.55, 0.34, 0.17), 0.85)
	var wood_dark: StandardMaterial3D = _mat(Color(0.36, 0.21, 0.1), 0.9)
	var inner: StandardMaterial3D = _mat(Color(0.78, 0.58, 0.34), 0.8)
	var guard: StandardMaterial3D = _mat(Color(0.95, 0.25, 0.15), 0.4)
	var guard2: StandardMaterial3D = _mat(Color(0.15, 0.55, 0.95), 0.4)
	_add(_hull, _cyl(0.75, 0.8, 4.2), wood, Vector3(0.0, 0.25, 0.0), Vector3(PI / 2.0, 0.0, 0.0), Vector3.ONE, true)
	_add(_hull, _box(Vector3(0.95, 0.25, 3.2)), inner, Vector3(0.0, 0.86, 0.1))
	_add(_hull, _cyl(0.62, 0.75, 0.25), wood_dark, Vector3(0.0, 0.25, -2.15), Vector3(PI / 2.0, 0.0, 0.0))
	_add(_hull, _cyl(0.8, 0.7, 0.25), wood_dark, Vector3(0.0, 0.25, 2.15), Vector3(PI / 2.0, 0.0, 0.0))
	_add(_hull, _box(Vector3(0.12, 0.35, 3.4)), guard, Vector3(-0.74, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_add(_hull, _box(Vector3(0.12, 0.35, 3.4)), guard2, Vector3(0.74, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_add(_hull, _box(Vector3(0.9, 0.12, 0.5)), wood_dark, Vector3(0.0, 0.95, 0.45))
	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.45))

func _build_rubber_duck() -> void:
	var yellow: StandardMaterial3D = _mat(Color(1.0, 0.85, 0.1), 0.35)
	var orange: StandardMaterial3D = _mat(Color(1.0, 0.5, 0.05), 0.4)
	var black: StandardMaterial3D = _mat(Color(0.05, 0.05, 0.05), 0.3)
	var white: StandardMaterial3D = _mat(Color(1.0, 1.0, 1.0), 0.3)
	_add(_hull, _sphere(1.0), yellow, Vector3(0.0, 0.35, 0.3), Vector3.ZERO, Vector3(1.25, 0.75, 1.6), true)
	_add(_hull, _sphere(0.45), yellow, Vector3(0.0, 0.85, 1.75), Vector3(0.6, 0.0, 0.0), Vector3(0.8, 1.2, 0.6))
	_add(_hull, _sphere(0.7), yellow, Vector3(0.0, 1.15, -1.05), Vector3.ZERO, Vector3.ONE, true)
	_add(_hull, _sphere(0.35), orange, Vector3(0.0, 1.0, -1.7), Vector3.ZERO, Vector3(1.3, 0.45, 1.0))
	for sx: float in [-1.0, 1.0]:
		_add(_hull, _sphere(0.16), white, Vector3(sx * 0.32, 1.38, -1.55))
		_add(_hull, _sphere(0.09), black, Vector3(sx * 0.34, 1.4, -1.67))
		_add(_hull, _sphere(0.5), yellow, Vector3(sx * 1.15, 0.45, 0.35), Vector3(0.0, 0.0, sx * 0.3), Vector3(0.35, 0.8, 1.2))
	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.35))

func _build_kayak() -> void:
	var hull_c: StandardMaterial3D = _mat(Color(0.1, 0.75, 0.7), 0.35)
	var deck: StandardMaterial3D = _mat(Color(0.95, 0.95, 0.9), 0.4)
	var trim: StandardMaterial3D = _mat(Color(0.95, 0.35, 0.1), 0.4)
	_add(_hull, _sphere(1.0), hull_c, Vector3(0.0, 0.15, 0.0), Vector3.ZERO, Vector3(0.55, 0.32, 1.7), true)
	_add(_hull, _cyl(0.0, 0.42, 1.1), hull_c, Vector3(0.0, 0.15, -2.0), Vector3(-PI / 2.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.6))
	_add(_hull, _cyl(0.0, 0.42, 1.0), hull_c, Vector3(0.0, 0.15, 1.95), Vector3(PI / 2.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.6))
	_add(_hull, _sphere(1.0), deck, Vector3(0.0, 0.3, 0.1), Vector3.ZERO, Vector3(0.45, 0.12, 1.3))
	_add(_hull, _cyl(0.3, 0.3, 0.08), trim, Vector3(0.0, 0.38, 0.25), Vector3.ZERO, Vector3(1.2, 1.0, 1.0))
	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.38, 0.25))

func _build_racer() -> void:
	var skin: StandardMaterial3D = _mat(Color(0.98, 0.8, 0.65), 0.6)
	var vest_color: Color = Color(0.95, 0.3, 0.2)
	if vessel_id == VesselRoster.KAYAK:
		vest_color = Color(0.2, 0.4, 0.95)
	elif vessel_id == VesselRoster.RUBBER_DUCK:
		vest_color = Color(0.2, 0.8, 0.35)
	var vest: StandardMaterial3D = _mat(vest_color, 0.5)
	var helmet: StandardMaterial3D = _mat(Color(1.0, 0.9, 0.2), 0.3)
	var dark: StandardMaterial3D = _mat(Color(0.1, 0.1, 0.15), 0.7)

	# Legs stay planted on seat
	for sx: float in [-1.0, 1.0]:
		_add(_rider, _cyl(0.1, 0.1, 0.7), dark, Vector3(sx * 0.14, 0.12, -0.4), Vector3(PI / 2.0, 0.0, 0.0))

	# Articulated torso node (leans & twists while paddling!)
	_torso = Node3D.new()
	_torso.name = "Torso"
	_rider.add_child(_torso)
	_add(_torso, _cyl(0.26, 0.32, 0.7), vest, Vector3(0.0, 0.35, 0.0))
	_head = Node3D.new()
	_head.name = "RacerHead"
	_torso.add_child(_head)
	_add(_head, _sphere(0.22), skin, Vector3(0.0, 0.88, 0.0))
	_add(_head, _sphere(0.25), helmet, Vector3(0.0, 0.95, 0.02), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
	_apply_head_layer()

	# Articulated arms
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.32, 0.55, -0.05)
	_torso.add_child(_arm_l)
	_add(_arm_l, _cyl(0.07, 0.07, 0.58), skin, Vector3(0.0, -0.22, 0.0))

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.32, 0.55, -0.05)
	_torso.add_child(_arm_r)
	_add(_arm_r, _cyl(0.07, 0.07, 0.58), skin, Vector3(0.0, -0.22, 0.0))

	_rider.transform = _rider_seat

func _build_paddles() -> void:
	var wood_shaft: StandardMaterial3D = _mat(Color(0.68, 0.45, 0.22), 0.7)
	var carbon_shaft: StandardMaterial3D = _mat(Color(0.15, 0.16, 0.20), 0.45)
	var bright_orange: StandardMaterial3D = _mat(Color(1.0, 0.42, 0.08), 0.35)
	var bright_yellow: StandardMaterial3D = _mat(Color(1.0, 0.88, 0.15), 0.35)

	match vessel_id:
		VesselRoster.KAYAK:
			# Double-bladed kayak paddle attached to racer torso
			_paddle_rig = Node3D.new()
			_paddle_rig.name = "KayakPaddle"
			_paddle_rig.position = Vector3(0.0, 0.56, -0.42)
			_torso.add_child(_paddle_rig)
			_add(_paddle_rig, _cyl(0.032, 0.032, 2.55), carbon_shaft, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5))
			_add(_paddle_rig, _box(Vector3(0.48, 0.04, 0.20)), bright_orange, Vector3(-1.26, 0.0, 0.0))
			_add(_paddle_rig, _box(Vector3(0.48, 0.04, 0.20)), bright_orange, Vector3(1.26, 0.0, 0.0), Vector3(0.45, 0.0, 0.0))
		VesselRoster.RUBBER_DUCK:
			# Twin bright mini-paddles/oars on left & right sides of the duck!
			_oar_l = Node3D.new()
			_oar_l.name = "DuckOarL"
			_oar_l.position = Vector3(-0.92, 0.36, -0.15)
			_rider.add_child(_oar_l)
			_add(_oar_l, _cyl(0.035, 0.035, 1.35), wood_shaft, Vector3(-0.55, -0.15, 0.0), Vector3(0.0, 0.0, PI * 0.5 + 0.35))
			_add(_oar_l, _box(Vector3(0.42, 0.05, 0.22)), bright_orange, Vector3(-1.22, -0.38, 0.0), Vector3(0.0, 0.0, 0.35))

			_oar_r = Node3D.new()
			_oar_r.name = "DuckOarR"
			_oar_r.position = Vector3(0.92, 0.36, -0.15)
			_rider.add_child(_oar_r)
			_add(_oar_r, _cyl(0.035, 0.035, 1.35), wood_shaft, Vector3(0.55, -0.15, 0.0), Vector3(0.0, 0.0, -PI * 0.5 - 0.35))
			_add(_oar_r, _box(Vector3(0.42, 0.05, 0.22)), bright_orange, Vector3(1.22, -0.38, 0.0), Vector3(0.0, 0.0, -0.35))
		_:
			# Log Flume chunky wooden canoe paddle!
			_paddle_rig = Node3D.new()
			_paddle_rig.name = "CanoePaddle"
			_paddle_rig.position = Vector3(0.65, 0.50, -0.35)
			_torso.add_child(_paddle_rig)
			_add(_paddle_rig, _cyl(0.04, 0.04, 1.75), wood_shaft, Vector3(0.0, -0.25, 0.0))
			# T-grip at top
			_add(_paddle_rig, _cyl(0.035, 0.035, 0.22), bright_yellow, Vector3(0.0, 0.62, 0.0), Vector3(0.0, 0.0, PI * 0.5))
			# Wide chunky canoe blade at bottom
			_add(_paddle_rig, _box(Vector3(0.06, 0.58, 0.24)), bright_orange, Vector3(0.0, -1.18, 0.0))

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
	# v0.3.1 (Greg): Real 3D dropped iron ship's anchor + clearly visible interlocking 3D iron chain
	# stretching from the boat's stern down into the water + whitewater drag wake!
	_anchor_rig = Node3D.new()
	_anchor_rig.name = "AnchorRig"
	_anchor_rig.position = Vector3(0.0, 0.38, 1.55)
	_anchor_rig.visible = false
	add_child(_anchor_rig)

	var iron: StandardMaterial3D = _mat(Color(0.16, 0.18, 0.22), 0.35)
	iron.metallic = 0.85
	var iron_hi: StandardMaterial3D = _mat(Color(0.42, 0.46, 0.52), 0.28)
	iron_hi.metallic = 0.88
	var foam_mat: StandardMaterial3D = StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.78)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Stern mooring ring
	var stern_ring: MeshInstance3D = MeshInstance3D.new()
	var srt: TorusMesh = TorusMesh.new()
	srt.inner_radius = 0.09; srt.outer_radius = 0.17
	stern_ring.mesh = srt
	stern_ring.material_override = iron_hi
	stern_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_anchor_rig.add_child(stern_ring)

	# 11 distinct interlocking 3D iron chain links (alternating 90° rotation) descending from stern to dropped anchor
	var p_start: Vector3 = Vector3(0.0, 0.0, 0.08)
	var p_end: Vector3 = Vector3(0.0, -0.52, 2.55)
	var link_count: int = 11
	var link_tm: TorusMesh = TorusMesh.new()
	link_tm.inner_radius = 0.055; link_tm.outer_radius = 0.115
	link_tm.rings = 12; link_tm.ring_segments = 6
	for k: int in range(link_count):
		var frac: float = (float(k) + 0.5) / float(link_count)
		var pos_k: Vector3 = p_start.lerp(p_end, frac)
		# Slight natural catenary sag in the taut dragging chain
		pos_k.y -= sin(frac * PI) * 0.14
		var lnk: MeshInstance3D = MeshInstance3D.new()
		lnk.mesh = link_tm
		lnk.material_override = iron if (k % 2 == 0) else iron_hi
		lnk.position = pos_k
		lnk.scale = Vector3(0.95, 1.45, 0.95)
		lnk.rotation = Vector3(PI * 0.42, 0.0, 0.0 if (k % 2 == 0) else PI * 0.5)
		_anchor_rig.add_child(lnk)

	# Dropped 3D iron ship's anchor trailing half-submerged in the water at the end of the chain
	var anchor_body: Node3D = Node3D.new()
	anchor_body.name = "DroppedAnchor"
	anchor_body.position = p_end
	anchor_body.rotation = Vector3(0.58, 0.0, 0.0)
	_anchor_rig.add_child(anchor_body)

	# Top shackle ring
	var shackle: MeshInstance3D = MeshInstance3D.new()
	var sht: TorusMesh = TorusMesh.new()
	sht.inner_radius = 0.11; sht.outer_radius = 0.21
	shackle.mesh = sht
	shackle.material_override = iron_hi
	shackle.position = Vector3(0.0, 0.0, 0.0)
	anchor_body.add_child(shackle)

	# Vertical heavy metallic shank
	_add(anchor_body, _cyl(0.09, 0.12, 1.25), iron, Vector3(0.0, -0.68, 0.0))
	# Horizontal crossbar stock with rounded end caps
	_add(anchor_body, _cyl(0.075, 0.075, 0.96), iron_hi, Vector3(0.0, -0.24, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	_add(anchor_body, _sphere(0.11), iron_hi, Vector3(-0.50, -0.24, 0.0))
	_add(anchor_body, _sphere(0.11), iron_hi, Vector3(0.50, -0.24, 0.0))
	# Bottom crown boss
	_add(anchor_body, _sphere(0.16), iron, Vector3(0.0, -1.28, 0.0))

	# Curved twin flukes with sharp pointed tips!
	for side: float in [-1.0, 1.0]:
		# Lower arm curving outward & upward
		_add(anchor_body, _cyl(0.075, 0.095, 0.56), iron, Vector3(side * 0.25, -1.16, 0.0), Vector3(0.0, 0.0, side * 1.08))
		_add(anchor_body, _cyl(0.06, 0.08, 0.46), iron, Vector3(side * 0.56, -0.92, 0.0), Vector3(0.0, 0.0, side * 0.48))
		# Pointed spade fluke tip
		_add(anchor_body, _cyl(0.015, 0.14, 0.34), iron_hi, Vector3(side * 0.68, -0.68, 0.0), Vector3(0.0, 0.0, side * 0.24))

	# Churning whitewater drag-wake foam collar around the dragging anchor
	var drag_wake: MeshInstance3D = MeshInstance3D.new()
	var dwt: TorusMesh = TorusMesh.new()
	dwt.inner_radius = 0.28; dwt.outer_radius = 0.62
	drag_wake.mesh = dwt
	drag_wake.scale = Vector3(1.15, 0.15, 1.85)
	drag_wake.position = Vector3(0.0, -0.34, 2.65)
	drag_wake.material_override = foam_mat
	_anchor_rig.add_child(drag_wake)

func _build_particles() -> void:
	var pm: SphereMesh = _sphere(0.08)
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
# v0.2.1 Pilot POV: per-racer head render layer
# ------------------------------------------------------------------------------
## Render layer bit reserved for this racer's head (peer 1 -> layer 2, ... up to layer 20).
static func head_layer_mask_for_peer(peer_id: int) -> int:
	var bit: int = clampi(peer_id, 1, 19)
	return 1 << bit

## Puts this racer's head + helmet on its own render layer so only that racer's Pilot POV
## camera can cull it, while every other camera still sees the head.
func set_head_owner_peer(peer_id: int) -> void:
	_head_peer_id = peer_id
	_apply_head_layer()

func _apply_head_layer() -> void:
	if _head == null or _head_peer_id <= 0:
		return
	var mask: int = head_layer_mask_for_peer(_head_peer_id)
	for c: Node in _head.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers = mask

func get_head_node() -> Node3D:
	return _head

## Seat height (local y) used to place the Pilot POV eye point.
func get_rider_seat_height() -> float:
	return _rider_seat.origin.y

# ------------------------------------------------------------------------------
# v0.2.1 Heavy Ram: reinforced 3D battering ram / spiked prow on the bow
# ------------------------------------------------------------------------------
func _build_ram_prow() -> void:
	_ram_prow = Node3D.new()
	_ram_prow.name = "HeavyRamProw"
	_ram_prow.visible = false
	_hull.add_child(_ram_prow)
	var iron: StandardMaterial3D = _mat(Color(0.30, 0.32, 0.36), 0.35)
	iron.metallic = 0.85
	var brass: StandardMaterial3D = _mat(Color(0.95, 0.70, 0.18), 0.3)
	brass.metallic = 0.8
	brass.emission_enabled = true
	brass.emission = Color(0.9, 0.55, 0.1) * 0.35
	var bow_z: float = -2.3
	var base_y: float = 0.55
	if vessel_id == VesselRoster.RUBBER_DUCK:
		bow_z = -2.15
		base_y = 0.6
	elif vessel_id == VesselRoster.KAYAK:
		bow_z = -2.45
		base_y = 0.3
	# Reinforced iron collar wrapped around the bow
	_add(_ram_prow, _box(Vector3(1.25, 0.42, 0.55)), iron, Vector3(0.0, base_y, bow_z + 0.55))
	_add(_ram_prow, _box(Vector3(1.32, 0.10, 0.60)), brass, Vector3(0.0, base_y + 0.24, bow_z + 0.55))
	# Main battering spike pointing forward (-Z)
	_add(_ram_prow, _cyl(0.0, 0.26, 1.25), iron, Vector3(0.0, base_y, bow_z - 0.35), Vector3(-PI / 2.0, 0.0, 0.0))
	# Two side spikes angled outward
	for sx: float in [-1.0, 1.0]:
		_add(_ram_prow, _cyl(0.0, 0.15, 0.85), brass, Vector3(sx * 0.48, base_y + 0.02, bow_z - 0.05), Vector3(-PI / 2.0, sx * 0.45, 0.0))
	# Rivets
	for sx2: float in [-0.45, 0.0, 0.45]:
		_add(_ram_prow, _sphere(0.06), brass, Vector3(sx2, base_y + 0.05, bow_z + 0.26))

func is_ram_prow_visible() -> bool:
	return _ram_prow != null and _ram_prow.visible

func is_submerged_visual() -> bool:
	return _was_submerged
