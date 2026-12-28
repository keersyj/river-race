## Keersy River Race: procedural 3D Thames course scenery (Workstream 1, src/river/).
##
## Builds, from a ThamesRiverFlowField:
##   - the water ribbon (UV.y = metres along the river, UV.x = signed lateral -1..1,
##     COLOR.r = local current speed / base flow, COLOR.g = turbulence) with river_water.gdshader,
##   - sloped grassy embankments with stone Thames walls along both banks,
##   - London-style stone bridges with arches at the bridge narrows,
##   - colourful Section 1 / Section 2 timing arches (point-to-point, 3 timed sections),
##   - a checkered Finish banner.
## Visual only: nothing here feeds gameplay or determinism.
class_name ThamesRiverMesh
extends Node3D

const WATER_SHADER_PATH: String = "res://shaders/river_water.gdshader"

## Longitudinal spacing of mesh rows (m).
@export var row_spacing: float = 2.0
## Lateral subdivisions of the water ribbon.
@export var water_columns: int = 16
## How far past the start / finish the scenery extends (m).
@export var margin_m: float = 25.0

var flow_field: ThamesRiverFlowField = null
var water_material: ShaderMaterial = null

var water_instance: MeshInstance3D = null
var banks_instance: MeshInstance3D = null
var walls_instance: MeshInstance3D = null
var _buoy_nodes: Array[Node3D] = []
var _buoy_cores: Array[Node3D] = []
var _mine_nodes: Array[Node3D] = []

const BANK_SLOPE_WIDTH: float = 7.0
const BANK_TOP_HEIGHT: float = 2.2
const WALL_HEIGHT: float = 1.1
const WATER_EDGE_EXTEND: float = 1.0
## Vertex colours are 8-bit (0..1), so the speed ratio is stored divided by this
## (decoded in river_water.gdshader as COLOR.r * 2.0).
const SPEED_COLOR_SCALE: float = 2.5

## v0.3.8: set once build() has run, so a mesh built before add_child() is not rebuilt by _ready().
var _built: bool = false

func _ready() -> void:
	if get_child_count() == 0 and not _built:
		build(null)

## Builds (or rebuilds) the whole course. Pass null to create the default Thames field.
func build(field: ThamesRiverFlowField) -> void:
	_built = true
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	flow_field = field if field != null else ThamesRiverFlowField.new()
	_st_count_bank = 0
	_st_count_wall = 0
	_build_water()
	_build_banks_and_walls()
	_build_shallow_beds()
	_build_bridges()
	_build_thames_scenery()
	_build_section_arches()
	_build_finish()
	_build_jump_ramps()
	_build_powerup_buoys()
	_build_river_mines()
	_optimize_and_batch_v042()
	apply_quality_detail()

## Sets the material water_detail from the current QualitySettings preset (0 Low, 1 Medium, 2 High).
## If the integrator declares the global shader parameter "water_detail" and drives it via
## QualitySettings.apply_preset(), call set_water_detail() with that value, or switch the shader
## to read the global directly.
func apply_quality_detail() -> void:
	if water_material == null:
		return
	var detail: float = float(QualitySettings.current_preset)
	water_material.set_shader_parameter(&"water_detail", detail)

func set_water_detail(detail: float) -> void:
	if water_material != null:
		water_material.set_shader_parameter(&"water_detail", clampf(detail, 0.0, 2.0))

# ---------------------------------------------------------------------------------------------

func _rows() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var s: float = -margin_m
	var end: float = flow_field.get_length() + margin_m
	while s < end:
		out.append(s)
		s += row_spacing
	out.append(end)
	return out

func _frame(s: float) -> Array:
	var c: Vector3 = flow_field.point_at(s, 0.0)
	var t: Vector3 = flow_field.tangent_at_s(s)
	var right: Vector3 = Vector3.UP.cross(t).normalized()
	var hw: float = flow_field.half_width_at_s(s)
	return [c, t, right, hw]

static func _mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _add_mesh(mesh_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	add_child(mi)
	return mi

func _build_water() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: PackedFloat32Array = _rows()
	var cols: int = maxi(water_columns, 2)
	var base: float = ThamesRiverFlowField.BASE_FLOW
	for r: int in rows.size():
		var s: float = rows[r]
		var f: Array = _frame(s)
		var c: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		for j: int in cols + 1:
			var lat: float = lerpf(-1.0, 1.0, float(j) / float(cols))
			var ext: float = WATER_EDGE_EXTEND / hw
			var p: Vector3 = c + right * (lat * (hw + WATER_EDGE_EXTEND))
			var smp: RiverSample = flow_field.sample_at_near_s(c + right * (lat * hw), s)
			p.y = smp.water_height - 0.02
			st.set_uv(Vector2(lat * (1.0 + ext), s))
			var fwd_spd: float = maxf(smp.flow_velocity.dot(smp.tangent), 0.0)
			st.set_color(Color(clampf(fwd_spd / base / 2.5, 0.0, 1.0), smp.turbulence, smp.shallow_factor, 1.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	var stride: int = cols + 1
	for r: int in rows.size() - 1:
		for j: int in cols:
			var a: int = r * stride + j
			var b: int = a + 1
			var cc: int = a + stride
			var d: int = cc + 1
			st.add_index(a)
			st.add_index(cc)
			st.add_index(b)
			st.add_index(b)
			st.add_index(cc)
			st.add_index(d)
	var mesh: ArrayMesh = st.commit()
	water_material = ShaderMaterial.new()
	var shader: Shader = load(WATER_SHADER_PATH) as Shader
	if shader != null:
		water_material.shader = shader
	mesh.surface_set_material(0, water_material)
	water_instance = _add_mesh("Water", mesh, null)

func _build_banks_and_walls() -> void:
	var rows: PackedFloat32Array = _rows()
	var bank_st: SurfaceTool = SurfaceTool.new()
	bank_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_st: SurfaceTool = SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cross-section offsets from the bank edge (outward, height):
	# wall: inner face from water up, top, outer face down to bank.
	for side: float in [-1.0, 1.0]:
		var bank_verts_before: int = _st_count_bank
		var wall_verts_before: int = _st_count_wall
		var bank_profile: Array[Vector2] = [
			Vector2(0.6, WALL_HEIGHT - 0.2),
			Vector2(1.2, BANK_TOP_HEIGHT),
			Vector2(BANK_SLOPE_WIDTH, BANK_TOP_HEIGHT + 0.6),
			Vector2(BANK_SLOPE_WIDTH + 14.0, BANK_TOP_HEIGHT + 0.9),
		]
		var wall_profile: Array[Vector2] = [
			Vector2(-0.3, -0.8),
			Vector2(-0.3, WALL_HEIGHT),
			Vector2(0.6, WALL_HEIGHT),
			Vector2(0.6, WALL_HEIGHT - 0.25),
		]
		for r: int in rows.size():
			var s: float = rows[r]
			var f: Array = _frame(s)
			var c: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			for k: int in bank_profile.size():
				var off: Vector2 = bank_profile[k]
				var p: Vector3 = c + right * (side * (hw + off.x))
				p.y = off.y
				bank_st.set_uv(Vector2(off.x * 0.1, s * 0.1))
				bank_st.add_vertex(p)
			for k: int in wall_profile.size():
				var off2: Vector2 = wall_profile[k]
				var p2: Vector3 = c + right * (side * (hw + off2.x))
				p2.y = off2.y
				wall_st.set_uv(Vector2(off2.x, s * 0.25))
				wall_st.add_vertex(p2)
		_strip_indices(bank_st, bank_verts_before, rows.size(), bank_profile.size(), side > 0.0)
		_strip_indices(wall_st, wall_verts_before, rows.size(), wall_profile.size(), side > 0.0)
		_st_count_bank += rows.size() * bank_profile.size()
		_st_count_wall += rows.size() * wall_profile.size()
	bank_st.generate_normals()
	wall_st.generate_normals()
	banks_instance = _add_mesh("Embankments", bank_st.commit(), _mat(Color(0.36, 0.64, 0.26)))
	walls_instance = _add_mesh("ThamesWalls", wall_st.commit(), _mat(Color(0.66, 0.63, 0.56), 0.9))

var _st_count_bank: int = 0
var _st_count_wall: int = 0

func _strip_indices(st: SurfaceTool, base: int, row_count: int, prof: int, flip: bool) -> void:
	for r: int in row_count - 1:
		for k: int in prof - 1:
			var a: int = base + r * prof + k
			var b: int = a + 1
			var c: int = a + prof
			var d: int = c + 1
			if flip:
				st.add_index(a)
				st.add_index(b)
				st.add_index(c)
				st.add_index(b)
				st.add_index(d)
				st.add_index(c)
			else:
				st.add_index(a)
				st.add_index(c)
				st.add_index(b)
				st.add_index(b)
				st.add_index(c)
				st.add_index(d)

func _place(node: Node3D, s: float, lat_m: float, y: float) -> void:
	var c: Vector3 = flow_field.point_at(s, 0.0)
	var t: Vector3 = flow_field.tangent_at_s(s)
	var right: Vector3 = Vector3.UP.cross(t).normalized()
	node.position = c + right * lat_m + Vector3(0.0, y, 0.0)
	# Local -Z faces downstream.
	node.rotation = Vector3(0.0, atan2(-t.x, -t.z), 0.0)

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 10
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _beam(parent: Node3D, p0: Vector3, p1: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var d: Vector3 = p1 - p0
	var len_m: float = d.length()
	if len_m < 0.02:
		return null
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = len_m
	cm.radial_segments = 8
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	var y_ax: Vector3 = d / len_m
	var x_ax: Vector3 = Vector3.UP.cross(y_ax)
	if x_ax.length() < 0.01:
		x_ax = Vector3.RIGHT
	x_ax = x_ax.normalized()
	var z_ax: Vector3 = x_ax.cross(y_ax).normalized()
	mi.transform = Transform3D(Basis(x_ax, y_ax, z_ax), (p0 + p1) * 0.5)
	parent.add_child(mi)
	return mi

func _build_shallow_beds() -> void:
	var zones: Array[Dictionary] = flow_field.get_shallow_zones()
	if zones.is_empty():
		return
	var bed_st: SurfaceTool = SurfaceTool.new()
	bed_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_base: int = 0
	var pebble_xforms: Array[Transform3D] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 32011

	for z: Dictionary in zones:
		var s0: float = float(z["s_start"])
		var s1: float = float(z["s_end"])
		var side: float = float(z["side"])
		var lat_in: float = float(z["lat_inner"])
		var steps_s: int = maxi(int(round((s1 - s0) / 4.0)), 6)
		var cols: int = 6
		for r: int in range(steps_s + 1):
			var u: float = float(r) / float(steps_s)
			var s: float = lerpf(s0, s1, u)
			var f: Array = _frame(s)
			var c: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			var end_dip: float = 1.0 - minf(clampf(u / 0.14, 0.0, 1.0), clampf((1.0 - u) / 0.14, 0.0, 1.0))
			for j: int in range(cols + 1):
				var v: float = float(j) / float(cols)
				var lat: float = lerpf(lat_in - 0.05, 1.01, v) * side
				var p: Vector3 = c + right * (lat * hw)
				# Shallowest (~0.20 m below water) near bank, sloping smoothly down into deep channel (-0.75 m)
				var depth_y: float = lerpf(-0.68, -0.20, smoothstep(0.0, 1.0, v)) - end_dip * 0.45
				p.y = depth_y
				bed_st.set_uv(Vector2(v * 3.0, (s - s0) * 0.15))
				bed_st.add_vertex(p)
		var stride: int = cols + 1
		for r: int in range(steps_s):
			for j: int in range(cols):
				var a: int = v_base + r * stride + j
				var b: int = a + 1
				var cc: int = a + stride
				var d: int = cc + 1
				if side > 0.0:
					bed_st.add_index(a); bed_st.add_index(cc); bed_st.add_index(b)
					bed_st.add_index(b); bed_st.add_index(cc); bed_st.add_index(d)
				else:
					bed_st.add_index(a); bed_st.add_index(b); bed_st.add_index(cc)
					bed_st.add_index(b); bed_st.add_index(d); bed_st.add_index(cc)
		v_base += (steps_s + 1) * stride

		# Scatter smooth river pebbles & gravel stones across the visible sandbar
		for _p: int in range(42):
			var ps: float = rng.randf_range(s0 + 5.0, s1 - 5.0)
			var pv: float = rng.randf_range(0.22, 0.94)
			var plat: float = lerpf(lat_in, 0.96, pv) * side
			var pf: Array = _frame(ps)
			var ppos: Vector3 = pf[0] + pf[2] * (plat * float(pf[3]))
			ppos.y = lerpf(-0.52, -0.18, pv)
			var sc: Vector3 = Vector3(rng.randf_range(0.28, 0.85), rng.randf_range(0.10, 0.22), rng.randf_range(0.25, 0.72))
			var b_x: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc)
			pebble_xforms.append(Transform3D(b_x, ppos))

	bed_st.generate_normals()
	var sand_mat: StandardMaterial3D = _mat(Color(0.76, 0.67, 0.48), 0.95)
	_add_mesh("ShallowSandbars", bed_st.commit(), sand_mat)

	if not pebble_xforms.is_empty():
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.5
		sm.height = 0.6
		sm.radial_segments = 8
		sm.rings = 4
		mm.mesh = sm
		mm.instance_count = pebble_xforms.size()
		for i: int in range(pebble_xforms.size()):
			mm.set_instance_transform(i, pebble_xforms[i])
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "ShallowPebbles"
		mmi.multimesh = mm
		mmi.material_override = _mat(Color(0.54, 0.49, 0.40), 0.92)
		add_child(mmi)

func _build_bridges() -> void:
	var positions: PackedFloat32Array = flow_field.get_bridge_positions_s()
	if positions.size() >= 1:
		_build_barnes_railway_bridge("Bridge1", positions[0])
	if positions.size() >= 2:
		_build_hammersmith_bridge("Bridge2", positions[1])

## v0.3.10: Barnes Railway Bridge rebuilt to match Greg's photo of the real bridge:
##   - three spans over the Thames between two chunky square Victorian brick/stone river piers
##     (pier centres stay at +/-0.44 * half-width, matching get_bridge_piers() colliders 1:1),
##   - above the deck: three pale cream bowstring truss arches on EACH side of the railway deck
##     (upstream + downstream rows), with charcoal top chords, vertical web posts and diagonal lattice,
##   - a flat cream horizontal side-girder fascia across all three spans, tracks on top,
##     and a subtle pedestrian walkway side rail on the downstream face,
##   - below the deck: three pale cream cast-iron arch ribs on each face, with open vertical
##     spandrel ribs between the arch ring and the deck underside,
##   - brick abutments on both banks continuing inland as the brick approach viaduct.
## All repeated geometry is batched into one ArrayMesh per material (a handful of MeshInstance3Ds),
## so the Thames build stays fast.
class BarnesBatch:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
		var base: int = verts.size()
		verts.append(a)
		verts.append(b)
		verts.append(c)
		verts.append(d)
		for _k: int in range(4):
			norms.append(n)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 3)

	## Oriented box: local axes (ax, ay, az) must be orthonormal & right-handed.
	func obox(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, size: Vector3) -> void:
		var hx: Vector3 = ax * size.x * 0.5
		var hy: Vector3 = ay * size.y * 0.5
		var hz: Vector3 = az * size.z * 0.5
		quad(c + hx - hy - hz, c + hx + hy - hz, c + hx + hy + hz, c + hx - hy + hz, ax)
		quad(c - hx - hy + hz, c - hx + hy + hz, c - hx + hy - hz, c - hx - hy - hz, -ax)
		quad(c - hx + hy - hz, c - hx + hy + hz, c + hx + hy + hz, c + hx + hy - hz, ay)
		quad(c - hx - hy + hz, c - hx - hy - hz, c + hx - hy - hz, c + hx - hy + hz, -ay)
		quad(c - hx - hy + hz, c + hx - hy + hz, c + hx + hy + hz, c - hx + hy + hz, az)
		quad(c + hx - hy - hz, c - hx - hy - hz, c - hx + hy - hz, c + hx + hy - hz, -az)

	func box(size: Vector3, pos: Vector3) -> void:
		obox(pos, Vector3.RIGHT, Vector3.UP, Vector3.BACK, size)

	## Rectangular beam from p0 to p1 lying in a vertical plane whose horizontal normal is n_z.
	func beam(p0: Vector3, p1: Vector3, thick_z: float, width: float, n_z: Vector3) -> void:
		var d: Vector3 = p1 - p0
		var len_m: float = d.length()
		if len_m < 0.02:
			return
		var ay: Vector3 = d / len_m
		var az: Vector3 = n_z
		var ax: Vector3 = ay.cross(az).normalized()
		obox((p0 + p1) * 0.5, ax, ay, az, Vector3(width, len_m, thick_z))

	## Box rotated 45 degrees about Y (pointed cutwaters).
	func diamond(size: Vector3, pos: Vector3) -> void:
		var s: float = sqrt(0.5)
		obox(pos, Vector3(s, 0.0, -s), Vector3.UP, Vector3(s, 0.0, s), size)

	func commit() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = idx
		var am: ArrayMesh = ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am

func _barnes_commit(parent: Node3D, mesh_name: String, batch: BarnesBatch, mat: Material) -> void:
	if batch.verts.is_empty():
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = batch.commit()
	mi.material_override = mat
	parent.add_child(mi)

func _build_barnes_railway_bridge(node_name: String, bs: float) -> void:
	var bridge: Node3D = Node3D.new()
	bridge.name = node_name
	add_child(bridge)
	_place(bridge, bs, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(bs)
	var total_span: float = (hw + BANK_SLOPE_WIDTH + 8.0) * 2.0
	var deck_y: float = 8.2
	var deck_depth: float = 10.5

	var cream: StandardMaterial3D = _mat(Color(0.91, 0.88, 0.79), 0.62)
	var cream_shade: StandardMaterial3D = _mat(Color(0.82, 0.79, 0.70), 0.70)
	var charcoal: StandardMaterial3D = _mat(Color(0.17, 0.18, 0.19), 0.55)
	charcoal.metallic = 0.35
	var brick: StandardMaterial3D = _mat(Color(0.40, 0.27, 0.21), 0.92)
	var brick_dark: StandardMaterial3D = _mat(Color(0.27, 0.21, 0.18), 0.95)
	var quoin: StandardMaterial3D = _mat(Color(0.84, 0.80, 0.70), 0.85)
	var track_bed: StandardMaterial3D = _mat(Color(0.30, 0.29, 0.27), 0.92)
	var rail_steel: StandardMaterial3D = _mat(Color(0.66, 0.70, 0.74), 0.30)
	rail_steel.metallic = 0.82

	var b_cream: BarnesBatch = BarnesBatch.new()
	var b_shade: BarnesBatch = BarnesBatch.new()
	var b_dark: BarnesBatch = BarnesBatch.new()
	var b_brick: BarnesBatch = BarnesBatch.new()
	var b_base: BarnesBatch = BarnesBatch.new()
	var b_quoin: BarnesBatch = BarnesBatch.new()
	var b_bed: BarnesBatch = BarnesBatch.new()
	var b_rail: BarnesBatch = BarnesBatch.new()

	# ---- Deck: ballast bed, twin tracks, flat cream side-girder fascia on both faces ----
	var fascia_half: float = deck_depth * 0.5
	b_bed.box(Vector3(total_span, 0.8, deck_depth - 0.6), Vector3(0.0, deck_y - 0.05, 0.0))
	for rz: float in [-2.6, -1.2, 1.2, 2.6]:
		b_rail.box(Vector3(total_span, 0.16, 0.16), Vector3(0.0, deck_y + 0.43, rz))
	var fascia_bottom: float = deck_y - 1.05
	var fascia_top: float = deck_y + 0.55
	for fz: float in [-1.0, 1.0]:
		var zc: float = fz * (fascia_half + 0.12)
		b_cream.box(Vector3(total_span, fascia_top - fascia_bottom, 0.34), Vector3(0.0, (fascia_top + fascia_bottom) * 0.5, zc))
		# Subtle horizontal string-course lines on the fascia
		b_shade.box(Vector3(total_span, 0.10, 0.40), Vector3(0.0, fascia_top - 0.12, zc))
		b_shade.box(Vector3(total_span, 0.10, 0.40), Vector3(0.0, fascia_bottom + 0.12, zc))
	# Deck underside soffit
	b_shade.box(Vector3(total_span, 0.18, deck_depth), Vector3(0.0, fascia_bottom - 0.05, 0.0))

	# ---- Brick & stone shore abutments + brick approach viaduct inland on BOTH banks ----
	for side: float in [-1.0, 1.0]:
		var ax: float = side * (hw + BANK_SLOPE_WIDTH + 2.5)
		b_brick.box(Vector3(7.5, deck_y + 1.0, deck_depth + 3.2), Vector3(ax, (deck_y + 1.0) * 0.5 - 0.6, 0.0))
		b_quoin.box(Vector3(8.2, 0.7, deck_depth + 3.8), Vector3(ax, deck_y - 0.1, 0.0))
		for cz: float in [-1.0, 1.0]:
			for cx_off: float in [-3.5, 3.5]:
				b_quoin.box(Vector3(0.7, deck_y - 0.3, 0.7), Vector3(ax + cx_off, (deck_y - 0.3) * 0.5 - 0.4, cz * (fascia_half + 1.75)))
		var app_len: float = 78.0
		var app_cx: float = side * (hw + BANK_SLOPE_WIDTH + 6.0 + app_len * 0.5)
		b_brick.box(Vector3(app_len, deck_y + 1.2, deck_depth + 1.6), Vector3(app_cx, (deck_y + 1.2) * 0.5 - 0.8, 0.0))
		b_quoin.box(Vector3(app_len, 0.55, deck_depth + 2.2), Vector3(app_cx, deck_y + 0.12, 0.0))
		for pz_v: float in [-deck_depth * 0.5 - 0.5, deck_depth * 0.5 + 0.5]:
			b_brick.box(Vector3(app_len, 1.25, 0.55), Vector3(app_cx, deck_y + 0.95, pz_v))
		for r_z: float in [-2.6, -1.2, 1.2, 2.6]:
			b_dark.box(Vector3(app_len, 0.14, 0.16), Vector3(app_cx, deck_y + 0.44, r_z))

	# ---- Two chunky square Victorian brick/stone river piers (colliders unchanged) ----
	var pier_xs: Array[float] = [-hw * 0.44, hw * 0.44]
	var pier_half_x: float = 1.6
	var pier_half_z: float = (deck_depth + 3.4) * 0.5
	for px: float in pier_xs:
		# Dark weathered brick/stone body from the water up to the deck
		b_brick.box(Vector3(pier_half_x * 2.0, deck_y + 0.4, pier_half_z * 2.0 - 0.6), Vector3(px, (deck_y + 0.4) * 0.5 - 1.0, 0.0))
		# Dark waterline cutwater base (slightly wider plinth)
		b_base.box(Vector3(pier_half_x * 2.0 + 0.5, 2.3, pier_half_z * 2.0), Vector3(px, 0.35, 0.0))
		for cz: float in [-1.0, 1.0]:
			b_base.diamond(Vector3(2.3, 2.4, 2.3), Vector3(px, 0.4, cz * (pier_half_z + 0.25)))
		# Cream stone corner quoins / pilasters on the four corners
		for qx: float in [-1.0, 1.0]:
			for qz: float in [-1.0, 1.0]:
				b_quoin.box(Vector3(0.62, deck_y - 1.9, 0.62), Vector3(px + qx * (pier_half_x - 0.12), 1.5 + (deck_y - 1.9) * 0.5, qz * (pier_half_z - 0.42)))
		# Cream stone pilaster strips on the upstream & downstream pier faces
		for qz2: float in [-1.0, 1.0]:
			for qx2: float in [-1.0, 1.0]:
				b_quoin.box(Vector3(0.55, deck_y - 2.0, 0.22), Vector3(px + qx2 * (pier_half_x - 0.32), 1.5 + (deck_y - 2.0) * 0.5, qz2 * (pier_half_z - 0.2)))
		# Stepped stone cap / cornice at deck level
		b_quoin.box(Vector3(pier_half_x * 2.0 + 0.55, 0.42, pier_half_z * 2.0 + 0.1), Vector3(px, deck_y - 0.62, 0.0))
		b_quoin.box(Vector3(pier_half_x * 2.0 + 0.95, 0.40, pier_half_z * 2.0 + 0.5), Vector3(px, deck_y - 0.22, 0.0))
		# Cream pilaster posts rising above the deck at the pier, on both faces (between bowstring spans)
		for pz2: float in [-1.0, 1.0]:
			b_cream.box(Vector3(1.5, 2.6, 0.62), Vector3(px, fascia_top + 1.3, pz2 * (fascia_half + 0.45)))
			b_quoin.box(Vector3(1.8, 0.26, 0.82), Vector3(px, fascia_top + 2.7, pz2 * (fascia_half + 0.45)))

	# Span ends: outer spans spring from the abutments, inner ends from the pier faces.
	var span_edges: Array[float] = [-(hw + 1.0), pier_xs[0] - pier_half_x, pier_xs[0] + pier_half_x, pier_xs[1] - pier_half_x, pier_xs[1] + pier_half_x, hw + 1.0]
	var faces: Array[float] = [-1.0, 1.0]

	# ---- ABOVE the deck: three bowstring truss arches per side (two parallel rows) ----
	var bow_base_y: float = fascia_top + 0.05
	var bow_rise: float = 4.6
	var bow_z: float = fascia_half + 0.34
	for fz: float in faces:
		var nz: Vector3 = Vector3(0.0, 0.0, fz)
		var zc2: float = fz * bow_z
		for sp_idx: int in range(3):
			var x0: float = span_edges[sp_idx * 2]
			var x1: float = span_edges[sp_idx * 2 + 1]
			var panels: int = 8 if sp_idx != 1 else 10
			var segs: int = panels * 2
			# Curved charcoal top chord
			for k: int in range(segs):
				var u0: float = float(k) / float(segs)
				var u1: float = float(k + 1) / float(segs)
				var p0: Vector3 = Vector3(lerpf(x0, x1, u0), bow_base_y + bow_rise * sin(u0 * PI), zc2)
				var p1: Vector3 = Vector3(lerpf(x0, x1, u1), bow_base_y + bow_rise * sin(u1 * PI), zc2)
				b_dark.beam(p0, p1, 0.42, 0.40, nz)
			# Cream bottom tie chord along the deck edge
			b_cream.box(Vector3(x1 - x0, 0.30, 0.40), Vector3((x0 + x1) * 0.5, bow_base_y + 0.1, zc2))
			# Vertical web posts + diagonal lattice bracing (alternating diagonals per panel)
			for j: int in range(panels + 1):
				var uj: float = float(j) / float(panels)
				var xj: float = lerpf(x0, x1, uj)
				var ytop: float = bow_base_y + bow_rise * sin(uj * PI)
				if j > 0 and j < panels:
					b_dark.beam(Vector3(xj, bow_base_y + 0.2, zc2), Vector3(xj, ytop, zc2), 0.30, 0.22, nz)
			for j2: int in range(panels):
				var ua: float = float(j2) / float(panels)
				var ub: float = float(j2 + 1) / float(panels)
				var xa: float = lerpf(x0, x1, ua)
				var xb: float = lerpf(x0, x1, ub)
				var ya: float = bow_base_y + bow_rise * sin(ua * PI)
				var yb: float = bow_base_y + bow_rise * sin(ub * PI)
				# Alternate diagonal direction, leaning toward the crown like the real lattice
				if j2 < panels / 2:
					b_dark.beam(Vector3(xa, bow_base_y + 0.2, zc2), Vector3(xb, yb, zc2), 0.28, 0.20, nz)
				else:
					b_dark.beam(Vector3(xa, ya, zc2), Vector3(xb, bow_base_y + 0.2, zc2), 0.28, 0.20, nz)
			# End bearing blocks where the bowstring lands
			for xe: float in [x0, x1]:
				b_cream.box(Vector3(0.7, 0.7, 0.55), Vector3(xe, bow_base_y + 0.2, zc2))

	# ---- BELOW the deck: three pale cream cast-iron arch ribs per face + open vertical spandrels ----
	var low_spring_y: float = 3.3
	var low_crown_y: float = fascia_bottom - 0.45
	for fz2: float in faces:
		var nz2: Vector3 = Vector3(0.0, 0.0, fz2)
		var zl: float = fz2 * (fascia_half - 0.05)
		for sp2: int in range(3):
			var lx0: float = span_edges[sp2 * 2]
			var lx1: float = span_edges[sp2 * 2 + 1]
			var lsegs: int = 18
			for k2: int in range(lsegs):
				var v0: float = float(k2) / float(lsegs)
				var v1: float = float(k2 + 1) / float(lsegs)
				var q0: Vector3 = Vector3(lerpf(lx0, lx1, v0), low_spring_y + (low_crown_y - low_spring_y) * sin(v0 * PI), zl)
				var q1: Vector3 = Vector3(lerpf(lx0, lx1, v1), low_spring_y + (low_crown_y - low_spring_y) * sin(v1 * PI), zl)
				b_cream.beam(q0, q1, 0.5, 0.72, nz2)
			# Open vertical spandrel ribs between the arch ring and the deck underside
			var n_rib: int = 13 if sp2 != 1 else 16
			for r: int in range(1, n_rib):
				var ur: float = float(r) / float(n_rib)
				var xr: float = lerpf(lx0, lx1, ur)
				var yr: float = low_spring_y + (low_crown_y - low_spring_y) * sin(ur * PI) + 0.2
				if fascia_bottom - 0.1 - yr > 0.15:
					b_cream.box(Vector3(0.20, fascia_bottom - 0.1 - yr, 0.34), Vector3(xr, (fascia_bottom - 0.1 + yr) * 0.5, zl))
	# Dark cast-iron soffit plate between the two face ribs (underside of the deck)
	b_base.box(Vector3(2.0 * (hw + 1.0), 0.12, deck_depth - 0.9), Vector3(0.0, fascia_bottom - 0.16, 0.0))

	# ---- Subtle pedestrian walkway side rail (downstream face, outside the bowstring row) ----
	var walk_z: float = -(bow_z + 0.9)
	var walk_len: float = 2.0 * (hw + BANK_SLOPE_WIDTH + 2.5)
	b_shade.box(Vector3(walk_len, 0.2, 1.3), Vector3(0.0, fascia_bottom - 0.55, walk_z))
	b_dark.box(Vector3(walk_len, 0.09, 0.09), Vector3(0.0, fascia_bottom + 0.12, walk_z - 0.58))
	var n_posts: int = 28
	for pi: int in range(n_posts + 1):
		var pxp: float = lerpf(-walk_len * 0.5, walk_len * 0.5, float(pi) / float(n_posts))
		b_dark.box(Vector3(0.08, 0.62, 0.08), Vector3(pxp, fascia_bottom - 0.22, walk_z - 0.58))

	var upper: Node3D = Node3D.new()
	upper.name = "BarnesUpperBowstrings"
	bridge.add_child(upper)
	var lower: Node3D = Node3D.new()
	lower.name = "BarnesLowerCastIronArches"
	bridge.add_child(lower)
	_barnes_commit(bridge, "BarnesCreamIronwork", b_cream, cream)
	_barnes_commit(bridge, "BarnesCreamSoffit", b_shade, cream_shade)
	_barnes_commit(bridge, "BarnesCharcoalTruss", b_dark, charcoal)
	_barnes_commit(bridge, "BarnesBrickwork", b_brick, brick)
	_barnes_commit(bridge, "BarnesWaterlineBases", b_base, brick_dark)
	_barnes_commit(bridge, "BarnesStoneQuoins", b_quoin, quoin)
	_barnes_commit(bridge, "BarnesDeckBallast", b_bed, track_bed)
	_barnes_commit(bridge, "BarnesRails", b_rail, rail_steel)
	bridge.set_meta("barnes_upper_bowstring_spans_per_row", 3)
	bridge.set_meta("barnes_bowstring_rows", 2)
	bridge.set_meta("barnes_lower_arch_spans_per_face", 3)
	bridge.set_meta("barnes_river_piers", 2)
	bridge.set_meta("barnes_pier_x", pier_xs)

## Bridge2 (Section 3, ~0.835): Hammersmith Bridge — Iconic Victorian British racing green & gold
## suspension bridge with twin castellated towers, gleaming gold crests/finials, sweeping catenary
## suspension chains, vertical iron suspender rods, and a high clear roadway deck.
func _build_hammersmith_bridge(node_name: String, bs: float) -> void:
	var bridge: Node3D = Node3D.new()
	bridge.name = node_name
	add_child(bridge)
	_place(bridge, bs, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(bs)
	var total_span: float = (hw + BANK_SLOPE_WIDTH + 14.0) * 2.0
	var deck_y: float = 8.8
	var deck_depth: float = 10.0
	var tower_x: float = hw * 0.66
	var tower_top_y: float = 20.5

	var green: StandardMaterial3D = _mat(Color(0.118, 0.337, 0.220), 0.45)  # Classic #1e5638 British racing green
	green.metallic = 0.28
	var green_dark: StandardMaterial3D = _mat(Color(0.075, 0.22, 0.145), 0.45)
	green_dark.metallic = 0.35
	var cream: StandardMaterial3D = _mat(Color(0.89, 0.85, 0.75), 0.80)
	var stone: StandardMaterial3D = _mat(Color(0.70, 0.67, 0.60), 0.88)
	var gold: StandardMaterial3D = _mat(Color(0.95, 0.78, 0.22), 0.24)
	gold.metallic = 0.85
	var road: StandardMaterial3D = _mat(Color(0.26, 0.27, 0.29), 0.90)
	var glow: StandardMaterial3D = _mat(Color(1.0, 0.93, 0.68), 0.2)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.88, 0.52)

	# High clear roadway deck + ornate green-and-gold parapets
	_box(bridge, Vector3(total_span, 0.85, deck_depth), Vector3(0.0, deck_y, 0.0), road)
	_box(bridge, Vector3(total_span, 0.55, deck_depth + 0.5), Vector3(0.0, deck_y - 0.55, 0.0), green)
	for pz: float in [-deck_depth * 0.5 - 0.15, deck_depth * 0.5 + 0.15]:
		_box(bridge, Vector3(total_span, 1.35, 0.32), Vector3(0.0, deck_y + 1.0, pz), green)
		_box(bridge, Vector3(total_span, 0.22, 0.42), Vector3(0.0, deck_y + 1.72, pz), gold)

	# Twin monumental green-and-gold castellated suspension towers on stone river piers
	for side: float in [-1.0, 1.0]:
		var tx: float = side * tower_x
		# Stone river pier below deck
		_box(bridge, Vector3(4.4, deck_y + 1.6, deck_depth + 4.2), Vector3(tx, (deck_y + 1.6) * 0.5 - 1.2, 0.0), stone)
		for cz: float in [-1.0, 1.0]:
			var cw: MeshInstance3D = _box(bridge, Vector3(3.0, 3.0, 3.0), Vector3(tx, 0.6, cz * (deck_depth * 0.5 + 2.2)), stone)
			cw.rotation.y = PI * 0.25
		# Twin tower legs straddling the roadway (so cars pass through the portal)
		for lz: float in [-deck_depth * 0.5 - 0.9, deck_depth * 0.5 + 0.9]:
			_box(bridge, Vector3(3.4, tower_top_y - deck_y, 2.2), Vector3(tx, (tower_top_y + deck_y) * 0.5, lz), green)
			# Cream recessed architectural panels
			_box(bridge, Vector3(3.55, tower_top_y - deck_y - 3.0, 1.3), Vector3(tx, (tower_top_y + deck_y) * 0.5, lz), cream)
			# Gold cornice bands & crown cap
			_box(bridge, Vector3(3.9, 0.42, 2.7), Vector3(tx, deck_y + 5.2, lz), gold)
			_box(bridge, Vector3(4.1, 0.55, 2.9), Vector3(tx, tower_top_y + 0.2, lz), gold)
			# Ornate green domed cupola & gleaming gold finial spire
			_box(bridge, Vector3(2.5, 1.8, 1.9), Vector3(tx, tower_top_y + 1.3, lz), green_dark)
			_cyl(bridge, 0.12, 0.45, 2.0, Vector3(tx, tower_top_y + 3.1, lz), gold)
		# Ornate upper cross-arch entablature linking the twin tower legs + gilded royal crest
		_box(bridge, Vector3(3.6, 3.2, deck_depth + 3.6), Vector3(tx, tower_top_y - 1.4, 0.0), green)
		_box(bridge, Vector3(3.8, 0.48, deck_depth + 4.0), Vector3(tx, tower_top_y + 0.25, 0.0), gold)
		_box(bridge, Vector3(3.95, 1.45, 2.1), Vector3(tx, tower_top_y - 1.3, 0.0), gold)
		# Shore masonry anchorages
		var anc_x: float = side * (hw + BANK_SLOPE_WIDTH + 9.0)
		_box(bridge, Vector3(5.5, deck_y + 2.2, deck_depth + 3.6), Vector3(anc_x, (deck_y + 2.2) * 0.5 - 0.5, 0.0), stone)
		_box(bridge, Vector3(5.9, 0.5, deck_depth + 4.0), Vector3(anc_x, deck_y + 1.8, 0.0), gold)

	# Sweeping dark-green catenary suspension chains & vertical iron suspender rods!
	var anchor_x: float = hw + BANK_SLOPE_WIDTH + 8.5
	var saddle_y: float = tower_top_y + 0.4
	var mid_sag_y: float = deck_y + 1.85
	for cz: float in [-deck_depth * 0.5 - 0.55, deck_depth * 0.5 + 0.55]:
		# Central main-span catenary (-tower_x .. +tower_x)
		var main_segs: int = 16
		for k: int in range(main_segs):
			var u0: float = float(k) / float(main_segs)
			var u1: float = float(k + 1) / float(main_segs)
			var x0: float = lerpf(-tower_x, tower_x, u0)
			var x1: float = lerpf(-tower_x, tower_x, u1)
			var t0: float = (u0 - 0.5) * 2.0
			var t1: float = (u1 - 0.5) * 2.0
			var y0: float = mid_sag_y + (saddle_y - mid_sag_y) * (t0 * t0)
			var y1: float = mid_sag_y + (saddle_y - mid_sag_y) * (t1 * t1)
			_beam(bridge, Vector3(x0, y0, cz), Vector3(x1, y1, cz), 0.24, green_dark)
			_beam(bridge, Vector3(x0, y0 + 0.55, cz), Vector3(x1, y1 + 0.55, cz), 0.16, green)
			if k > 0 and k < main_segs:
				_beam(bridge, Vector3(x0, y0, cz), Vector3(x0, deck_y + 0.6, cz), 0.085, green_dark)
		# Left & right back-span catenary chains from tower saddles down to shore anchorages
		for side: float in [-1.0, 1.0]:
			var side_segs: int = 8
			for k: int in range(side_segs):
				var u0: float = float(k) / float(side_segs)
				var u1: float = float(k + 1) / float(side_segs)
				var x0: float = side * lerpf(tower_x, anchor_x, u0)
				var x1: float = side * lerpf(tower_x, anchor_x, u1)
				var y0: float = lerpf(saddle_y, deck_y + 1.5, pow(u0, 0.72))
				var y1: float = lerpf(saddle_y, deck_y + 1.5, pow(u1, 0.72))
				_beam(bridge, Vector3(x0, y0, cz), Vector3(x1, y1, cz), 0.22, green_dark)
				if k > 0 and k < side_segs and (k % 2 == 0):
					_beam(bridge, Vector3(x0, y0, cz), Vector3(x0, deck_y + 0.6, cz), 0.08, green_dark)

	# Victorian globe lamps along the bridge parapets
	# Extend Hammersmith Bridge roadway & stone approach embankments 78 m inland past BOTH banks!
	for side_e: float in [-1.0, 1.0]:
		var app_len2: float = 78.0
		var start_x: float = hw + BANK_SLOPE_WIDTH + 10.0
		var seg_n: int = 4
		for si: int in range(seg_n):
			var um: float = (float(si) + 0.5) / float(seg_n)
			var seg_w: float = app_len2 / float(seg_n) + 0.6
			var seg_x: float = side_e * (start_x + um * app_len2)
			var seg_y: float = lerpf(deck_y, BANK_TOP_HEIGHT + 1.2, um)
			_box(bridge, Vector3(seg_w, seg_y + 1.5, deck_depth + 1.8), Vector3(seg_x, (seg_y - 1.5) * 0.5, 0.0), stone)
			_box(bridge, Vector3(seg_w, 0.45, deck_depth + 0.4), Vector3(seg_x, seg_y, 0.0), road)
			for pz_h: float in [-deck_depth * 0.5 - 0.35, deck_depth * 0.5 + 0.35]:
				_box(bridge, Vector3(seg_w, 1.2, 0.42), Vector3(seg_x, seg_y + 0.8, pz_h), green_dark)
	for lx: float in [-hw * 0.35, 0.0, hw * 0.35]:
		for lz: float in [-deck_depth * 0.5 - 0.15, deck_depth * 0.5 + 0.15]:
			_cyl(bridge, 0.08, 0.12, 2.8, Vector3(lx, deck_y + 3.1, lz), green_dark)
			var bulb: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 0.34
			sm.height = 0.68
			sm.radial_segments = 8
			sm.rings = 5
			bulb.mesh = sm
			bulb.material_override = glow
			bulb.position = Vector3(lx, deck_y + 4.7, lz)
			bridge.add_child(bulb)

## Authentic Chiswick -> Barnes -> Hammersmith -> Putney riverside scenery:
##   - Leafy Thames Path towpath with weeping willows, London plane trees, and oaks (MultiMesh batched!)
##   - Chiswick Mall & Barnes Terrace Georgian/Victorian brick & cream stucco townhouses + cozy pubs
##   - Putney Embankment timber & brick Thames rowing club boathouses with slipways & moored skiffs!
func _build_thames_scenery() -> void:
	var length: float = flow_field.get_length()
	var bridges: PackedFloat32Array = flow_field.get_bridge_positions_s()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 32026

	var scenery_root: Node3D = Node3D.new()
	scenery_root.name = "ThamesRiversideScenery"
	add_child(scenery_root)

	# Shared materials for lean draw calls & WebGL2 performance
	var brick_red: StandardMaterial3D = _mat(Color(0.64, 0.32, 0.24), 0.88)
	var brick_buff: StandardMaterial3D = _mat(Color(0.76, 0.66, 0.48), 0.88)
	var stucco_cream: StandardMaterial3D = _mat(Color(0.92, 0.89, 0.80), 0.82)
	var slate_roof: StandardMaterial3D = _mat(Color(0.24, 0.27, 0.31), 0.85)
	var timber_dark: StandardMaterial3D = _mat(Color(0.32, 0.22, 0.14), 0.86)
	var boathouse_green: StandardMaterial3D = _mat(Color(0.14, 0.32, 0.22), 0.72)
	var boathouse_navy: StandardMaterial3D = _mat(Color(0.14, 0.22, 0.36), 0.72)
	var window_warm: StandardMaterial3D = _mat(Color(0.96, 0.88, 0.64), 0.25)
	window_warm.emission_enabled = true
	window_warm.emission = Color(0.95, 0.82, 0.48) * 0.32
	var awning_red: StandardMaterial3D = _mat(Color(0.76, 0.18, 0.16), 0.75)
	var slipway_conc: StandardMaterial3D = _mat(Color(0.66, 0.65, 0.60), 0.92)
	var skiff_hull: StandardMaterial3D = _mat(Color(0.88, 0.82, 0.66), 0.45)

	var wall_mats: Array[StandardMaterial3D] = [brick_red, brick_buff, stucco_cream]

	# Collect tree transforms for fast MultiMesh batching (trunks, plane/oak crowns, willow drapes)
	var trunk_xforms: Array[Transform3D] = []
	var crown_xforms: Array[Transform3D] = []
	var willow_xforms: Array[Transform3D] = []

	var near_bridge := func(s_val: float) -> bool:
		for bs: float in bridges:
			if absf(s_val - bs) < 28.0:
				return true
		return false

	# 1. Leafy Thames Path trees along BOTH banks (Chiswick Eyot, Barnes Towpath, Hammersmith & Putney)
	var s_tree: float = 18.0
	while s_tree < length - 25.0:
		for side: float in [-1.0, 1.0]:
			if near_bridge.call(s_tree):
				continue
			var f: Array = _frame(s_tree)
			var c: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			# Weeping willow near the embankment wall (about 45% of slots, clear of water channel)
			if rng.randf() < 0.48:
				var w_off: float = hw + rng.randf_range(2.6, 5.2)
				var wp: Vector3 = c + right * (side * w_off)
				wp.y = BANK_TOP_HEIGHT + 0.15
				var wh: float = rng.randf_range(4.2, 6.2)
				trunk_xforms.append(Transform3D(Basis().scaled(Vector3(0.45, wh, 0.45)), wp + Vector3(0.0, wh * 0.5, 0.0)))
				# Draping weeping-willow canopy leaning slightly toward the river
				var lean: Vector3 = -right * (side * 1.1)
				var wr: float = rng.randf_range(3.2, 4.6)
				willow_xforms.append(Transform3D(Basis().scaled(Vector3(wr, wh * 0.85, wr)), wp + lean + Vector3(0.0, wh * 0.78, 0.0)))
			# Taller London plane / oak tree along the towpath & behind terraces
			if rng.randf() < 0.72:
				var t_off: float = hw + rng.randf_range(5.8, 17.5)
				var tp: Vector3 = c + right * (side * t_off)
				tp.y = BANK_TOP_HEIGHT + 0.45
				var th: float = rng.randf_range(5.5, 9.0)
				trunk_xforms.append(Transform3D(Basis().scaled(Vector3(0.55, th, 0.55)), tp + Vector3(0.0, th * 0.5, 0.0)))
				var cr: float = rng.randf_range(3.4, 5.4)
				crown_xforms.append(Transform3D(Basis().scaled(Vector3(cr, cr * 0.92, cr)), tp + Vector3(0.0, th + cr * 0.35, 0.0)))
		s_tree += rng.randf_range(16.0, 24.0)

	# Commit batched trees as 3 MultiMeshInstance3D draw calls
	if not trunk_xforms.is_empty():
		var mm_tr: MultiMesh = MultiMesh.new()
		mm_tr.transform_format = MultiMesh.TRANSFORM_3D
		var cm_tr: CylinderMesh = CylinderMesh.new()
		cm_tr.top_radius = 0.35; cm_tr.bottom_radius = 0.55; cm_tr.height = 1.0; cm_tr.radial_segments = 7
		mm_tr.mesh = cm_tr
		mm_tr.instance_count = trunk_xforms.size()
		for i: int in range(trunk_xforms.size()):
			mm_tr.set_instance_transform(i, trunk_xforms[i])
		var mmi_tr: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi_tr.name = "ThamesTreeTrunks"
		mmi_tr.multimesh = mm_tr
		mmi_tr.material_override = _mat(Color(0.34, 0.24, 0.16), 0.95)
		scenery_root.add_child(mmi_tr)

	if not crown_xforms.is_empty():
		var mm_cr: MultiMesh = MultiMesh.new()
		mm_cr.transform_format = MultiMesh.TRANSFORM_3D
		var sm_cr: SphereMesh = SphereMesh.new()
		sm_cr.radius = 0.65; sm_cr.height = 1.15; sm_cr.radial_segments = 9; sm_cr.rings = 5
		mm_cr.mesh = sm_cr
		mm_cr.instance_count = crown_xforms.size()
		for i: int in range(crown_xforms.size()):
			mm_cr.set_instance_transform(i, crown_xforms[i])
		var mmi_cr: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi_cr.name = "LondonPlaneTrees"
		mmi_cr.multimesh = mm_cr
		mmi_cr.material_override = _mat(Color(0.22, 0.46, 0.20), 0.88)
		scenery_root.add_child(mmi_cr)

	if not willow_xforms.is_empty():
		var mm_wi: MultiMesh = MultiMesh.new()
		mm_wi.transform_format = MultiMesh.TRANSFORM_3D
		var cm_wi: CylinderMesh = CylinderMesh.new()
		cm_wi.top_radius = 0.45; cm_wi.bottom_radius = 0.88; cm_wi.height = 1.15; cm_wi.radial_segments = 9
		mm_wi.mesh = cm_wi
		mm_wi.instance_count = willow_xforms.size()
		for i: int in range(willow_xforms.size()):
			mm_wi.set_instance_transform(i, willow_xforms[i])
		var mmi_wi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi_wi.name = "WeepingWillows"
		mmi_wi.multimesh = mm_wi
		mmi_wi.material_override = _mat(Color(0.32, 0.56, 0.24), 0.85)
		scenery_root.add_child(mmi_wi)

	# 2. Chiswick Mall & Barnes Terrace Georgian/Victorian Riverside Townhouses + Cozy Riverside Pubs
	# Placed in authentic clusters along Sections 1 & 2 (s = 50 .. 1040)
	var terrace_clusters: Array = [
		[65.0, 195.0, -1.0, "ChiswickMall"],
		[280.0, 420.0, 1.0, "BarnesTerrace"],
		[490.0, 620.0, -1.0, "BarnesHigh"],
		[845.0, 995.0, -1.0, "HammersmithMall"],
	]
	for cl: Array in terrace_clusters:
		var s_cur: float = float(cl[0])
		var s_end: float = float(cl[1])
		var side: float = float(cl[2])
		var cl_name: String = String(cl[3])
		var house_idx: int = 0
		while s_cur < s_end:
			if not near_bridge.call(s_cur):
				var hw: float = flow_field.half_width_at_s(s_cur)
				var is_pub: bool = (house_idx == 2)
				var house: Node3D = Node3D.new()
				house.name = "%s_%d" % [cl_name, house_idx]
				scenery_root.add_child(house)
				var lat_off: float = side * (hw + 12.2)
				_place(house, s_cur, lat_off, BANK_TOP_HEIGHT + 0.55)
				# Face the river (front facade toward river centreline)
				var face_dir: float = -side
				var w_along: float = 12.5 if is_pub else rng.randf_range(7.8, 10.2)
				var depth_h: float = 8.4 if is_pub else rng.randf_range(6.8, 8.2)
				var storeys: int = 2 if is_pub else (2 if (house_idx % 2 == 0) else 3)
				var h_wall: float = float(storeys) * 3.1 + 0.8
				var wmat: StandardMaterial3D = stucco_cream if is_pub else wall_mats[house_idx % wall_mats.size()]

				# Main building block (grounded cleanly into embankment with 1.0 m foundation skirt)
				_box(house, Vector3(depth_h, h_wall + 1.0, w_along), Vector3(0.0, (h_wall - 1.0) * 0.5, 0.0), wmat)
				# Pitched slate roof + chimney pots
				var roof: MeshInstance3D = _box(house, Vector3(depth_h * 0.78, 2.2, w_along + 0.4), Vector3(0.0, h_wall + 0.9, 0.0), slate_roof)
				roof.scale = Vector3(1.0, 0.9, 1.0)
				_box(house, Vector3(1.1, 2.2, 1.3), Vector3(0.0, h_wall + 2.4, w_along * 0.25), brick_red)
				# Warm multi-pane river-facing windows
				var front_x: float = face_dir * (depth_h * 0.5 + 0.08)
				for fl: int in range(storeys):
					var wy: float = 2.0 + float(fl) * 3.0
					for wi: int in range(3):
						var wz: float = lerpf(-w_along * 0.30, w_along * 0.30, float(wi) / 2.0)
						_box(house, Vector3(0.18, 1.35, 1.15), Vector3(front_x, wy, wz), window_warm)
				# Front brick garden wall along the towpath
				_box(house, Vector3(0.45, 1.25, w_along + 0.5), Vector3(face_dir * (depth_h * 0.5 + 3.2), 0.55, 0.0), brick_red)
				# Cozy Riverside Pub extras: timber terrace deck + red striped pub awning!
				if is_pub:
					_box(house, Vector3(3.6, 0.45, w_along + 1.2), Vector3(face_dir * (depth_h * 0.5 + 1.7), 0.15, 0.0), timber_dark)
					var awn: MeshInstance3D = _box(house, Vector3(2.8, 0.24, w_along * 0.85), Vector3(face_dir * (depth_h * 0.5 + 1.3), 3.3, 0.0), awning_red)
					awn.rotation.z = -face_dir * 0.28
				s_cur += w_along + rng.randf_range(3.0, 6.0)
				house_idx += 1
			else:
				s_cur += 22.0

	# 2B. Harrods Furniture Depository — Stately 5-storey Edwardian terracotta-brick warehouse
	# on the right bank (Barnes/south side) a short stretch downstream of Hammersmith Bridge!
	var harrods_s: float = (bridges[1] + 58.0) if bridges.size() >= 2 else (length * 0.87)
	_build_harrods_depository(scenery_root, harrods_s)

	# 3. Putney Embankment Thames Rowing Club Boathouses (Section 3 approaching the Finish!)
	var bh_s: float = 1130.0
	var bh_idx: int = 0
	while bh_s < length - 55.0:
		if not near_bridge.call(bh_s) and absf(bh_s - harrods_s) >= 48.0:
			var side: float = 1.0 if (bh_idx % 2 == 0) else -1.0
			var hw: float = flow_field.half_width_at_s(bh_s)
			var bh: Node3D = Node3D.new()
			bh.name = "PutneyBoathouse_%d" % bh_idx
			scenery_root.add_child(bh)
			_place(bh, bh_s, side * (hw + 10.8), BANK_TOP_HEIGHT + 0.35)
			var face_dir: float = -side
			var club_mat: StandardMaterial3D = boathouse_green if (bh_idx % 2 == 0) else boathouse_navy
			var bh_len: float = 14.5
			var bh_dep: float = 9.5
			# Lower brick boat-bay hall + upper timber clubhouse storey
			_box(bh, Vector3(bh_dep, 4.2, bh_len), Vector3(0.0, 1.6, 0.0), brick_red)
			_box(bh, Vector3(bh_dep + 0.4, 3.6, bh_len + 0.4), Vector3(0.0, 5.4, 0.0), stucco_cream)
			# Gabled pitched slate roof
			_box(bh, Vector3(bh_dep * 0.85, 2.4, bh_len + 1.0), Vector3(0.0, 8.2, 0.0), slate_roof)
			# Wide dark-green/navy boat-bay doors facing the river
			var fx: float = face_dir * (bh_dep * 0.5 + 0.12)
			for di: int in [-3.4, 0.0, 3.4]:
				_box(bh, Vector3(0.22, 2.8, 2.6), Vector3(fx, 1.5, di), club_mat)
			# Timber upper balcony & clubhouse windows overlooking the river
			_box(bh, Vector3(2.4, 0.30, bh_len + 0.4), Vector3(face_dir * (bh_dep * 0.5 + 1.2), 3.7, 0.0), timber_dark)
			_box(bh, Vector3(0.18, 0.95, bh_len + 0.4), Vector3(face_dir * (bh_dep * 0.5 + 2.3), 4.25, 0.0), club_mat)
			for wi: int in [-4.0, -1.3, 1.3, 4.0]:
				_box(bh, Vector3(0.20, 1.5, 1.6), Vector3(fx, 5.4, wi), window_warm)
			# Sloped concrete slipway running down from the boat-bays to the water's edge
			var slip: MeshInstance3D = _box(bh, Vector3(9.5, 0.35, 7.5), Vector3(face_dir * (bh_dep * 0.5 + 4.8), -1.1, 0.0), slipway_conc)
			slip.rotation.z = -face_dir * 0.24
			# Moored rowing skiff / pontoon right at the bank edge (clear of main racing lane!)
			_box(bh, Vector3(0.85, 0.28, 7.8), Vector3(face_dir * (bh_dep * 0.5 + 6.4), -BANK_TOP_HEIGHT - 0.18, 0.0), skiff_hull)
			bh_idx += 1
		bh_s += 42.0

## v0.3.4: Harrods Furniture Depository rebuilt to match Greg's reference photo of the real
## building, as seen from the river:
##  - LEFT / main wing (~65%): long warm terracotta-red brick warehouse with vertical piers,
##    rows of dark-framed windows, a pedimented end pavilion on the far left, and a dark
##    ground-level archway where it meets the cream wing.
##  - RIGHT-HAND wing (~35%): pale cream/buff stone facade with a tall arched entrance,
##    cornice & balustrade, topped by TWO domed cupola turrets (one at the inner corner where
##    the cream wing meets the terracotta wing, one at the far-right corner), each with an
##    octagonal stone base, open lantern drum, rounded bronze-stone dome and tall white flagpole.
##  - Riverside stone quay wall with dark iron railings and autumn trees framing both ends.
## Local +Z is the viewer's RIGHT when looking at the building from the river.
func _build_harrods_depository(parent: Node3D, s_pos: float) -> void:
	var hw: float = flow_field.half_width_at_s(s_pos)
	var dep: Node3D = Node3D.new()
	dep.name = "HarrodsDepository"
	parent.add_child(dep)
	_place(dep, s_pos, -(hw + 14.5), BANK_TOP_HEIGHT + 0.35)

	var terracotta: StandardMaterial3D = _mat(Color(0.72, 0.33, 0.20), 0.84)
	var terracotta_dark: StandardMaterial3D = _mat(Color(0.55, 0.24, 0.15), 0.88)
	var terracotta_pier: StandardMaterial3D = _mat(Color(0.80, 0.42, 0.27), 0.80)
	var stone_trim: StandardMaterial3D = _mat(Color(0.86, 0.70, 0.50), 0.78)
	var cream_stone: StandardMaterial3D = _mat(Color(0.93, 0.87, 0.68), 0.76)
	var cream_trim: StandardMaterial3D = _mat(Color(0.97, 0.93, 0.80), 0.70)
	var slate_roof: StandardMaterial3D = _mat(Color(0.30, 0.31, 0.33), 0.82)
	var dome_bronze: StandardMaterial3D = _mat(Color(0.50, 0.56, 0.48), 0.45)
	dome_bronze.metallic = 0.35
	var flagpole_white: StandardMaterial3D = _mat(Color(0.96, 0.96, 0.94), 0.40)
	var window_dark: StandardMaterial3D = _mat(Color(0.16, 0.17, 0.20), 0.25)
	var arch_dark: StandardMaterial3D = _mat(Color(0.10, 0.09, 0.09), 0.60)
	var iron_dark: StandardMaterial3D = _mat(Color(0.08, 0.09, 0.09), 0.55)
	var quay_stone: StandardMaterial3D = _mat(Color(0.52, 0.50, 0.45), 0.90)
	var trunk_mat: StandardMaterial3D = _mat(Color(0.30, 0.22, 0.14), 0.90)
	var leaf_autumn: StandardMaterial3D = _mat(Color(0.78, 0.60, 0.20), 0.85)
	var leaf_green: StandardMaterial3D = _mat(Color(0.36, 0.50, 0.20), 0.85)
	var harrods_green: StandardMaterial3D = _mat(Color(0.06, 0.24, 0.15), 0.55)
	var gold_trim: StandardMaterial3D = _mat(Color(0.90, 0.74, 0.26), 0.32)

	var total_len: float = 60.0
	var z_left: float = -total_len * 0.5          # far-left (terracotta) end
	var z_right: float = total_len * 0.5          # far-right (cream) end
	var z_join: float = z_left + total_len * 0.65 # where terracotta meets cream
	var depth_t: float = 14.5
	var depth_c: float = 15.2
	var front_t: float = -(depth_t * 0.5)         # river-facing face of terracotta wing
	var front_c: float = -(depth_c * 0.5) - 0.3   # cream wing projects slightly toward river
	var h_t: float = 16.4
	var h_c: float = 17.6

	# ---------------- Riverside quay: stone embankment + dark iron railings ----------------
	var quay: Node3D = Node3D.new()
	quay.name = "HarrodsQuay"
	dep.add_child(quay)
	var quay_x: float = front_t - 5.2
	_box(quay, Vector3(11.0, 2.6, total_len + 16.0), Vector3(quay_x + 5.5, -1.35, 0.0), quay_stone)
	_box(quay, Vector3(0.7, 3.4, total_len + 16.0), Vector3(quay_x, -1.0, 0.0), quay_stone)
	_box(quay, Vector3(0.95, 0.28, total_len + 16.2), Vector3(quay_x, 0.78, 0.0), _mat(Color(0.66, 0.63, 0.56), 0.88))
	_box(quay, Vector3(0.08, 0.08, total_len + 16.0), Vector3(quay_x, 1.95, 0.0), iron_dark)
	_box(quay, Vector3(0.06, 0.06, total_len + 16.0), Vector3(quay_x, 1.45, 0.0), iron_dark)
	var rz: float = z_left - 8.0
	while rz <= z_right + 8.0:
		_box(quay, Vector3(0.10, 1.15, 0.10), Vector3(quay_x, 1.45, rz), iron_dark)
		rz += 1.6

	# ---------------- LEFT / MAIN WING: terracotta brick warehouse ----------------
	var left_wing: Node3D = Node3D.new()
	left_wing.name = "HarrodsTerracottaWing"
	dep.add_child(left_wing)
	var t_len: float = z_join - z_left
	var t_mid: float = (z_left + z_join) * 0.5
	_box(left_wing, Vector3(depth_t, h_t, t_len), Vector3(0.0, h_t * 0.5, t_mid), terracotta)
	_box(left_wing, Vector3(depth_t + 0.3, 2.6, t_len + 0.2), Vector3(0.0, 1.3, t_mid), terracotta_dark)
	# Low slate roof behind a parapet
	_box(left_wing, Vector3(depth_t + 0.5, 0.9, t_len + 0.3), Vector3(0.0, h_t + 0.45, t_mid), terracotta)
	_box(left_wing, Vector3(depth_t + 0.7, 0.25, t_len + 0.5), Vector3(0.0, h_t + 1.0, t_mid), stone_trim)
	_box(left_wing, Vector3(depth_t - 1.6, 1.0, t_len - 1.0), Vector3(0.4, h_t + 1.4, t_mid), slate_roof)
	# Stone string courses between storeys
	for cy: float in [2.7, 11.9, 15.6]:
		_box(left_wing, Vector3(0.30, 0.32, t_len + 0.1), Vector3(front_t - 0.12, cy, t_mid), stone_trim)
	# Vertical brick piers + 5 storeys of dark-framed windows in each bay
	var bays: int = 11
	var bay_w: float = (t_len - 1.6) / float(bays)
	for pi: int in range(bays + 1):
		var pz: float = z_left + 0.8 + float(pi) * bay_w
		_box(left_wing, Vector3(0.28, h_t - 2.6, 0.55), Vector3(front_t - 0.12, 2.6 + (h_t - 2.6) * 0.5, pz), terracotta_pier)
	for fl: int in range(5):
		var wy: float = 1.6 + float(fl) * 2.85
		for bi: int in range(bays):
			var wz: float = z_left + 0.8 + (float(bi) + 0.5) * bay_w
			# skip ground-floor bay where the dark archway sits (last bay before the join)
			if fl == 0 and bi == bays - 1:
				continue
			_box(left_wing, Vector3(0.16, 2.05, bay_w * 0.62), Vector3(front_t - 0.06, wy, wz), window_dark)
			_box(left_wing, Vector3(0.22, 0.16, bay_w * 0.70), Vector3(front_t - 0.10, wy - 1.08, wz), stone_trim)
	# Dark ground-level archway near where the terracotta wing meets the cream wing
	var arch_z: float = z_join - 0.8 - bay_w * 0.5
	_box(left_wing, Vector3(0.22, 2.6, bay_w * 0.70), Vector3(front_t - 0.08, 1.3, arch_z), arch_dark)
	var arch_top: MeshInstance3D = _cyl(left_wing, bay_w * 0.35, bay_w * 0.35, 0.22, Vector3(front_t - 0.08, 2.6, arch_z), arch_dark, Vector3(0.0, 0.0, PI * 0.5))
	arch_top.name = "HarrodsGroundArchway"
	# Slight triangular pedimented pavilion on the far-left end
	var pav: Node3D = Node3D.new()
	pav.name = "HarrodsLeftPedimentPavilion"
	left_wing.add_child(pav)
	var pav_w: float = 7.0
	var pav_z: float = z_left + pav_w * 0.5
	_box(pav, Vector3(depth_t + 1.2, h_t + 1.4, pav_w), Vector3(-0.3, (h_t + 1.4) * 0.5, pav_z), terracotta)
	_box(pav, Vector3(0.35, 0.35, pav_w + 0.6), Vector3(front_t - 0.95, h_t + 1.5, pav_z), stone_trim)
	var ped: MeshInstance3D = MeshInstance3D.new()
	var pm: PrismMesh = PrismMesh.new()
	pm.size = Vector3(pav_w + 0.6, 2.3, 0.5)
	pm.left_to_right = 0.5
	ped.mesh = pm
	ped.material_override = terracotta
	ped.rotation = Vector3(0.0, PI * 0.5, 0.0)
	ped.position = Vector3(front_t - 0.85, h_t + 1.68 + 1.15, pav_z)
	pav.add_child(ped)
	for fl2: int in range(5):
		var wy2: float = 1.6 + float(fl2) * 2.85
		for pz2: float in [-1.7, 1.7]:
			_box(pav, Vector3(0.16, 2.05, 1.5), Vector3(front_t - 0.66, wy2, pav_z + pz2), window_dark)

	# ---------------- RIGHT-HAND WING: pale cream / buff stone ----------------
	var right_wing: Node3D = Node3D.new()
	right_wing.name = "HarrodsCreamWing"
	dep.add_child(right_wing)
	var c_len: float = z_right - z_join
	var c_mid: float = (z_join + z_right) * 0.5
	_box(right_wing, Vector3(depth_c, h_c, c_len), Vector3(-0.3, h_c * 0.5, c_mid), cream_stone)
	# Rusticated ground floor band, cornice and roof balustrade
	_box(right_wing, Vector3(depth_c + 0.4, 3.0, c_len + 0.3), Vector3(-0.3, 1.5, c_mid), cream_trim)
	_box(right_wing, Vector3(depth_c + 0.9, 0.7, c_len + 0.8), Vector3(-0.3, h_c + 0.35, c_mid), cream_trim)
	_box(right_wing, Vector3(depth_c + 0.3, 0.9, c_len + 0.2), Vector3(-0.3, h_c + 1.15, c_mid), cream_stone)
	_box(right_wing, Vector3(depth_c - 2.0, 0.8, c_len - 1.2), Vector3(0.2, h_c + 1.6, c_mid), slate_roof)
	# Cream pilasters dividing the facade
	var c_bays: int = 6
	var c_bay_w: float = (c_len - 1.2) / float(c_bays)
	for ci: int in range(c_bays + 1):
		var cpz: float = z_join + 0.6 + float(ci) * c_bay_w
		_box(right_wing, Vector3(0.30, h_c - 3.0, 0.6), Vector3(front_c - 0.12, 3.0 + (h_c - 3.0) * 0.5, cpz), cream_trim)
	# Rows of tall windows (arched heads on the upper storey)
	for fl3: int in range(5):
		var wy3: float = 1.7 + float(fl3) * 3.0
		for bi3: int in range(c_bays):
			var wz3: float = z_join + 0.6 + (float(bi3) + 0.5) * c_bay_w
			if fl3 == 0 and bi3 == 2:
				continue
			_box(right_wing, Vector3(0.16, 2.15, c_bay_w * 0.52), Vector3(front_c - 0.06, wy3, wz3), window_dark)
			if fl3 == 4 or fl3 == 1:
				var hd: MeshInstance3D = _cyl(right_wing, c_bay_w * 0.26, c_bay_w * 0.26, 0.16, Vector3(front_c - 0.06, wy3 + 1.07, wz3), window_dark, Vector3(0.0, 0.0, PI * 0.5))
				hd.name = "CreamArchHead"
	# Tall arched entrance doorway on the ground floor
	var door_z: float = z_join + 0.6 + 2.5 * c_bay_w
	_box(right_wing, Vector3(0.5, 3.4, 3.0), Vector3(front_c - 0.2, 1.7, door_z), cream_trim)
	_box(right_wing, Vector3(0.24, 2.7, 2.0), Vector3(front_c - 0.46, 1.35, door_z), arch_dark)
	var door_arch: MeshInstance3D = _cyl(right_wing, 1.0, 1.0, 0.24, Vector3(front_c - 0.46, 2.7, door_z), arch_dark, Vector3(0.0, 0.0, PI * 0.5))
	door_arch.name = "HarrodsCreamArchedEntrance"

	# ---------------- TWO domed cupola turrets on the right-hand wing ----------------
	var turret_zs: Array[float] = [z_join + 1.9, z_right - 2.0]
	var turret_names: Array[String] = ["HarrodsTurretInner", "HarrodsTurretFarRight"]
	for ti: int in range(2):
		var tur: Node3D = Node3D.new()
		tur.name = turret_names[ti]
		dep.add_child(tur)
		var tz: float = turret_zs[ti]
		var tx: float = front_c + 2.6
		# Square / octagonal cream-stone base tower rising above the wing roof
		_box(tur, Vector3(4.6, 4.2, 4.6), Vector3(tx, h_c + 2.1, tz), cream_stone)
		_box(tur, Vector3(5.0, 0.45, 5.0), Vector3(tx, h_c + 4.3, tz), cream_trim)
		for wz4: float in [-1.1, 1.1]:
			_box(tur, Vector3(0.14, 2.2, 0.9), Vector3(tx - 2.32, h_c + 2.2, tz + wz4), window_dark)
		# Lantern drum with arched openings between columns
		var drum_y: float = h_c + 4.55
		var drum: MeshInstance3D = _cyl(tur, 1.75, 1.85, 2.6, Vector3(tx, drum_y + 1.3, tz), _mat(Color(0.30, 0.30, 0.30), 0.6))
		drum.name = "LanternDrum"
		(drum.mesh as CylinderMesh).radial_segments = 8
		for k: int in range(8):
			var a: float = float(k) * TAU / 8.0 + TAU / 16.0
			var col: MeshInstance3D = _box(tur, Vector3(0.42, 2.7, 0.42), Vector3(tx + cos(a) * 1.78, drum_y + 1.35, tz + sin(a) * 1.78), cream_trim)
			col.name = "LanternColumn"
		var ring: MeshInstance3D = _cyl(tur, 2.25, 2.25, 0.45, Vector3(tx, drum_y + 2.85, tz), cream_trim)
		(ring.mesh as CylinderMesh).radial_segments = 8
		# Smooth rounded dome
		var dome: MeshInstance3D = MeshInstance3D.new()
		dome.name = "CupolaDome"
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 2.15
		sm.height = 3.3
		sm.is_hemisphere = true
		sm.radial_segments = 20
		sm.rings = 10
		dome.mesh = sm
		dome.material_override = dome_bronze
		dome.position = Vector3(tx, drum_y + 3.05, tz)
		tur.add_child(dome)
		# Tall slim white flagpole rising from the dome peak
		var pole: MeshInstance3D = _cyl(tur, 0.16, 0.20, 6.2, Vector3(tx, drum_y + 9.45, tz), flagpole_white)
		pole.name = "Flagpole"
		pole.position = Vector3(tx, drum_y + 9.45, tz)
		_cyl(tur, 0.16, 0.16, 0.3, Vector3(tx, drum_y + 6.35, tz), gold_trim)

	# ---------------- Subtle HARRODS fascia above the cream wing entrance ----------------
	_box(dep, Vector3(0.12, 0.75, 6.0), Vector3(front_c - 0.5, 3.55, door_z), harrods_green)
	var sign_lbl: Label3D = Label3D.new()
	sign_lbl.name = "HarrodsSignLabel"
	sign_lbl.text = "HARRODS"
	sign_lbl.font_size = 96
	sign_lbl.pixel_size = 0.006
	sign_lbl.modulate = Color(0.98, 0.87, 0.42)
	sign_lbl.outline_modulate = Color(0.04, 0.12, 0.08)
	sign_lbl.outline_size = 10
	sign_lbl.position = Vector3(front_c - 0.60, 3.55, door_z)
	sign_lbl.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	dep.add_child(sign_lbl)

	# ---------------- Autumn-gold / green riverside trees framing both ends ----------------
	var tree_specs: Array[Vector3] = [
		Vector3(front_t - 2.6, z_left - 3.5, 1.0),
		Vector3(front_t - 3.0, z_left + 6.0, 0.0),
		Vector3(front_t - 2.4, z_join - 4.0, 1.0),
		Vector3(front_c - 2.8, z_right + 3.0, 0.0),
		Vector3(front_c - 3.2, z_right + 7.5, 1.0),
	]
	var t_idx: int = 0
	for ts: Vector3 in tree_specs:
		var tree: Node3D = Node3D.new()
		tree.name = "HarrodsRiversideTree_%d" % t_idx
		dep.add_child(tree)
		var sc: float = 0.9 + 0.12 * float(t_idx % 3)
		_cyl(tree, 0.22, 0.34, 3.4 * sc, Vector3(ts.x, 1.7 * sc, ts.y), trunk_mat)
		var crown: MeshInstance3D = MeshInstance3D.new()
		var cs: SphereMesh = SphereMesh.new()
		cs.radius = 2.6 * sc
		cs.height = 6.2 * sc
		cs.radial_segments = 10
		cs.rings = 6
		crown.mesh = cs
		crown.material_override = leaf_autumn if ts.z > 0.5 else leaf_green
		crown.position = Vector3(ts.x, 3.4 * sc + 2.6 * sc, ts.y)
		tree.add_child(crown)
		t_idx += 1

func _arch_gate(gate_name: String, s: float, color: Color, label_color: Color) -> Node3D:
	var gate: Node3D = Node3D.new()
	gate.name = gate_name
	add_child(gate)
	_place(gate, s, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(s)
	var post_mat: StandardMaterial3D = _mat(Color(0.95, 0.95, 0.95), 0.5)
	var banner_mat: StandardMaterial3D = _mat(color, 0.5)
	banner_mat.emission_enabled = true
	banner_mat.emission = color * 0.35
	var top: float = 9.0
	for side: float in [-1.0, 1.0]:
		_box(gate, Vector3(1.0, top, 1.0), Vector3(side * (hw + 1.6), top * 0.5, 0.0), post_mat)
		_box(gate, Vector3(1.4, 0.6, 1.4), Vector3(side * (hw + 1.6), top + 0.3, 0.0), banner_mat)
	var span: float = (hw + 1.6) * 2.0
	_box(gate, Vector3(span, 1.8, 0.4), Vector3(0.0, top - 0.9, 0.0), banner_mat)
	# Stripes for a cheerful look.
	var stripe: StandardMaterial3D = _mat(label_color, 0.5)
	for i: int in 5:
		var x: float = lerpf(-span * 0.4, span * 0.4, float(i) / 4.0)
		_box(gate, Vector3(span / 12.0, 1.8, 0.45), Vector3(x, top - 0.9, 0.0), stripe)
	return gate

func _build_section_arches() -> void:
	var cfg: CourseConfig = flow_field.make_course_config()
	var length: float = cfg.course_length_m
	var b1: float = length / 3.0
	var b2: float = length * 2.0 / 3.0
	if cfg.section_boundaries_s.size() == 2:
		b1 = cfg.section_boundaries_s[0]
		b2 = cfg.section_boundaries_s[1]
	_arch_gate("Section2Arch", b1, Color(1.0, 0.55, 0.1), Color(1.0, 0.95, 0.3))
	_arch_gate("Section3Arch", b2, Color(0.55, 0.25, 0.9), Color(0.4, 0.95, 1.0))

func _checkered_texture() -> ImageTexture:
	var img: Image = Image.create(8, 2, false, Image.FORMAT_RGB8)
	for y: int in 2:
		for x: int in 8:
			var black: bool = (x + y) % 2 == 0
			img.set_pixel(x, y, Color(0.05, 0.05, 0.05) if black else Color(0.98, 0.98, 0.98))
	return ImageTexture.create_from_image(img)

func _build_finish() -> void:
	var length: float = flow_field.get_length()
	var gate: Node3D = Node3D.new()
	gate.name = "FinishBanner"
	add_child(gate)
	_place(gate, length, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(length)
	var post_mat: StandardMaterial3D = _mat(Color(0.15, 0.15, 0.18), 0.6)
	var top: float = 9.5
	for side: float in [-1.0, 1.0]:
		_box(gate, Vector3(1.1, top, 1.1), Vector3(side * (hw + 1.6), top * 0.5, 0.0), post_mat)
	var banner: StandardMaterial3D = StandardMaterial3D.new()
	banner.albedo_texture = _checkered_texture()
	banner.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	banner.uv1_scale = Vector3(6.0, 1.0, 1.0)
	banner.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(gate, Vector3((hw + 1.6) * 2.0, 2.2, 0.3), Vector3(0.0, top - 1.1, 0.0), banner)
	# Checkered strip on the water line: floating finish-line buoys.
	var buoy_a: StandardMaterial3D = _mat(Color(0.05, 0.05, 0.05))
	var buoy_b: StandardMaterial3D = _mat(Color(0.98, 0.98, 0.98))
	for i: int in 12:
		var x: float = lerpf(-hw + 1.0, hw - 1.0, float(i) / 11.0)
		var bm: MeshInstance3D = MeshInstance3D.new()
		var sph: SphereMesh = SphereMesh.new()
		sph.radius = 0.45
		sph.height = 0.9
		sph.radial_segments = 10
		sph.rings = 6
		bm.mesh = sph
		bm.material_override = buoy_a if i % 2 == 0 else buoy_b
		bm.position = Vector3(x, 0.2, 0.0)
		gate.add_child(bm)

# ---------------------------------------------------------------------------------------------
# v0.2.0 River Props: Jump Ramps, Floating Power-Up Buoys & Floating Spiked River Mines
# ---------------------------------------------------------------------------------------------

func _make_standing_wave_mesh(half_w: float, length: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 12
	var rows: int = 10
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		# Smooth natural foaming standing-wave / weir crest rising downstream (-Z is forward)
		var z: float = lerpf(length * 0.5, -length * 0.5, v)
		var crest_h: float = sin(v * PI) * 1.15 * pow(v, 0.45)
		for c: int in range(cols + 1):
			var u: float = float(c) / float(cols)
			var lat: float = u * 2.0 - 1.0
			var edge: float = clampf(1.0 - pow(absf(lat), 3.2), 0.0, 1.0)
			var x: float = lat * half_w
			var y: float = crest_h * (0.35 + 0.65 * edge) - 0.05
			st.set_uv(Vector2(u, 1.0 - v))
			st.set_color(Color(edge, v, 0.0, 1.0))
			st.add_vertex(Vector3(x, y, z))
	var stride: int = cols + 1
	for r: int in range(rows):
		for c: int in range(cols):
			var i00: int = r * stride + c
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + c
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)
	st.generate_normals()
	return st.commit()

func _build_jump_ramps() -> void:
	# v0.3.1 (Greg): Clean foaming standing-wave / natural weir water crests — zero wooden boards/planks!
	var wf_shader: Shader = load("res://shaders/waterfall.gdshader") as Shader
	for ramp: Dictionary in flow_field.get_jump_ramps():
		var idx: int = int(ramp["index"])
		var s_pos: float = float(ramp["s"])
		var lat: float = float(ramp["lat"])
		var hw_r: float = float(ramp["half_width_m"])
		var len_r: float = float(ramp["length_m"])
		var hw_river: float = flow_field.half_width_at_s(s_pos)

		var root_node: Node3D = Node3D.new()
		root_node.name = "JumpRamp_%d" % idx
		add_child(root_node)
		_place(root_node, s_pos, lat * hw_river, 0.0)

		var wave_mi: MeshInstance3D = MeshInstance3D.new()
		wave_mi.name = "WeirWaterCrest"
		wave_mi.mesh = _make_standing_wave_mesh(hw_r * 1.15, len_r * 1.05)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = wf_shader
		mat.set_shader_parameter(&"flow_speed", 2.2)
		mat.set_shader_parameter(&"opacity", 0.88)
		wave_mi.material_override = mat
		root_node.add_child(wave_mi)

func _build_powerup_buoys() -> void:
	_buoy_nodes.clear()
	_buoy_cores.clear()
	var base_mat: StandardMaterial3D = _mat(Color(0.95, 0.97, 1.0), 0.35)
	var ring_mat: StandardMaterial3D = _mat(Color(0.10, 0.85, 1.0), 0.25)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.15, 0.88, 1.0) * 0.9
	var core_mat: StandardMaterial3D = _mat(Color(1.0, 0.86, 0.12), 0.2)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.78, 0.10) * 1.1

	for buoy: Dictionary in flow_field.get_powerup_buoys():
		var idx: int = int(buoy["index"])
		var s_pos: float = float(buoy["s"])
		var lat: float = float(buoy["lat"])
		var hw_river: float = flow_field.half_width_at_s(s_pos)

		var root_node: Node3D = Node3D.new()
		root_node.name = "PowerUpBuoy_%d" % idx
		add_child(root_node)
		_place(root_node, s_pos, lat * hw_river, 0.0)

		# Floating white/cyan torus ring base on the water
		var base_ring: MeshInstance3D = MeshInstance3D.new()
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = 0.85
		tm.outer_radius = 1.35
		tm.rings = 12
		tm.ring_segments = 6
		base_ring.mesh = tm
		base_ring.material_override = base_mat
		base_ring.position = Vector3(0.0, 0.18, 0.0)
		root_node.add_child(base_ring)

		# Glowing cyan beacon ring above the water
		var halo: MeshInstance3D = MeshInstance3D.new()
		var tm2: TorusMesh = TorusMesh.new()
		tm2.inner_radius = 1.05
		tm2.outer_radius = 1.25
		tm2.rings = 12
		tm2.ring_segments = 5
		halo.mesh = tm2
		halo.material_override = ring_mat
		halo.position = Vector3(0.0, 1.55, 0.0)
		halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		root_node.add_child(halo)

		# Rotating glowing golden power-up cube core
		var core: Node3D = Node3D.new()
		core.position = Vector3(0.0, 1.55, 0.0)
		root_node.add_child(core)
		var cube: MeshInstance3D = _box(core, Vector3(1.15, 1.15, 1.15), Vector3.ZERO, core_mat)
		cube.rotation = Vector3(0.6, 0.7, 0.4)

		_buoy_nodes.append(root_node)
		_buoy_cores.append(core)

func _build_river_mines() -> void:
	_mine_nodes.clear()
	var body_mat: StandardMaterial3D = _mat(Color(0.14, 0.15, 0.18), 0.55)
	var stripe_mat: StandardMaterial3D = _mat(Color(1.0, 0.84, 0.08), 0.35)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.75, 0.05) * 0.35
	var spike_mat: StandardMaterial3D = _mat(Color(0.95, 0.16, 0.12), 0.3)
	spike_mat.emission_enabled = true
	spike_mat.emission = Color(1.0, 0.18, 0.10) * 0.85

	var spike_dirs: Array[Vector3] = [
		Vector3(0, 1, 0),
		Vector3(1, 0.35, 0), Vector3(-1, 0.35, 0),
		Vector3(0, 0.35, 1), Vector3(0, 0.35, -1),
		Vector3(0.7, 0.7, 0.7), Vector3(-0.7, 0.7, 0.7),
		Vector3(0.7, 0.7, -0.7), Vector3(-0.7, 0.7, -0.7),
	]

	for mine: Dictionary in flow_field.get_river_mines():
		var idx: int = int(mine["index"])
		var s_pos: float = float(mine["s"])
		var lat: float = float(mine["lat"])
		var hw_river: float = flow_field.half_width_at_s(s_pos)

		var root_node: Node3D = Node3D.new()
		root_node.name = "RiverMine_%d" % idx
		add_child(root_node)
		_place(root_node, s_pos, lat * hw_river, 0.0)

		# Charcoal iron sphere half-submerged in the river
		var sph: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 1.05
		sm.height = 2.1
		sm.radial_segments = 12
		sm.rings = 6
		sph.mesh = sm
		sph.material_override = body_mat
		sph.position = Vector3(0.0, 0.55, 0.0)
		root_node.add_child(sph)

		# Bright yellow hazard warning band around the equator
		var band: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 1.09
		cm.bottom_radius = 1.09
		cm.height = 0.28
		cm.radial_segments = 12
		cm.rings = 1
		band.mesh = cm
		band.material_override = stripe_mat
		band.position = Vector3(0.0, 0.60, 0.0)
		root_node.add_child(band)

		# Bright red warning spikes protruding from the mine
		for dir: Vector3 in spike_dirs:
			var d: Vector3 = dir.normalized()
			var spk: MeshInstance3D = MeshInstance3D.new()
			var cone: CylinderMesh = CylinderMesh.new()
			cone.top_radius = 0.04
			cone.bottom_radius = 0.16
			cone.height = 0.55
			cone.radial_segments = 6
			cone.rings = 1
			spk.mesh = cone
			spk.material_override = spike_mat
			spk.position = Vector3(0.0, 0.55, 0.0) + d * 1.15
			var up_v: Vector3 = Vector3.UP
			if absf(d.dot(up_v)) < 0.99:
				var axis: Vector3 = up_v.cross(d).normalized()
				var ang: float = acos(clampf(up_v.dot(d), -1.0, 1.0))
				spk.basis = Basis(axis, ang)
			root_node.add_child(spk)

		_mine_nodes.append(root_node)

## Animates floating power-up buoys and river mines each frame (bobbing, rotating, submerging while on cooldown).
var _buoy_mmi: MultiMeshInstance3D = null
var _buoy_base_pos: Array[Vector3] = []
var _mine_mmi: MultiMeshInstance3D = null
var _mine_base_pos: Array[Vector3] = []

func update_props(time_sec: float, buoy_cooldowns: Dictionary = {}, mine_cooldowns: Dictionary = {}) -> void:
	if _buoy_mmi != null and _buoy_mmi.multimesh != null:
		var mm: MultiMesh = _buoy_mmi.multimesh
		for i: int in _buoy_base_pos.size():
			var cd: float = float(buoy_cooldowns.get(i, 0.0))
			if cd > 0.01:
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0)))
			else:
				var p: Vector3 = _buoy_base_pos[i]
				p.y += sin(time_sec * 2.8 + float(i) * 1.3) * 0.18
				var b: Basis = Basis(Vector3.UP, time_sec * 1.8 + float(i))
				mm.set_instance_transform(i, Transform3D(b, p))
	else:
		for i: int in _buoy_nodes.size():
			var bn: Node3D = _buoy_nodes[i]
			if not is_instance_valid(bn):
				continue
			var cd: float = float(buoy_cooldowns.get(i, 0.0))
			bn.visible = cd <= 0.01
			if bn.visible:
				bn.position.y = sin(time_sec * 2.8 + float(i) * 1.3) * 0.18
				if i < _buoy_cores.size() and is_instance_valid(_buoy_cores[i]):
					_buoy_cores[i].rotation.y = time_sec * 2.2 + float(i)
	if _mine_mmi != null and _mine_mmi.multimesh != null:
		var mmm: MultiMesh = _mine_mmi.multimesh
		for j: int in _mine_base_pos.size():
			var mcd: float = float(mine_cooldowns.get(j, 0.0))
			if mcd > 0.01:
				mmm.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0)))
			else:
				var mp: Vector3 = _mine_base_pos[j]
				mp.y += sin(time_sec * 2.1 + float(j) * 1.7) * 0.14
				var mb: Basis = Basis(Vector3.FORWARD, sin(time_sec * 1.5 + float(j)) * 0.10)
				mmm.set_instance_transform(j, Transform3D(mb, mp))
	else:
		for j: int in _mine_nodes.size():
			var mn: Node3D = _mine_nodes[j]
			if not is_instance_valid(mn):
				continue
			var mcd: float = float(mine_cooldowns.get(j, 0.0))
			if mcd > 0.01:
				mn.position.y = -2.2
				mn.visible = false
			else:
				mn.visible = true
				mn.position.y = sin(time_sec * 2.1 + float(j) * 1.7) * 0.14
				mn.rotation.z = sin(time_sec * 1.5 + float(j)) * 0.10

# ------------------------------------------------------------------------------
# v0.2.1 Tidal Bore Wave visual: sweeping foamy white/turquoise wall of water
# ------------------------------------------------------------------------------
var _bore_root: Node3D = null
var _bore_mesh: MeshInstance3D = null
var _bore_foam: MeshInstance3D = null
var _bore_built_s: float = -9999.0

func _build_tidal_bore() -> void:
	_bore_root = Node3D.new()
	_bore_root.name = "TidalBoreWave"
	add_child(_bore_root)
	var wall_mat: StandardMaterial3D = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.62, 0.95, 0.97, 0.97)
	wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall_mat.vertex_color_use_as_albedo = true
	wall_mat.roughness = 0.25
	wall_mat.emission_enabled = true
	wall_mat.emission = Color(0.25, 0.75, 0.85)
	wall_mat.emission_energy_multiplier = 0.55
	wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bore_mesh = MeshInstance3D.new()
	_bore_mesh.name = "BoreWall"
	_bore_mesh.material_override = wall_mat
	_bore_root.add_child(_bore_mesh)

	var foam_mat: StandardMaterial3D = StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.98, 1.0, 1.0, 0.96)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.roughness = 0.6
	foam_mat.emission_enabled = true
	foam_mat.emission = Color(0.9, 1.0, 1.0)
	foam_mat.emission_energy_multiplier = 0.8
	foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bore_foam = MeshInstance3D.new()
	_bore_foam.name = "BoreFoamCrest"
	_bore_foam.material_override = foam_mat
	_bore_root.add_child(_bore_foam)

## Rebuilds the bore wall so it spans the full local river width and follows the spline curvature.
func _rebuild_bore_geometry(bore_s: float) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam: SurfaceTool = SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 28
	var rows: int = 6
	var half_band: float = ThamesRiverFlowField.BORE_BAND_M * 0.5
	var crest_h: float = ThamesRiverFlowField.BORE_CREST_HEIGHT
	var grid: Array = []
	for j: int in range(rows + 1):
		var v: float = float(j) / float(rows)   # 0 = upstream foot, 1 = downstream tail
		var ds: float = lerpf(-half_band, half_band, v)
		var prof: float = 0.5 * (1.0 + cos(PI * ds / half_band))
		# Steeper upstream face, trailing foam behind the crest.
		# Visual wall exaggerated (x1.45) with a steep upstream face so it reads as a wall of water.
		var hgt: float = crest_h * 1.45 * pow(prof, 0.45 if ds < 0.0 else 1.1)
		var row: Array = []
		for i: int in range(cols + 1):
			var lat: float = lerpf(-1.02, 1.02, float(i) / float(cols))
			# Sweeping curve: the middle of the wave leads slightly upstream.
			var curve: float = -2.2 * (1.0 - lat * lat)
			var p: Vector3 = flow_field.point_at(bore_s + ds + curve, lat)
			var ripple: float = 0.12 * sin(float(i) * 1.7 + v * 5.0)
			row.append(Vector3(p.x, hgt + ripple * prof - 0.15, p.z))
		grid.append(row)
	for j: int in range(rows):
		for i: int in range(cols):
			var a: Vector3 = grid[j][i]
			var b: Vector3 = grid[j][i + 1]
			var c: Vector3 = grid[j + 1][i]
			var d: Vector3 = grid[j + 1][i + 1]
			for tri: Array in [[a, c, b], [b, c, d]]:
				for vtx: Vector3 in tri:
					var shade: float = clampf(vtx.y / crest_h, 0.0, 1.0)
					st.set_color(Color(0.35 + 0.65 * shade, 0.8 + 0.2 * shade, 0.9 + 0.1 * shade, 0.55 + 0.4 * shade))
					st.add_vertex(vtx)
	# Foam cap along the crest line + churning foam skirt on the upstream face
	var crest_row: Array = grid[rows / 2]
	for i: int in range(cols):
		var a2: Vector3 = crest_row[i]
		var b2: Vector3 = crest_row[i + 1]
		var up_a: Vector3 = a2 + Vector3(0.0, 0.35, 0.0)
		var up_b: Vector3 = b2 + Vector3(0.0, 0.35, 0.0)
		for vtx2: Vector3 in [a2, up_a, b2, b2, up_a, up_b]:
			foam.set_color(Color.WHITE)
			foam.add_vertex(vtx2 + Vector3(0.0, -0.25, 0.0))
	st.generate_normals()
	foam.generate_normals()
	_bore_mesh.mesh = st.commit()
	_bore_foam.mesh = foam.commit()
	_bore_built_s = bore_s

## Positions / animates the Tidal Bore Wave for the current simulation tick.
func update_tidal_bore(tick: int, time_sec: float) -> void:
	if flow_field == null:
		return
	if _bore_root == null:
		_build_tidal_bore()
	var bs: float = flow_field.bore_s_at_tick(tick)
	if absf(bs - _bore_built_s) > 1.5 or _bore_mesh.mesh == null:
		_rebuild_bore_geometry(bs)
	# Slide the built geometry along the spline between rebuilds.
	var shift: float = bs - _bore_built_s
	var t: Vector3 = flow_field.tangent_at_s(bs)
	_bore_root.position = t * shift + Vector3(0.0, 0.08 * sin(time_sec * 5.0), 0.0)
	_bore_root.visible = bs > -30.0 and bs < flow_field.get_length() + 60.0


## v0.4.2: Mobile WebGL2 draw-call batching, shadow-caster pruning & procedural detail textures.
func _optimize_and_batch_v042() -> void:
	var grass_tex: ImageTexture = SceneryTextures.get_grass_detail()
	var masonry_tex: ImageTexture = SceneryTextures.get_masonry_detail()

	for no_sh_name: String in ["Water", "Embankments", "ShallowSandbars", "ShallowPebbles", "TidalBoreWave"]:
		var n: Node = get_node_or_null(no_sh_name)
		if n != null:
			MeshBatcher.disable_shadows_recursive(n)

	var banks_mi: MeshInstance3D = get_node_or_null("Embankments") as MeshInstance3D
	if banks_mi != null:
		banks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bm: StandardMaterial3D = banks_mi.material_override as StandardMaterial3D
		if bm != null:
			bm.albedo_texture = grass_tex
			bm.uv1_scale = Vector3(14.0, 14.0, 14.0)
	var walls_mi: MeshInstance3D = get_node_or_null("ThamesWalls") as MeshInstance3D
	if walls_mi != null:
		var wm: StandardMaterial3D = walls_mi.material_override as StandardMaterial3D
		if wm != null:
			wm.albedo_texture = masonry_tex
			wm.uv1_scale = Vector3(8.0, 2.0, 8.0)

	# Batch Hammersmith Bridge (Bridge2: 228 meshes -> 1-2 batched meshes).
	var b2: Node3D = get_node_or_null("Bridge2") as Node3D
	if b2 != null:
		MeshBatcher.batch_subtree(b2, {
			"batch_prefix": "Bridge2Batched",
			"detail_texture": masonry_tex,
			"uv_scale": Vector3(2.0, 2.0, 2.0),
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		})

	# Batch ThamesRiversideScenery while preserving HarrodsDepository contract nodes & MultiMesh trees.
	var scenery: Node3D = get_node_or_null("ThamesRiversideScenery") as Node3D
	if scenery != null:
		var harrods: Node3D = scenery.get_node_or_null("HarrodsDepository") as Node3D
		if harrods != null:
			for hsub: String in ["HarrodsTerracottaWing", "HarrodsCreamWing", "HarrodsQuay"]:
				var hn: Node3D = harrods.get_node_or_null(hsub) as Node3D
				if hn != null:
					MeshBatcher.batch_subtree(hn, {
						"batch_prefix": hsub + "Batched",
						"detail_texture": masonry_tex,
						"uv_scale": Vector3(2.5, 2.5, 2.5),
						"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
					})
			for tsub: String in ["HarrodsTurretInner", "HarrodsTurretFarRight"]:
				var tn: Node3D = harrods.get_node_or_null(tsub) as Node3D
				if tn != null:
					MeshBatcher.batch_subtree(tn, {
						"preserve_names": ["CupolaDome", "Flagpole"],
						"batch_prefix": tsub + "Batched",
						"detail_texture": masonry_tex,
						"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
					})
		MeshBatcher.batch_subtree(scenery, {
			"preserve_names": ["HarrodsDepository", "ThamesTreeTrunks", "LondonPlaneTrees", "WeepingWillows"],
			"keep_empty_names": ["PutneyBoathouse_0", "ChiswickMall_0"],
			"batch_prefix": "SceneryBatched",
			"detail_texture": masonry_tex,
			"uv_scale": Vector3(2.0, 2.0, 2.0),
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		})
		var trunks: Node = scenery.get_node_or_null("ThamesTreeTrunks")
		if trunks != null:
			MeshBatcher.disable_shadows_recursive(trunks)

	# Batch arches, finish banner & jump ramps.
	for child: Node in get_children():
		if not (child is Node3D):
			continue
		var cn: String = child.name
		if cn == "Section2Arch" or cn == "Section3Arch" or cn == "FinishBanner" or cn.begins_with("JumpRamp_"):
			MeshBatcher.batch_subtree(child as Node3D, {
				"batch_prefix": cn + "Batched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
			MeshBatcher.disable_shadows_recursive(child)

	# Pack all PowerUpBuoys into ONE MultiMeshInstance3D (13+ nodes -> 1 draw call).
	_buoy_base_pos.clear()
	_buoy_mmi = _pack_prop_list_to_multimesh(_buoy_nodes, _buoy_base_pos, "PowerUpBuoysMMI")
	_buoy_nodes.clear()
	_buoy_cores.clear()

	# Pack all RiverMines into ONE MultiMeshInstance3D (10+ nodes -> 1 draw call).
	_mine_base_pos.clear()
	_mine_mmi = _pack_prop_list_to_multimesh(_mine_nodes, _mine_base_pos, "RiverMinesMMI")
	_mine_nodes.clear()

func _pack_prop_list_to_multimesh(nodes: Array[Node3D], out_positions: Array[Vector3], mmi_name: String) -> MultiMeshInstance3D:
	if nodes.is_empty():
		return null
	# Build a single prototype ArrayMesh from the first node (at origin).
	var proto_node: Node3D = nodes[0]
	var proto_pos: Vector3 = proto_node.position
	proto_node.position = Vector3.ZERO
	proto_node.rotation = Vector3.ZERO
	var created: Array[MeshInstance3D] = MeshBatcher.batch_subtree(proto_node, {
		"batch_prefix": mmi_name + "Proto",
		"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	})
	proto_node.position = proto_pos
	if created.is_empty() or created[0].mesh == null:
		return null
	# Merge all created proto surfaces into one ArrayMesh if multiple buckets exist, or use primary.
	var proto_mesh: ArrayMesh = created[0].mesh as ArrayMesh
	var proto_mat: Material = created[0].material_override
	for k: int in range(1, created.size()):
		var extra: MeshInstance3D = created[k]
		if extra.mesh != null and extra.mesh.get_surface_count() > 0:
			var arr: Array = extra.mesh.surface_get_arrays(0)
			var sidx: int = proto_mesh.get_surface_count()
			proto_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			if extra.material_override != null:
				proto_mesh.surface_set_material(sidx, extra.material_override)
	if proto_mat != null:
		proto_mesh.surface_set_material(0, proto_mat)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = proto_mesh
	mm.instance_count = nodes.size()
	for i: int in range(nodes.size()):
		var p: Vector3 = nodes[i].position
		out_positions.append(p)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		remove_child(nodes[i])
		nodes[i].free()

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = mmi_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi
