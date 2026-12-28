## Mountain Torrent 3D procedural alpine gorge & whitewater mesh builder (v0.5.5, src/river/).
## Builds the steep narrow elevation-following water ribbon (with darker-blue fast current tongues),
## alpine granite gorge walls & snow-dusted cliffs, batched low-poly pine trees, mid-stream boulders
## with waterline foam collars, signature fallen pine tree trunks, swirling circular eddy discs,
## raised curling whitewater standing waves, section gates, finish arch, ramps, buoys & mines.
class_name MountainRiverMesh
extends Node3D

const WATER_SHADER_PATH: String = "res://shaders/river_water.gdshader"
const WATERFALL_SHADER_PATH: String = "res://shaders/waterfall.gdshader"
const WHIRLPOOL_SHADER_PATH: String = "res://shaders/whirlpool.gdshader"

const ROW_STEP: float = 3.0
const WATER_COLS: int = 14
const BANK_WALL_HEIGHT: float = 2.0
const CLIFF_MID_HEIGHT: float = 14.0
const CLIFF_TOP_HEIGHT: float = 30.0
const CLIFF_OUTER_W: float = 28.0

var flow_field: MountainRiverFlowField = null
var water_material: ShaderMaterial = null
var water_mesh_instance: MeshInstance3D = null

var _buoy_nodes: Dictionary = {}
var _mine_nodes: Dictionary = {}
var _buoy_mmi: MultiMeshInstance3D = null
var _buoy_keys: Array = []
var _buoy_base_pos: Array[Vector3] = []
var _mine_mmi: MultiMeshInstance3D = null
var _mine_keys: Array = []
var _mine_base_pos: Array[Vector3] = []
var _eddy_spinners: Array[Dictionary] = []

func build(field: MountainRiverFlowField) -> void:
	flow_field = field
	for c: Node in get_children():
		c.queue_free()
	_buoy_nodes.clear()
	_mine_nodes.clear()
	_eddy_spinners.clear()

	_build_water()
	_build_shallow_beds()
	_build_alpine_gorge()
	_build_pine_trees()
	_build_midstream_boulders()
	_build_fallen_trees()
	_build_eddies()
	_build_standing_waves()
	_build_section_arches()
	_build_finish()
	_build_jump_ramps()
	_build_powerup_buoys()
	_build_river_mines()
	_optimize_and_batch()
	apply_quality_detail()

func apply_quality_detail() -> void:
	if water_material != null:
		water_material.set_shader_parameter(&"water_detail", float(QualitySettings.current_preset))

func set_water_detail(detail: float) -> void:
	if water_material != null:
		water_material.set_shader_parameter(&"water_detail", clampf(detail, 0.0, 2.0))

func _rows() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var length: float = flow_field.get_length()
	var s: float = 0.0
	var waves: Array = flow_field.get_standing_waves()
	while s < length:
		out.append(s)
		var step: float = ROW_STEP
		for sw: Dictionary in waves:
			if absf(s - float(sw["s"])) <= float(sw["half_len"]) + 4.0:
				step = 1.5
				break
		s += step
	out.append(length)
	return out

func _frame(s: float) -> Array:
	var center: Vector3 = flow_field.point_at(s, 0.0)
	var tan_v: Vector3 = flow_field.tangent_at_s(s)
	var right: Vector3 = Vector3.UP.cross(tan_v).normalized()
	var hw: float = flow_field.half_width_at_s(s)
	return [center, tan_v, right, hw]

static func _mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

static func _vcol_mat(roughness: float = 0.88) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add_mesh(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi

func _place(node: Node3D, s: float, signed_lat: float, y_offset: float) -> void:
	var f: Array = _frame(s)
	var center: Vector3 = f[0]
	var tan_v: Vector3 = f[1]
	var right: Vector3 = f[2]
	var hw: float = f[3]
	node.position = center + right * (signed_lat * hw) + Vector3(0.0, y_offset, 0.0)
	node.rotation.y = atan2(-tan_v.x, -tan_v.z)

func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _make_boulder_mesh(seed_val: int, radius: float, scale_v: Vector3 = Vector3.ONE) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 5
	var segs: int = 8
	var verts: Array[Vector3] = []
	for r: int in range(rings + 1):
		var phi: float = PI * float(r) / float(rings)
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		for g: int in range(segs):
			var theta: float = TAU * float(g) / float(segs)
			var n: Vector3 = Vector3(sin_p * cos(theta), cos_p, sin_p * sin(theta))
			var h1: float = sin(n.x * 3.1 + float(seed_val) * 1.7) * cos(n.z * 2.9 - float(seed_val) * 0.9)
			var h2: float = sin(n.y * 4.3 + n.x * 2.1 + float(seed_val))
			var rad: float = radius * (0.88 + 0.16 * h1 + 0.08 * h2)
			var p: Vector3 = n * rad * scale_v
			if p.y < -radius * 0.35:
				p.y = -radius * 0.35
			verts.append(p)
	for r: int in range(rings):
		for g: int in range(segs):
			var gn: int = (g + 1) % segs
			var i00: int = r * segs + g
			var i10: int = r * segs + gn
			var i01: int = (r + 1) * segs + g
			var i11: int = (r + 1) * segs + gn
			st.add_vertex(verts[i00]); st.add_vertex(verts[i11]); st.add_vertex(verts[i10])
			st.add_vertex(verts[i00]); st.add_vertex(verts[i01]); st.add_vertex(verts[i11])
	st.generate_normals()
	return st.commit()

func _strip_indices(st: SurfaceTool, base: int, row_count: int, prof: int, flip: bool) -> void:
	for r: int in range(row_count - 1):
		for k: int in range(prof - 1):
			var i00: int = base + r * prof + k
			var i10: int = i00 + 1
			var i01: int = base + (r + 1) * prof + k
			var i11: int = i01 + 1
			if flip:
				st.add_index(i00); st.add_index(i11); st.add_index(i10)
				st.add_index(i00); st.add_index(i01); st.add_index(i11)
			else:
				st.add_index(i00); st.add_index(i10); st.add_index(i11)
				st.add_index(i00); st.add_index(i11); st.add_index(i01)

# --- Water Ribbon (darker-blue fast current tongues) --------------------------

func _build_water() -> void:
	var rows: PackedFloat32Array = _rows()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var waves: Array = flow_field.get_standing_waves()
	var cols_plus: int = WATER_COLS + 1

	for r: int in range(rows.size()):
		var s: float = rows[r]
		var f: Array = _frame(s)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		var wave_boost: float = 0.0
		for sw: Dictionary in waves:
			var ds_w: float = absf(s - float(sw["s"]))
			var hl: float = float(sw["half_len"])
			if ds_w < hl:
				wave_boost = maxf(wave_boost, 0.5 + 0.5 * cos(PI * (ds_w / hl)))
		for c: int in range(cols_plus):
			var lat: float = lerpf(-1.0, 1.0, float(c) / float(WATER_COLS))
			var pos: Vector3 = center + right * (lat * hw)
			var sample: RiverSample = flow_field.sample_at(pos)
			var speed_ratio: float = maxf(sample.flow_velocity.dot(sample.tangent), 0.0) / MountainRiverFlowField.BASE_FLOW
			var turb_vis: float = clampf(sample.turbulence + 0.35 * wave_boost, 0.0, 1.0)
			var wy: float = center.y + 0.32 * wave_boost
			st.set_color(Color(clampf(speed_ratio / 2.35, 0.0, 1.0), turb_vis, sample.shallow_factor, 1.0))
			st.set_uv(Vector2(lat, s))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(pos.x, wy, pos.z))

	for r: int in range(rows.size() - 1):
		for c: int in range(WATER_COLS):
			var i00: int = r * cols_plus + c
			var i10: int = i00 + 1
			var i01: int = (r + 1) * cols_plus + c
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)

	st.generate_normals()
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(WATER_SHADER_PATH)
	# Keep the v0.5.0+ darker-blue fast current colour convention in a crisp alpine palette
	mat.set_shader_parameter(&"eddy_color", Color(0.28, 0.72, 0.80))
	mat.set_shader_parameter(&"mid_color", Color(0.12, 0.52, 0.70))
	mat.set_shader_parameter(&"deep_color", Color(0.03, 0.24, 0.52))
	mat.set_shader_parameter(&"fast_color", Color(0.01, 0.08, 0.30))
	mat.set_shader_parameter(&"foam_start", 0.74)
	mat.set_shader_parameter(&"flow_speed_scale", 1.75)
	water_material = mat
	water_mesh_instance = _add_mesh("WaterMesh", st.commit(), mat)

# --- Rocky Alpine Gorge Cliffs & Snow-Dusted Rim ------------------------------

func _build_alpine_gorge() -> void:
	var rows: PackedFloat32Array = _rows()
	var rock_st: SurfaceTool = SurfaceTool.new()
	rock_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var peak_st: SurfaceTool = SurfaceTool.new()
	peak_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for side: float in [-1.0, 1.0]:
		var base_r: int = 0 if side < 0.0 else rows.size() * 4
		var base_p: int = 0 if side < 0.0 else rows.size() * 3
		for r: int in range(rows.size()):
			var s: float = rows[r]
			var f: Array = _frame(s)
			var center: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			var out_v: Vector3 = right * side
			var wobble: float = sin(s * 0.055 + side * 1.9) * 3.0 + cos(s * 0.14) * 1.5
			var shade: float = 0.88 + 0.16 * sin(s * 0.09 + side * 2.1)

			var b0: Vector3 = center + out_v * (hw - 0.5) + Vector3(0.0, -2.2, 0.0)
			var b1: Vector3 = center + out_v * (hw + 0.5) + Vector3(0.0, 1.15, 0.0)
			var b2: Vector3 = center + out_v * (hw + 2.4) + Vector3(0.0, BANK_WALL_HEIGHT + 3.2, 0.0)
			var b3: Vector3 = center + out_v * (hw + 6.5 + wobble * 0.4) + Vector3(0.0, CLIFF_MID_HEIGHT + wobble * 0.5, 0.0)

			var wet_granite: Color = Color(0.14, 0.16, 0.19) * shade
			var dark_slate: Color = Color(0.24, 0.27, 0.31) * shade
			var cool_granite: Color = Color(0.38, 0.41, 0.45) * shade
			var alpine_moss: Color = Color(0.28, 0.38, 0.26) * shade
			rock_st.set_color(wet_granite); rock_st.add_vertex(b0)
			rock_st.set_color(dark_slate); rock_st.add_vertex(b1)
			rock_st.set_color(cool_granite); rock_st.add_vertex(b2)
			rock_st.set_color(alpine_moss); rock_st.add_vertex(b3)

			var p0: Vector3 = b3
			var p1: Vector3 = center + out_v * (hw + 14.5 + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + wobble * 1.1, 0.0)
			var p2: Vector3 = center + out_v * (hw + CLIFF_OUTER_W + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + 5.0 + wobble * 0.7, 0.0)
			var slope_rock: Color = Color(0.46, 0.49, 0.53) * shade
			var snow_blend: float = clampf((center.y - 30.0) / 55.0, 0.15, 0.92)
			var ridge_col: Color = Color(0.56, 0.59, 0.63).lerp(Color(0.90, 0.94, 0.98), snow_blend * 0.65)
			var snow_cap: Color = Color(0.76, 0.80, 0.86).lerp(Color(0.95, 0.98, 1.0), snow_blend)
			peak_st.set_color(slope_rock); peak_st.add_vertex(p0)
			peak_st.set_color(ridge_col); peak_st.add_vertex(p1)
			peak_st.set_color(snow_cap); peak_st.add_vertex(p2)

		var flip: bool = side < 0.0
		_strip_indices(rock_st, base_r, rows.size(), 4, flip)
		_strip_indices(peak_st, base_p, rows.size(), 3, flip)

	rock_st.generate_normals()
	peak_st.generate_normals()
	_add_mesh("GraniteWalls", rock_st.commit(), _vcol_mat(0.86))
	_add_mesh("AlpineCliffs", peak_st.commit(), _vcol_mat(0.90))

	# Scatter weathered granite bank boulders along the waterline
	var boulders_root: Node3D = Node3D.new()
	boulders_root.name = "BankBoulders"
	add_child(boulders_root)
	var wet_mat: StandardMaterial3D = _mat(Color(0.20, 0.22, 0.26), 0.58)
	var dry_mat: StandardMaterial3D = _mat(Color(0.42, 0.45, 0.49), 0.88)
	var s_b: float = 28.0
	var b_idx: int = 0
	var length: float = flow_field.get_length()
	while s_b < length - 30.0:
		var f: Array = _frame(s_b)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		for side: float in [-1.0, 1.0]:
			var mi: MeshInstance3D = MeshInstance3D.new()
			var rad: float = 1.4 + float((b_idx * 5 + int(side > 0.0)) % 4) * 0.45
			mi.mesh = _make_boulder_mesh(b_idx * 17 + int(side > 0.0), rad, Vector3(1.2, 0.85, 1.1))
			mi.position = center + right * (side * (hw + 0.75 + sin(float(b_idx)) * 0.4)) + Vector3(0.0, 0.4, 0.0)
			mi.rotation.y = float(b_idx) * 1.41 + side
			mi.material_override = wet_mat if (b_idx % 2 == 0) else dry_mat
			boulders_root.add_child(mi)
		s_b += 46.0
		b_idx += 1

# --- Low-Poly Alpine Pine Trees (batched) -------------------------------------

func _build_pine_trees() -> void:
	var root: Node3D = Node3D.new()
	root.name = "PineTrees"
	add_child(root)

	var trunk_mat: StandardMaterial3D = _mat(Color(0.32, 0.21, 0.13), 0.92)
	var pine_dark: StandardMaterial3D = _mat(Color(0.09, 0.28, 0.16), 0.86)
	var pine_mid: StandardMaterial3D = _mat(Color(0.14, 0.36, 0.20), 0.86)

	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.22; trunk_mesh.bottom_radius = 0.36; trunk_mesh.height = 3.2
	trunk_mesh.radial_segments = 6; trunk_mesh.rings = 1

	var cone_low: CylinderMesh = CylinderMesh.new()
	cone_low.top_radius = 0.12; cone_low.bottom_radius = 2.1; cone_low.height = 4.6
	cone_low.radial_segments = 6; cone_low.rings = 1

	var cone_top: CylinderMesh = CylinderMesh.new()
	cone_top.top_radius = 0.05; cone_top.bottom_radius = 1.45; cone_top.height = 3.8
	cone_top.radial_segments = 6; cone_top.rings = 1

	var s_t: float = 22.0
	var idx: int = 0
	var length: float = flow_field.get_length()
	while s_t < length - 20.0:
		var f: Array = _frame(s_t)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		for side: float in [-1.0, 1.0]:
			# Place trees on the bank ledge and upper rocky shelf
			var tier: int = (idx + (1 if side > 0.0 else 0)) % 2
			var out_d: float = hw + (3.8 if tier == 0 else 8.8) + sin(float(idx) * 2.3 + side) * 1.1
			var base_y: float = 3.8 if tier == 0 else 11.2
			var sc: float = 0.85 + float((idx * 3 + tier) % 4) * 0.18
			var p: Vector3 = center + right * (side * out_d) + Vector3(0.0, base_y, 0.0)
			var rot_y: float = float(idx) * 1.17 + side

			var tr: MeshInstance3D = MeshInstance3D.new()
			tr.mesh = trunk_mesh
			tr.position = p + Vector3(0.0, 1.4 * sc, 0.0)
			tr.scale = Vector3.ONE * sc
			tr.material_override = trunk_mat
			root.add_child(tr)

			var c1: MeshInstance3D = MeshInstance3D.new()
			c1.mesh = cone_low
			c1.position = p + Vector3(0.0, 4.0 * sc, 0.0)
			c1.rotation.y = rot_y
			c1.scale = Vector3.ONE * sc
			c1.material_override = pine_dark if (idx % 2 == 0) else pine_mid
			root.add_child(c1)

			var c2: MeshInstance3D = MeshInstance3D.new()
			c2.mesh = cone_top
			c2.position = p + Vector3(0.0, 6.7 * sc, 0.0)
			c2.rotation.y = rot_y + 0.5
			c2.scale = Vector3.ONE * sc
			c2.material_override = pine_mid if (idx % 2 == 0) else pine_dark
			root.add_child(c2)
		s_t += 26.0
		idx += 1

# --- Mid-Stream Boulders (solid hazards with whitewater foam collars) ---------

func _build_midstream_boulders() -> void:
	var root: Node3D = Node3D.new()
	root.name = "RiverBoulders"
	add_child(root)

	var rock_a: StandardMaterial3D = _mat(Color(0.50, 0.53, 0.57), 0.78)
	var rock_b: StandardMaterial3D = _mat(Color(0.40, 0.43, 0.48), 0.72)
	var foam_mat: StandardMaterial3D = _mat(Color(0.92, 0.97, 1.0), 0.40)

	for b: Dictionary in flow_field.get_river_boulders():
		var idx: int = int(b["index"])
		var pos: Vector3 = b["pos"]
		var rad: float = float(b["radius"])
		var bh: float = float(b["height"])

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Boulder_%d" % idx
		mi.mesh = _make_boulder_mesh(5500 + idx * 23, rad, Vector3(1.0, bh / maxf(rad, 0.5) * 0.72, 1.0))
		mi.position = pos + Vector3(0.0, bh * 0.25, 0.0)
		mi.rotation.y = float(idx) * 1.13
		mi.material_override = rock_a if (idx % 2 == 0) else rock_b
		root.add_child(mi)

		# Crisp whitewater foam collar ring at the waterline so rocks read clearly from upstream
		var collar: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = rad * 1.16
		cm.bottom_radius = rad * 1.24
		cm.height = 0.22
		cm.radial_segments = 12
		cm.rings = 1
		collar.mesh = cm
		collar.position = pos + Vector3(0.0, 0.06, 0.0)
		collar.material_override = foam_mat
		root.add_child(collar)

# --- Signature Fallen Pine Trees ----------------------------------------------

func _build_fallen_trees() -> void:
	var root: Node3D = Node3D.new()
	root.name = "FallenTrees"
	add_child(root)

	var bark_mat: StandardMaterial3D = _mat(Color(0.54, 0.36, 0.21), 0.86)
	var wood_cut: StandardMaterial3D = _mat(Color(0.62, 0.48, 0.30), 0.85)
	var pine_fol: StandardMaterial3D = _mat(Color(0.17, 0.46, 0.22), 0.82)

	for ft: Dictionary in flow_field.get_fallen_trees():
		var idx: int = int(ft["index"])
		var holder: Node3D = Node3D.new()
		holder.name = "FallenTree_%d" % idx
		var center: Vector3 = ft["pos"]
		var axis: Vector3 = ft["axis"]
		var half_len: float = float(ft["half_len"])
		var rad: float = float(ft["radius"])

		holder.position = center + Vector3(0.0, rad * 0.65, 0.0)
		# Orient local +X along the trunk axis
		var normal: Vector3 = Vector3.UP.cross(axis).normalized()
		holder.basis = Basis(axis, Vector3.UP, normal)
		root.add_child(holder)

		# Main trunk cylinder lying along local X
		var trunk: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = rad * 0.62
		cm.bottom_radius = rad * 1.05
		cm.height = half_len * 2.0
		cm.radial_segments = 10
		cm.rings = 1
		trunk.mesh = cm
		trunk.rotation.z = -PI * 0.5
		trunk.material_override = bark_mat
		holder.add_child(trunk)

		# Snapped root flare on the bank end (-half_len)
		var flare: MeshInstance3D = MeshInstance3D.new()
		var fm: CylinderMesh = CylinderMesh.new()
		fm.top_radius = rad * 1.05
		fm.bottom_radius = rad * 1.85
		fm.height = 1.6
		fm.radial_segments = 8
		fm.rings = 1
		flare.mesh = fm
		flare.position = Vector3(-half_len - 0.5, 0.3, 0.0)
		flare.rotation.z = -PI * 0.5
		flare.material_override = wood_cut
		holder.add_child(flare)

		# Protruding limbs + pine foliage tufts along the outer half of the trunk
		var branch_mesh: CylinderMesh = CylinderMesh.new()
		branch_mesh.top_radius = 0.09; branch_mesh.bottom_radius = 0.24; branch_mesh.height = 3.2
		branch_mesh.radial_segments = 6; branch_mesh.rings = 1
		var foliage_mesh: CylinderMesh = CylinderMesh.new()
		foliage_mesh.top_radius = 0.15; foliage_mesh.bottom_radius = 1.35; foliage_mesh.height = 2.6
		foliage_mesh.radial_segments = 6; foliage_mesh.rings = 1

		for b_i: int in range(4):
			var bx: float = lerpf(-half_len * 0.25, half_len * 0.85, float(b_i) / 3.0)
			var b_ang: float = (0.45 if b_i % 2 == 0 else -0.55)
			var br: MeshInstance3D = MeshInstance3D.new()
			br.mesh = branch_mesh
			br.position = Vector3(bx, 1.15, b_ang * 1.4)
			br.rotation = Vector3(b_ang * 0.9, 0.0, -0.45)
			br.material_override = bark_mat
			holder.add_child(br)

			var fol: MeshInstance3D = MeshInstance3D.new()
			fol.mesh = foliage_mesh
			fol.position = Vector3(bx + 0.6, 2.0, b_ang * 2.1)
			fol.rotation = Vector3(b_ang * 0.8, float(b_i), -0.65)
			fol.material_override = pine_fol
			holder.add_child(fol)

# --- Trapping Eddies (swirling circular water & orbiting foam flecks) ---------

func _make_eddy_disc_mesh(radius: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 10
	var segs: int = 28
	for r: int in range(rings + 1):
		var rn: float = float(r) / float(rings)
		var rad: float = rn * radius * 1.15
		var y: float = -0.14 * (1.0 - rn) + 0.08
		for g: int in range(segs + 1):
			var ang: float = TAU * float(g) / float(segs)
			var x: float = cos(ang) * rad
			var z: float = sin(ang) * rad
			st.set_uv(Vector2(0.5 + 0.5 * cos(ang) * rn, 0.5 + 0.5 * sin(ang) * rn))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, y, z))
	var stride: int = segs + 1
	for r: int in range(rings):
		for g: int in range(segs):
			var i00: int = r * stride + g
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + g
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)
	return st.commit()

func _build_eddies() -> void:
	var root: Node3D = Node3D.new()
	root.name = "EddyPools"
	add_child(root)

	var eddy_shader: Shader = load(WHIRLPOOL_SHADER_PATH) as Shader
	var fleck_mat: StandardMaterial3D = _mat(Color(0.95, 0.99, 1.0), 0.30)

	for ed: Dictionary in flow_field.get_eddies():
		var idx: int = int(ed["index"])
		var rad: float = float(ed["radius"])
		var spin_dir: float = float(ed["spin_dir"])

		var holder: Node3D = Node3D.new()
		holder.name = "Eddy_%d" % idx
		holder.position = ed["pos"]
		root.add_child(holder)

		var disc_mi: MeshInstance3D = MeshInstance3D.new()
		disc_mi.name = "EddySwirl"
		disc_mi.mesh = _make_eddy_disc_mesh(rad)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = eddy_shader
		mat.set_shader_parameter(&"spin_dir", spin_dir)
		mat.set_shader_parameter(&"spin_speed", 1.85)
		disc_mi.material_override = mat
		holder.add_child(disc_mi)

		# Orbiting whitewater foam flecks so the circular trapping motion is unmistakable
		var spin_group: Node3D = Node3D.new()
		spin_group.name = "EddyFlecks"
		holder.add_child(spin_group)
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.22; sm.height = 0.12
		sm.radial_segments = 6; sm.rings = 3
		for fl_i: int in range(10):
			var fl: MeshInstance3D = MeshInstance3D.new()
			fl.mesh = sm
			fl.scale = Vector3(2.4, 0.5, 0.9)
			fl.material_override = fleck_mat
			var rn: float = 0.34 + (float(fl_i) / 10.0) * 0.54
			var ang: float = float(fl_i) * 2.15
			var orbit_r: float = rn * rad
			fl.position = Vector3(cos(ang) * orbit_r, 0.12, sin(ang) * orbit_r)
			fl.rotation.y = -ang + (PI * 0.5 if spin_dir >= 0.0 else -PI * 0.5)
			spin_group.add_child(fl)
		_eddy_spinners.append({"node": spin_group, "omega": spin_dir * 1.9})

# --- Standing Waves (raised curling whitewater ridges across the channel) -----

func _make_curling_wave_mesh(half_w: float, half_len: float, crest_h: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 16
	var rows: int = 10
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		# v=0 upstream entry (+z in local space where -z is downstream), v=1 downstream exit
		var z: float = lerpf(half_len, -half_len, v)
		# Asymmetric curling wave profile: steep upstream face, foaming crest at v~0.58, boiling trough
		var hump: float = sin(v * PI)
		var curl_y: float = crest_h * pow(hump, 0.85) * (0.75 + 0.35 * sin(v * PI * 1.4))
		# Slight upstream curl overhang near the crest
		var curl_z: float = 0.55 * sin(clampf((v - 0.35) / 0.35, 0.0, 1.0) * PI)
		for c: int in range(cols + 1):
			var u: float = float(c) / float(cols)
			var lat: float = u * 2.0 - 1.0
			var edge: float = clampf(1.0 - pow(absf(lat), 4.0), 0.0, 1.0)
			var chop: float = 0.12 * sin(lat * 9.0) * hump
			var x: float = lat * half_w
			var y: float = (curl_y + chop) * (0.35 + 0.65 * edge) - 0.04
			st.set_uv(Vector2(u * 2.2, 1.0 - v))
			st.set_color(Color(edge, v, 0.0, 1.0))
			st.add_vertex(Vector3(x, y, z + curl_z * edge))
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

func _build_standing_waves() -> void:
	var root: Node3D = Node3D.new()
	root.name = "StandingWaves"
	add_child(root)
	var wf_shader: Shader = load(WATERFALL_SHADER_PATH) as Shader
	var crest_foam_mat: StandardMaterial3D = _mat(Color(0.96, 0.99, 1.0), 0.30)

	for sw: Dictionary in flow_field.get_standing_waves():
		var idx: int = int(sw["index"])
		var hw: float = float(sw["half_w"]) * 0.94
		var hl: float = float(sw["half_len"])
		var ch: float = float(sw["crest_height"])

		var holder: Node3D = Node3D.new()
		holder.name = "StandingWave_%d" % idx
		holder.position = sw["pos"]
		holder.rotation.y = float(sw["yaw"])
		root.add_child(holder)

		var wave_mi: MeshInstance3D = MeshInstance3D.new()
		wave_mi.name = "WaveRidge"
		wave_mi.mesh = _make_curling_wave_mesh(hw, hl, ch)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = wf_shader
		mat.set_shader_parameter(&"flow_speed", 3.2)
		mat.set_shader_parameter(&"opacity", 0.94)
		wave_mi.material_override = mat
		holder.add_child(wave_mi)

		# Frothy whitewater crest bar along the lip so it stands out from afar
		var lip: MeshInstance3D = MeshInstance3D.new()
		var lm: CylinderMesh = CylinderMesh.new()
		lm.top_radius = 0.28; lm.bottom_radius = 0.34; lm.height = hw * 1.84
		lm.radial_segments = 8; lm.rings = 1
		lip.mesh = lm
		lip.position = Vector3(0.0, ch * 0.88, 0.15)
		lip.rotation.z = PI * 0.5
		lip.material_override = crest_foam_mat
		holder.add_child(lip)

# --- Gates, Finish, Ramps, Buoys, Mines, Shallows -----------------------------

func _arch_gate(gate_name: String, s: float, color: Color) -> Node3D:
	var g: Node3D = Node3D.new()
	g.name = gate_name
	add_child(g)
	_place(g, s, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(s)
	var mat: StandardMaterial3D = _mat(color, 0.4)
	var white: StandardMaterial3D = _mat(Color(0.98, 0.98, 0.98), 0.4)
	for side: float in [-1.0, 1.0]:
		_box(g, Vector3(1.1, 10.0, 1.1), Vector3(side * (hw + 1.3), 5.0, 0.0), mat)
	_box(g, Vector3((hw + 1.8) * 2.0, 1.3, 0.9), Vector3(0.0, 9.6, 0.0), mat)
	_box(g, Vector3((hw + 1.1) * 2.0, 0.42, 1.05), Vector3(0.0, 9.6, 0.0), white)
	return g

func _build_section_arches() -> void:
	var cfg: CourseConfig = flow_field.make_course_config()
	var colors: Array[Color] = [Color(0.14, 0.66, 0.52), Color(0.92, 0.46, 0.14)]
	for i: int in range(cfg.section_boundaries_s.size()):
		_arch_gate("SectionGate_%d" % (i + 1), cfg.section_boundaries_s[i], colors[i % colors.size()])

func _checkered_texture() -> ImageTexture:
	var img: Image = Image.create(16, 4, false, Image.FORMAT_RGBA8)
	for y: int in range(4):
		for x: int in range(16):
			var black: bool = ((x + y) % 2) == 0
			img.set_pixel(x, y, Color(0.07, 0.07, 0.09) if black else Color(0.98, 0.98, 0.98))
	return ImageTexture.create_from_image(img)

func _build_finish() -> void:
	var s: float = flow_field.get_length() - 8.0
	var g: Node3D = Node3D.new()
	g.name = "FinishLine"
	add_child(g)
	_place(g, s, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(s)
	var pillar_mat: StandardMaterial3D = _mat(Color(0.95, 0.78, 0.12), 0.35)
	for side: float in [-1.0, 1.0]:
		_box(g, Vector3(1.3, 11.5, 1.3), Vector3(side * (hw + 1.4), 5.75, 0.0), pillar_mat)
	var check_mat: StandardMaterial3D = StandardMaterial3D.new()
	check_mat.albedo_texture = _checkered_texture()
	check_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	check_mat.roughness = 0.5
	_box(g, Vector3((hw + 2.0) * 2.0, 2.4, 0.5), Vector3(0.0, 10.4, 0.0), check_mat)

func _build_jump_ramps() -> void:
	var root: Node3D = Node3D.new()
	root.name = "JumpRamps"
	add_child(root)
	var wf_shader: Shader = load(WATERFALL_SHADER_PATH) as Shader
	for ramp: Dictionary in flow_field.get_jump_ramps():
		var idx: int = int(ramp["index"])
		var hw: float = float(ramp["half_width_m"])
		var length: float = float(ramp["length_m"])
		var holder: Node3D = Node3D.new()
		holder.name = "JumpRamp_%d" % idx
		holder.position = ramp["pos"]
		holder.rotation.y = float(ramp["yaw"])
		root.add_child(holder)

		var wave_mi: MeshInstance3D = MeshInstance3D.new()
		wave_mi.name = "WeirWaterCrest"
		wave_mi.mesh = _make_curling_wave_mesh(hw * 1.1, length * 0.5, 1.1)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = wf_shader
		mat.set_shader_parameter(&"flow_speed", 2.6)
		mat.set_shader_parameter(&"opacity", 0.88)
		wave_mi.material_override = mat
		holder.add_child(wave_mi)

func _build_powerup_buoys() -> void:
	var root: Node3D = Node3D.new()
	root.name = "PowerUpBuoys"
	add_child(root)
	for buoy: Dictionary in flow_field.get_powerup_buoys():
		var idx: int = int(buoy["index"])
		var item_id: int = int(buoy["item_id"])
		var col: Color = VesselState.item_color(item_id)
		var holder: Node3D = Node3D.new()
		holder.name = "PowerUpBuoy_%d" % idx
		holder.position = buoy["pos"]
		root.add_child(holder)

		var ring_mat: StandardMaterial3D = _mat(col, 0.25)
		ring_mat.emission_enabled = true
		ring_mat.emission = col
		ring_mat.emission_energy_multiplier = 0.85

		var base_mi: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.85; cm.bottom_radius = 1.05; cm.height = 0.65
		cm.radial_segments = 10; cm.rings = 1
		base_mi.mesh = cm
		base_mi.position = Vector3(0.0, 0.25, 0.0)
		base_mi.material_override = _mat(Color(0.96, 0.96, 0.98), 0.35)
		holder.add_child(base_mi)

		var orb: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.6; sm.height = 1.2
		sm.radial_segments = 10; sm.rings = 6
		orb.mesh = sm
		orb.position = Vector3(0.0, 1.45, 0.0)
		orb.material_override = ring_mat
		holder.add_child(orb)

		_buoy_nodes[idx] = {"node": holder, "base_y": holder.position.y, "orb": orb}

func _build_river_mines() -> void:
	var root: Node3D = Node3D.new()
	root.name = "RiverMines"
	add_child(root)
	var hull_mat: StandardMaterial3D = _mat(Color(0.14, 0.15, 0.18), 0.45)
	var spike_mat: StandardMaterial3D = _mat(Color(0.95, 0.16, 0.14), 0.3)
	spike_mat.emission_enabled = true
	spike_mat.emission = Color(0.95, 0.18, 0.12)
	spike_mat.emission_energy_multiplier = 0.7

	for mine: Dictionary in flow_field.get_river_mines():
		var idx: int = int(mine["index"])
		var holder: Node3D = Node3D.new()
		holder.name = "RiverMine_%d" % idx
		holder.position = mine["pos"]
		root.add_child(holder)

		var body: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 1.0; sm.height = 2.0
		sm.radial_segments = 10; sm.rings = 6
		body.mesh = sm
		body.position = Vector3(0.0, 0.4, 0.0)
		body.material_override = hull_mat
		holder.add_child(body)

		for dir: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var sp_mi: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.04; cm.bottom_radius = 0.22; cm.height = 0.7
			cm.radial_segments = 6; cm.rings = 1
			sp_mi.mesh = cm
			sp_mi.position = Vector3(0.0, 0.4, 0.0) + dir * 1.1
			if dir != Vector3.UP:
				sp_mi.basis = Basis(Vector3.UP.cross(dir).normalized(), PI * 0.5)
			sp_mi.material_override = spike_mat
			holder.add_child(sp_mi)

		_mine_nodes[idx] = {"node": holder, "base_y": holder.position.y}

func _build_shallow_beds() -> void:
	var zones: Array[Dictionary] = flow_field.get_shallow_zones()
	if zones.is_empty():
		return
	var bed_st: SurfaceTool = SurfaceTool.new()
	bed_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_base: int = 0
	for z: Dictionary in zones:
		var s0: float = float(z["s_start"])
		var s1: float = float(z["s_end"])
		var side: float = float(z["side"])
		var lat_in: float = float(z["lat_inner"])
		var steps_s: int = maxi(int(round((s1 - s0) / 4.0)), 6)
		var cols: int = 4
		for r: int in range(steps_s + 1):
			var u: float = float(r) / float(steps_s)
			var s: float = lerpf(s0, s1, u)
			var f: Array = _frame(s)
			var center: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			for c: int in range(cols + 1):
				var v: float = float(c) / float(cols)
				var lat: float = lerpf(lat_in, 1.0, v) * side
				var pos: Vector3 = center + right * (lat * hw)
				var depth_y: float = lerpf(-0.55, -0.08, v)
				bed_st.set_color(Color(0.55, 0.53, 0.48).lerp(Color(0.68, 0.65, 0.58), v))
				bed_st.add_vertex(Vector3(pos.x, center.y + depth_y, pos.z))
		var stride: int = cols + 1
		for r: int in range(steps_s):
			for c: int in range(cols):
				var i00: int = v_base + r * stride + c
				var i10: int = i00 + 1
				var i01: int = v_base + (r + 1) * stride + c
				var i11: int = i01 + 1
				bed_st.add_index(i00); bed_st.add_index(i10); bed_st.add_index(i11)
				bed_st.add_index(i00); bed_st.add_index(i11); bed_st.add_index(i01)
		v_base += (steps_s + 1) * stride
	bed_st.generate_normals()
	_add_mesh("ShallowGravelBeds", bed_st.commit(), _vcol_mat(0.92))

# --- Prop Updates & v0.4.3-Style Draw-Call Batching ---------------------------

func update_props(time_sec: float, buoy_cooldowns: Dictionary = {}, mine_cooldowns: Dictionary = {}) -> void:
	for sp: Dictionary in _eddy_spinners:
		var node: Node3D = sp["node"]
		if is_instance_valid(node):
			node.rotation.y = -time_sec * float(sp["omega"]) * 0.55

	for idx: Variant in _buoy_nodes.keys():
		var d: Dictionary = _buoy_nodes[idx]
		var holder: Node3D = d["node"]
		if not is_instance_valid(holder):
			continue
		if buoy_cooldowns.has(idx):
			holder.visible = false
		else:
			holder.visible = true
			holder.position.y = float(d["base_y"]) + sin(time_sec * 2.8 + float(idx) * 0.9) * 0.16
			holder.rotation.y = time_sec * 1.8 + float(idx)

	for midx: Variant in _mine_nodes.keys():
		var md: Dictionary = _mine_nodes[midx]
		var mholder: Node3D = md["node"]
		if not is_instance_valid(mholder):
			continue
		if mine_cooldowns.has(midx):
			mholder.visible = false
		else:
			mholder.visible = true
			mholder.position.y = float(md["base_y"]) + sin(time_sec * 2.4 + float(midx) * 1.3) * 0.14
			mholder.rotation.y = time_sec * 0.75 + float(midx)

func _optimize_and_batch() -> void:
	var masonry_tex: ImageTexture = SceneryTextures.get_masonry_detail()
	var grass_tex: ImageTexture = SceneryTextures.get_grass_detail()

	for no_sh: String in ["WaterMesh", "ShallowGravelBeds", "JumpRamps", "PowerUpBuoys", "RiverMines", "EddyPools", "StandingWaves"]:
		var n: Node = get_node_or_null(no_sh)
		if n != null:
			MeshBatcher.disable_shadows_recursive(n)

	for rock_name: String in ["GraniteWalls", "AlpineCliffs"]:
		var rmi: MeshInstance3D = get_node_or_null(rock_name) as MeshInstance3D
		if rmi != null:
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var rm: StandardMaterial3D = rmi.material_override as StandardMaterial3D
			if rm != null:
				rm.albedo_texture = masonry_tex
				rm.uv1_scale = Vector3(10.0, 4.0, 10.0)

	for grp: String in ["BankBoulders", "RiverBoulders"]:
		var gn: Node3D = get_node_or_null(grp) as Node3D
		if gn != null:
			MeshBatcher.batch_subtree(gn, {
				"batch_prefix": grp + "_Batched",
				"detail_texture": masonry_tex,
				"uv_scale": Vector3(2.0, 2.0, 2.0),
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})

	var pines: Node3D = get_node_or_null("PineTrees") as Node3D
	if pines != null:
		MeshBatcher.batch_subtree(pines, {
			"batch_prefix": "PineTrees_Batched",
			"detail_texture": grass_tex,
			"uv_scale": Vector3(2.0, 2.0, 2.0),
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})

	for grp2: String in ["FallenTrees", "SectionGate_1", "SectionGate_2", "FinishLine"]:
		var gn2: Node3D = get_node_or_null(grp2) as Node3D
		if gn2 != null:
			MeshBatcher.batch_subtree(gn2, {
				"batch_prefix": grp2 + "_Batched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})

	for sp: Dictionary in _eddy_spinners:
		var snode: Node3D = sp["node"] as Node3D
		if snode != null:
			MeshBatcher.batch_subtree(snode, {
				"batch_prefix": "EddyFlecks_Batched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
