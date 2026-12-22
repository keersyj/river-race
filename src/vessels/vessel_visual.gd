## Stylised procedural 3D craft + seated racer for the Sprint 0 starter vessels
## (Log Flume, Rubber Duck, Kayak). Workstream 3, src/vessels/. Visual only: never feeds
## back into the simulation, so it cannot affect determinism.
##
## Usage:
##   var v := VesselVisual.new(); v.setup("kayak"); add_child(v)
##   v.apply_state(state, river)            # every rendered frame (state may be interpolated)
##   v.apply_render_transform(pos, yaw, roll) # optional smoothed override
class_name VesselVisual
extends Node3D

const WARN_TILT_FRACTION: float = 0.65

var vessel_id: String = "log_flume"
var stats: VesselStats = null

var _hull: Node3D = null          # craft (rolls / pitches / flips)
var _rider: Node3D = null         # racer character
var _rider_seat: Transform3D = Transform3D.IDENTITY
var _flash_mats: Array[StandardMaterial3D] = []
var _spray: CPUParticles3D = null
var _splash: CPUParticles3D = null
var _particle_scale: float = 0.7

var _state: VesselState = null
var _river: RiverFlowField = null
var _time: float = 0.0
var _was_capsized: bool = false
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
	_build_particles()
	set_particle_scale(_particle_scale)

# ---------------------------------------------------------------------------------
# Per-frame update
# ---------------------------------------------------------------------------------

## Places and animates the craft from a (possibly interpolated) VesselState.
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
	global_position = Vector3(state.position.x, water, state.position.z)
	rotation = Vector3(0.0, state.yaw, 0.0)
	_animate(state, hop)

## Optional: override the rendered pose with a smoothed position / yaw / roll.
func apply_render_transform(pos: Vector3, yaw: float, roll: float) -> void:
	if _state == null:
		return
	global_position = Vector3(pos.x, _last_water_y, pos.z)
	rotation = Vector3(0.0, yaw, 0.0)
	var s: VesselState = _state.duplicate_state()
	s.roll = roll
	_animate(s, maxf(_state.position.y - _last_water_y, 0.0))

func _process(delta: float) -> void:
	_time += delta

func _animate(state: VesselState, hop: float) -> void:
	if _hull == null:
		return
	if state.capsized:
		if not _was_capsized:
			_capsize_side = 1.0 if state.roll >= 0.0 else -1.0
			if _splash != null:
				_splash.restart()
				_splash.emitting = true
		_was_capsized = true
		_animate_capsize(state)
		_set_spray(0.0)
		_set_flash(0.0)
		return
	_was_capsized = false

	# Normal racing pose: roll shows the wobble, pitch from hop / speed, bob on the water.
	var bob: float = sin(_time * 3.1 + float(state.peer_id)) * 0.03
	var pitch: float = clampf(state.velocity.y * 0.06, -0.25, 0.25) if hop > 0.0 else 0.0
	_hull.transform = Transform3D(Basis.from_euler(Vector3(pitch, 0.0, -state.roll)), Vector3(0.0, hop + bob, 0.0))
	_rider.transform = _hull.transform * _rider_seat
	# Rider leans into the tilt and counter-balances a little.
	_rider.rotate_object_local(Vector3.BACK, state.roll * 0.35)

	# Tilt telegraph: flash warning colour when close to capsizing.
	var tilt: float = VesselSimulation.tilt_fraction(state, stats)
	var warn: float = 0.0
	if tilt > WARN_TILT_FRACTION and state.invuln_timer <= 0.0:
		var k: float = clampf((tilt - WARN_TILT_FRACTION) / (1.0 - WARN_TILT_FRACTION), 0.0, 1.0)
		warn = k * (0.55 + 0.45 * sin(_time * 18.0))
	_set_flash(warn)

	var spd: float = VesselSimulation.horizontal_speed_of(state)
	_set_spray(0.0 if hop > 0.05 else clampf(spd / maxf(stats.top_speed, 1.0), 0.0, 1.3))

## Cheeky climb-back-on-board sequence over the recovery (driven by capsize_timer, so every
## client shows the same phase at the same tick).
func _animate_capsize(state: VesselState) -> void:
	var p: float = VesselSimulation.recovery_progress(state, stats)
	var side: float = _capsize_side
	var hull_roll: float = 0.0
	var hull_y: float = 0.0
	# Phase A 0.00-0.15: flip upside down.
	# Phase B 0.15-0.45: upside down, bobbing; racer splashes in beside it.
	# Phase C 0.45-0.65: boat rights itself.
	# Phase D 0.65-1.00: racer hauls themselves back on board.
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
		hull_roll = 0.0
		var t3: float = (p - 0.65) / 0.35
		hull_roll = sin(t3 * TAU * 1.5) * 0.12 * (1.0 - t3)  # rocking as the racer climbs in
	_hull.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -hull_roll)), Vector3(0.0, hull_y, 0.0))

	var seat: Transform3D = _rider_seat
	var in_water: Transform3D = Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)), Vector3(side * 1.5, -0.25, 0.3))
	var hang: Transform3D = Transform3D(Basis.from_euler(Vector3(-0.9, 0.0, -side * 0.3)), Vector3(side * 1.0, 0.05, 0.2))
	var rt: Transform3D
	if p < 0.12:
		var ta: float = _ease(p / 0.12)
		rt = _lerp_tf(seat, in_water, ta)
		rt.origin.y += sin(ta * PI) * 0.8  # comic tumble into the water
	elif p < 0.5:
		rt = in_water
		rt.origin.z = lerpf(0.3, 0.0, (p - 0.12) / 0.38)
		rt.origin.y += sin(_time * 6.0) * 0.05  # paddling about
	elif p < 0.7:
		rt = _lerp_tf(in_water, hang, _ease((p - 0.5) / 0.2))
	elif p < 0.95:
		var td: float = _ease((p - 0.7) / 0.25)
		rt = _lerp_tf(hang, seat, td)
		rt.origin.y += sin(td * PI) * 0.45  # haul up and over the side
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

## QualitySettings particle group callback (visual only).
func set_particle_scale(scale: float) -> void:
	_particle_scale = clampf(scale, 0.0, 1.0)
	if _spray != null:
		_spray.amount = maxi(1, int(round(48.0 * maxf(_particle_scale, 0.05))))
	if _splash != null:
		_splash.amount = maxi(1, int(round(24.0 * maxf(_particle_scale, 0.05))))

# ---------------------------------------------------------------------------------
# Procedural construction helpers
# ---------------------------------------------------------------------------------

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
	# Main log lying along Z (forward = -Z): cylinder axis Y -> rotate X by 90 degrees.
	_add(_hull, _cyl(0.75, 0.8, 4.2), wood, Vector3(0.0, 0.25, 0.0), Vector3(PI / 2.0, 0.0, 0.0), Vector3.ONE, true)
	# Hollowed inside.
	_add(_hull, _box(Vector3(0.95, 0.25, 3.2)), inner, Vector3(0.0, 0.86, 0.1))
	# Bow and stern caps.
	_add(_hull, _cyl(0.62, 0.75, 0.25), wood_dark, Vector3(0.0, 0.25, -2.15), Vector3(PI / 2.0, 0.0, 0.0))
	_add(_hull, _cyl(0.8, 0.7, 0.25), wood_dark, Vector3(0.0, 0.25, 2.15), Vector3(PI / 2.0, 0.0, 0.0))
	# Bright splash guards along both sides.
	_add(_hull, _box(Vector3(0.12, 0.35, 3.4)), guard, Vector3(-0.74, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_add(_hull, _box(Vector3(0.12, 0.35, 3.4)), guard2, Vector3(0.74, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, true)
	# Seat.
	_add(_hull, _box(Vector3(0.9, 0.12, 0.5)), wood_dark, Vector3(0.0, 0.95, 0.45))
	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.45))

func _build_rubber_duck() -> void:
	var yellow: StandardMaterial3D = _mat(Color(1.0, 0.85, 0.1), 0.35)
	var orange: StandardMaterial3D = _mat(Color(1.0, 0.5, 0.05), 0.4)
	var black: StandardMaterial3D = _mat(Color(0.05, 0.05, 0.05), 0.3)
	var white: StandardMaterial3D = _mat(Color(1.0, 1.0, 1.0), 0.3)
	_add(_hull, _sphere(1.0), yellow, Vector3(0.0, 0.35, 0.3), Vector3.ZERO, Vector3(1.25, 0.75, 1.6), true)
	# Tail curl.
	_add(_hull, _sphere(0.45), yellow, Vector3(0.0, 0.85, 1.75), Vector3(0.6, 0.0, 0.0), Vector3(0.8, 1.2, 0.6))
	# Head.
	_add(_hull, _sphere(0.7), yellow, Vector3(0.0, 1.15, -1.05), Vector3.ZERO, Vector3.ONE, true)
	# Beak.
	_add(_hull, _sphere(0.35), orange, Vector3(0.0, 1.0, -1.7), Vector3.ZERO, Vector3(1.3, 0.45, 1.0))
	# Eyes.
	for sx: float in [-1.0, 1.0]:
		_add(_hull, _sphere(0.16), white, Vector3(sx * 0.32, 1.38, -1.55))
		_add(_hull, _sphere(0.09), black, Vector3(sx * 0.34, 1.4, -1.67))
		# Wings.
		_add(_hull, _sphere(0.5), yellow, Vector3(sx * 1.15, 0.45, 0.35), Vector3(0.0, 0.0, sx * 0.3), Vector3(0.35, 0.8, 1.2))
	_rider_seat = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.35))

func _build_kayak() -> void:
	var hull_c: StandardMaterial3D = _mat(Color(0.1, 0.75, 0.7), 0.35)
	var deck: StandardMaterial3D = _mat(Color(0.95, 0.95, 0.9), 0.4)
	var trim: StandardMaterial3D = _mat(Color(0.95, 0.35, 0.1), 0.4)
	var shaft: StandardMaterial3D = _mat(Color(0.15, 0.15, 0.18), 0.5)
	# Sleek pointed hull: stretched sphere with cones at bow and stern.
	_add(_hull, _sphere(1.0), hull_c, Vector3(0.0, 0.15, 0.0), Vector3.ZERO, Vector3(0.55, 0.32, 1.7), true)
	_add(_hull, _cyl(0.0, 0.42, 1.1), hull_c, Vector3(0.0, 0.15, -2.0), Vector3(-PI / 2.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.6))
	_add(_hull, _cyl(0.0, 0.42, 1.0), hull_c, Vector3(0.0, 0.15, 1.95), Vector3(PI / 2.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.6))
	_add(_hull, _sphere(1.0), deck, Vector3(0.0, 0.3, 0.1), Vector3.ZERO, Vector3(0.45, 0.12, 1.3))
	_add(_hull, _cyl(0.3, 0.3, 0.08), trim, Vector3(0.0, 0.38, 0.25), Vector3.ZERO, Vector3(1.2, 1.0, 1.0))
	# Double-bladed paddle across the cockpit.
	_add(_hull, _cyl(0.035, 0.035, 2.4), shaft, Vector3(0.0, 0.95, -0.15), Vector3(0.0, 0.0, PI / 2.0 + 0.35))
	_add(_hull, _box(Vector3(0.45, 0.03, 0.18)), trim, Vector3(-1.12, 0.55, -0.15), Vector3(0.0, 0.0, 0.35))
	_add(_hull, _box(Vector3(0.45, 0.03, 0.18)), trim, Vector3(1.12, 1.35, -0.15), Vector3(0.0, 0.0, 0.35))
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
	# Body.
	_add(_rider, _cyl(0.26, 0.32, 0.7), vest, Vector3(0.0, 0.35, 0.0))
	# Legs stretched forward.
	for sx: float in [-1.0, 1.0]:
		_add(_rider, _cyl(0.1, 0.1, 0.7), dark, Vector3(sx * 0.14, 0.12, -0.4), Vector3(PI / 2.0, 0.0, 0.0))
		# Arms.
		_add(_rider, _cyl(0.07, 0.07, 0.6), skin, Vector3(sx * 0.34, 0.5, -0.2), Vector3(PI / 2.0 - 0.3, 0.0, 0.0))
	# Head + helmet.
	_add(_rider, _sphere(0.22), skin, Vector3(0.0, 0.88, 0.0))
	_add(_rider, _sphere(0.25), helmet, Vector3(0.0, 0.95, 0.02), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
	_rider.transform = _rider_seat

func _build_particles() -> void:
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
	var pm: SphereMesh = _sphere(0.08)
	var foam: StandardMaterial3D = _mat(Color(0.95, 0.98, 1.0, 0.85), 0.9)
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = foam
	_spray.mesh = pm
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.4
	add_child(_spray)

	_splash = CPUParticles3D.new()
	_splash.name = "CapsizeSplash"
	_splash.emitting = false
	_splash.one_shot = true
	_splash.explosiveness = 0.9
	_splash.amount = 24
	_splash.lifetime = 0.9
	_splash.local_coords = false
	_splash.direction = Vector3(0.0, 1.0, 0.0)
	_splash.spread = 60.0
	_splash.initial_velocity_min = 2.5
	_splash.initial_velocity_max = 4.5
	_splash.gravity = Vector3(0.0, -9.0, 0.0)
	_splash.position = Vector3(0.0, 0.1, 0.0)
	_splash.mesh = pm
	add_child(_splash)
