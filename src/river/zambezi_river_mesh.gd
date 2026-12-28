## Zambezi Gorge 3D procedural canyon & whitewater mesh builder (v0.3.1, src/river/).
## Builds the elevation-following water ribbon (with frothy rapids & depressed whirlpool basins),
## stratified basalt & terracotta canyon cliffs with wet-rock waterline & riverbank boulders,
## lush tropical rim greenery, parabolic curved animated waterfalls with rocky chutes,
## churning plunge-pool boils & billowing mist plumes, true 3D concave vortex whirlpools,
## section gates, finish banner, ramps, buoys & mines.
class_name ZambeziRiverMesh
extends Node3D

const WATER_SHADER_PATH: String = "res://shaders/river_water.gdshader"
const WATERFALL_SHADER_PATH: String = "res://shaders/waterfall.gdshader"
const PLUNGE_SHADER_PATH: String = "res://shaders/plunge_pool.gdshader"
const MIST_SHADER_PATH: String = "res://shaders/mist_cloud.gdshader"
const WHIRLPOOL_SHADER_PATH: String = "res://shaders/whirlpool.gdshader"

const ROW_STEP: float = 3.0
const WATER_COLS: int = 16
const BANK_WALL_HEIGHT: float = 1.6
const CLIFF_MID_HEIGHT: float = 11.0
const CLIFF_TOP_HEIGHT: float = 22.0
const CLIFF_OUTER_W: float = 24.0
const WHIRLPOOL_DEPTH_M: float = 2.35

var flow_field: ZambeziRiverFlowField = null
var water_material: ShaderMaterial = null
var water_mesh_instance: MeshInstance3D = null

var _buoy_nodes: Dictionary = {}
var _mine_nodes: Dictionary = {}
var _whirlpool_nodes: Array[Dictionary] = []
var _mist_nodes: Array[Dictionary] = []

func build(field: ZambeziRiverFlowField) -> void:
	flow_field = field
	for c: Node in get_children():
		c.queue_free()
	_buoy_nodes.clear()
	_mine_nodes.clear()
	_whirlpool_nodes.clear()
	_mist_nodes.clear()

	_build_water()
	_build_shallow_beds()
	_build_canyon_cliffs()
	_build_greenery()
	_build_waterfalls()
	_build_whirlpools()
	_build_section_arches()
	_build_finish()
	_build_jump_ramps()
	_build_powerup_buoys()
	_build_river_mines()
	_optimize_and_batch_v042()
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
	var waterfalls: Array = flow_field.get_waterfalls()
	var whirlpools: Array = flow_field.get_whirlpools()
	while s < length:
		out.append(s)
		var step: float = ROW_STEP
		for wf: Dictionary in waterfalls:
			var ws: float = float(wf["s"])
			var dl: float = float(wf["drop_len"])
			if s >= ws - 8.0 and s <= ws + dl + 10.0:
				step = 1.2
				break
		if step > 1.5:
			for wp: Dictionary in whirlpools:
				var wps: float = float(wp["s"])
				var rad: float = float(wp["radius"])
				if absf(s - wps) <= rad + 4.5:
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

static func _vcol_mat(roughness: float = 0.90) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add_mesh(mesh_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi

## Deterministic irregular faceted boulder mesh (no plastic spheres!).
static func _make_boulder_mesh(seed_val: int, radius: float, scale_v: Vector3 = Vector3.ONE) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 8
	var segs: int = 12
	var s_f: float = float(seed_val) * 1.73
	for r: int in range(rings + 1):
		var phi: float = float(r) / float(rings) * PI
		var sp: float = sin(phi)
		var cp: float = cos(phi)
		for seg: int in range(segs + 1):
			var th: float = float(seg) / float(segs) * TAU
			var dir: Vector3 = Vector3(sp * cos(th), cp, sp * sin(th))
			var disp: float = 1.0 				+ 0.22 * sin(dir.x * 3.7 + s_f) * cos(dir.z * 3.1 - s_f * 0.6) 				+ 0.14 * sin(dir.y * 5.2 + dir.x * 4.1 + s_f * 1.3) 				+ 0.08 * cos(dir.z * 7.4 - dir.y * 6.3 + s_f)
			var p: Vector3 = Vector3(dir.x * scale_v.x, dir.y * scale_v.y, dir.z * scale_v.z) * (radius * disp)
			# Slightly flatten bottom so boulders sit naturally in rock/water
			if p.y < -radius * scale_v.y * 0.55:
				p.y = -radius * scale_v.y * 0.55
			st.add_vertex(p)
	var stride: int = segs + 1
	for r: int in range(rings):
		for seg: int in range(segs):
			var i00: int = r * stride + seg
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + seg
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i01); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i10)
	st.generate_normals()
	return st.commit()

func _build_water() -> void:
	var rows: PackedFloat32Array = _rows()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var whirlpools: Array = flow_field.get_whirlpools()
	var waterfalls: Array = flow_field.get_waterfalls()

	var cols_plus: int = WATER_COLS + 1
	for r: int in range(rows.size()):
		var s: float = rows[r]
		var f: Array = _frame(s)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		var rap: float = flow_field.rapids_intensity_at(s)
		var in_wf: bool = false
		for wf: Dictionary in waterfalls:
			var ws: float = float(wf["s"])
			var dl: float = float(wf["drop_len"])
			if s >= ws - 2.0 and s <= ws + dl + 6.0:
				in_wf = true
				break
		for c: int in range(cols_plus):
			var lat: float = lerpf(-1.0, 1.0, float(c) / float(WATER_COLS))
			var pos: Vector3 = center + right * (lat * hw)
			var sample: RiverSample = flow_field.sample_at(pos)
			var speed_ratio: float = maxf(sample.flow_velocity.dot(sample.tangent), 0.0) / ZambeziRiverFlowField.BASE_FLOW
			if in_wf:
				speed_ratio = maxf(speed_ratio, 2.2)
			var turb_vis: float = clampf(sample.turbulence + 0.30 * rap + (0.48 if in_wf else 0.0), 0.0, 1.0)
			var wy: float = center.y
			# Smoothly depress river water surface underneath each 3D whirlpool funnel so the
			# concave vortex throat is never clipped by a flat water plane!
			for wp: Dictionary in whirlpools:
				var wpos: Vector3 = wp["pos"]
				var wrad: float = float(wp["radius"])
				var d2: float = Vector2(pos.x - wpos.x, pos.z - wpos.z).length()
				if d2 < wrad * 0.96:
					var frac: float = clampf(1.0 - d2 / (wrad * 0.96), 0.0, 1.0)
					wy -= (WHIRLPOOL_DEPTH_M + 0.25) * pow(frac, 1.55)
			st.set_color(Color(clampf(speed_ratio / 2.5, 0.0, 1.0), turb_vis, sample.shallow_factor, 1.0))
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
	# v0.5.0: Stronger currents render as progressively darker blue water.
	mat.set_shader_parameter(&"eddy_color", Color(0.24, 0.68, 0.76))
	mat.set_shader_parameter(&"mid_color", Color(0.11, 0.50, 0.66))
	mat.set_shader_parameter(&"deep_color", Color(0.03, 0.24, 0.50))
	mat.set_shader_parameter(&"fast_color", Color(0.01, 0.09, 0.30))
	mat.set_shader_parameter(&"foam_start", 0.78)
	mat.set_shader_parameter(&"flow_speed_scale", 1.55)
	water_material = mat
	water_mesh_instance = _add_mesh("WaterMesh", st.commit(), mat)

func _build_canyon_cliffs() -> void:
	var rows: PackedFloat32Array = _rows()
	var basalt_st: SurfaceTool = SurfaceTool.new()
	basalt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cliff_st: SurfaceTool = SurfaceTool.new()
	cliff_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 4-point basalt profile (submerged -> dark wet waterline -> weathered rock -> mid ledge)
	# 3-point stratified terracotta canyon rim profile
	for side: float in [-1.0, 1.0]:
		var base_b: int = 0 if side < 0.0 else rows.size() * 4
		var base_c: int = 0 if side < 0.0 else rows.size() * 3
		for r: int in range(rows.size()):
			var s: float = rows[r]
			var f: Array = _frame(s)
			var center: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			var out_v: Vector3 = right * side
			var wobble: float = sin(s * 0.06 + side * 1.7) * 2.4 + cos(s * 0.13) * 1.2
			var shade: float = 0.90 + 0.14 * sin(s * 0.11 + side * 2.3)

			var b0: Vector3 = center + out_v * (hw - 0.5) + Vector3(0.0, -2.0, 0.0)
			var b1: Vector3 = center + out_v * (hw + 0.45) + Vector3(0.0, 1.05, 0.0)
			var b2: Vector3 = center + out_v * (hw + 1.8) + Vector3(0.0, BANK_WALL_HEIGHT + 2.4, 0.0)
			var b3: Vector3 = center + out_v * (hw + 5.2 + wobble * 0.4) + Vector3(0.0, CLIFF_MID_HEIGHT + wobble * 0.4, 0.0)

			var wet_dark: Color = Color(0.10, 0.11, 0.13) * shade
			var wet_edge: Color = Color(0.14, 0.15, 0.17) * shade
			var dry_basalt: Color = Color(0.27, 0.24, 0.24) * shade
			var warm_ledge: Color = Color(0.42, 0.28, 0.22) * shade
			basalt_st.set_color(wet_dark); basalt_st.add_vertex(b0)
			basalt_st.set_color(wet_edge); basalt_st.add_vertex(b1)
			basalt_st.set_color(dry_basalt); basalt_st.add_vertex(b2)
			basalt_st.set_color(warm_ledge); basalt_st.add_vertex(b3)

			var c0: Vector3 = b3
			var c1: Vector3 = center + out_v * (hw + 11.2 + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + wobble * 0.7, 0.0)
			var c2: Vector3 = center + out_v * (hw + CLIFF_OUTER_W + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + 2.2, 0.0)
			var terra_low: Color = Color(0.62, 0.30, 0.18) * shade
			var terra_mid: Color = Color(0.76, 0.40, 0.22) * shade
			var terra_top: Color = Color(0.84, 0.52, 0.28) * shade
			cliff_st.set_color(terra_low); cliff_st.add_vertex(c0)
			cliff_st.set_color(terra_mid); cliff_st.add_vertex(c1)
			cliff_st.set_color(terra_top); cliff_st.add_vertex(c2)

		# Face normals inward toward the gorge river channel on both sides (+ CULL_DISABLED safeguard)
		var flip: bool = side < 0.0
		_strip_indices(basalt_st, base_b, rows.size(), 4, flip)
		_strip_indices(cliff_st, base_c, rows.size(), 3, flip)

	basalt_st.generate_normals()
	cliff_st.generate_normals()
	_add_mesh("BasaltWalls", basalt_st.commit(), _vcol_mat(0.86))
	_add_mesh("CanyonCliffs", cliff_st.commit(), _vcol_mat(0.90))

	# Scatter weathered dark basalt & warm sandstone bank boulders along the gorge waterline
	var boulders_root: Node3D = Node3D.new()
	boulders_root.name = "BankBoulders"
	add_child(boulders_root)
	var wet_mat: StandardMaterial3D = _mat(Color(0.15, 0.15, 0.17), 0.55)
	var rock_mat: StandardMaterial3D = _mat(Color(0.28, 0.24, 0.22), 0.88)
	var terra_rock: StandardMaterial3D = _mat(Color(0.56, 0.30, 0.20), 0.88)
	var s_b: float = 38.0
	var b_idx: int = 0
	var length: float = flow_field.get_length()
	while s_b < length - 35.0:
		var f: Array = _frame(s_b)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		for side: float in [-1.0, 1.0]:
			var mi: MeshInstance3D = MeshInstance3D.new()
			var rad: float = 1.6 + float((b_idx * 7 + int(side > 0.0)) % 4) * 0.55
			mi.mesh = _make_boulder_mesh(b_idx * 13 + int(side > 0.0), rad, Vector3(1.25, 0.85, 1.1))
			mi.position = center + right * (side * (hw + 0.65 + sin(float(b_idx)) * 0.45)) + Vector3(0.0, 0.45, 0.0)
			mi.rotation.y = float(b_idx) * 1.37 + side
			mi.material_override = wet_mat if (b_idx % 3 == 0) else (rock_mat if (b_idx % 3 == 1) else terra_rock)
			boulders_root.add_child(mi)
		s_b += 52.0
		b_idx += 1

func _strip_indices(st: SurfaceTool, base: int, row_count: int, prof: int, flip: bool) -> void:
	for r: int in range(row_count - 1):
		for p: int in range(prof - 1):
			var a: int = base + r * prof + p
			var b: int = a + 1
			var c: int = base + (r + 1) * prof + p
			var d: int = c + 1
			if flip:
				st.add_index(a); st.add_index(c); st.add_index(d)
				st.add_index(a); st.add_index(d); st.add_index(b)
			else:
				st.add_index(a); st.add_index(d); st.add_index(c)
				st.add_index(a); st.add_index(b); st.add_index(d)

func _place(node: Node3D, s: float, lat_m: float, y_offset: float) -> void:
	var f: Array = _frame(s)
	var center: Vector3 = f[0]
	var tan_v: Vector3 = f[1]
	var right: Vector3 = f[2]
	node.position = center + right * lat_m + Vector3(0.0, y_offset, 0.0)
	node.rotation.y = atan2(-tan_v.x, -tan_v.z)

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _build_greenery() -> void:
	var root: Node3D = Node3D.new()
	root.name = "TropicalGreenery"
	add_child(root)
	var trunk_mat: StandardMaterial3D = _mat(Color(0.36, 0.24, 0.14), 0.9)
	var leaf_dark: StandardMaterial3D = _mat(Color(0.14, 0.44, 0.16), 0.8)
	var leaf_bright: StandardMaterial3D = _mat(Color(0.24, 0.58, 0.20), 0.78)
	# v0.4.3: Shared low-poly meshes (7x4 spheres & 6-seg trunks) + 4 distance-culled chunks along the gorge.
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.25; trunk_mesh.bottom_radius = 0.42; trunk_mesh.height = 4.2
	trunk_mesh.radial_segments = 6; trunk_mesh.rings = 1
	var canopy_small: SphereMesh = SphereMesh.new()
	canopy_small.radius = 2.8; canopy_small.height = 2.2; canopy_small.radial_segments = 7; canopy_small.rings = 4
	var canopy_large: SphereMesh = SphereMesh.new()
	canopy_large.radius = 3.4; canopy_large.height = 2.2; canopy_large.radial_segments = 7; canopy_large.rings = 4
	var length: float = flow_field.get_length()
	var chunk_count: int = 4
	var chunk_len: float = maxf(length / float(chunk_count), 1.0)
	var chunks: Array[Node3D] = []
	for ci: int in range(chunk_count):
		var ch: Node3D = Node3D.new()
		ch.name = "GreeneryChunk_%d" % ci
		var mid_s: float = clampf((float(ci) + 0.5) * chunk_len, 0.0, length)
		ch.position = (_frame(mid_s)[0] as Vector3)
		root.add_child(ch)
		chunks.append(ch)
	var s: float = 30.0
	var idx: int = 0
	while s < length - 30.0:
		var f: Array = _frame(s)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		var ci: int = clampi(int(s / chunk_len), 0, chunk_count - 1)
		var ch: Node3D = chunks[ci]
		for side: float in [-1.0, 1.0]:
			var tree: Node3D = Node3D.new()
			var ledge_y: float = (CLIFF_MID_HEIGHT + 0.5) if (idx % 2 == 0) else (CLIFF_TOP_HEIGHT + 0.2)
			var out_dist: float = hw + (6.5 if (idx % 2 == 0) else 13.0) + sin(float(idx) * 2.1) * 1.5
			tree.position = center + right * (side * out_dist) + Vector3(0.0, ledge_y, 0.0) - ch.position
			ch.add_child(tree)

			var trunk: MeshInstance3D = MeshInstance3D.new()
			trunk.mesh = trunk_mesh
			trunk.position = Vector3(0.0, 2.1, 0.0)
			trunk.material_override = trunk_mat
			tree.add_child(trunk)

			var canopy: MeshInstance3D = MeshInstance3D.new()
			canopy.mesh = canopy_small if (idx % 3 != 0) else canopy_large
			canopy.position = Vector3(0.0, 4.4, 0.0)
			canopy.material_override = leaf_bright if ((idx + int(side > 0.0)) % 2 == 0) else leaf_dark
			tree.add_child(canopy)
		s += 48.0
		idx += 1

func _build_cascade_sheet(s_lip: float, drop_m: float, drop_len: float, hw: float, idx: int, forward_offset: float, width_scale: float) -> ArrayMesh:
	var cols: int = 28
	var rows: int = 22
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y_top: float = flow_field.point_at(s_lip, 0.0).y + 0.14
	var y_bot: float = flow_field.point_at(s_lip + drop_len, 0.0).y - 0.18
	var s_start: float = s_lip - 2.4
	var s_end: float = s_lip + drop_len + 2.2

	for r: int in range(rows + 1):
		var t: float = float(r) / float(rows)
		# Gravity-shaped parabolic trajectory: tangent at upper lip, steepening into plunge pool
		var s_here: float = lerpf(s_start, s_end, t)
		var f: Array = _frame(s_here)
		var center: Vector3 = f[0]
		var tan_v: Vector3 = f[1]
		var right: Vector3 = f[2]
		var hw_here: float = maxf(f[3], hw) * width_scale
		var parabola_y: float = lerpf(y_top, y_bot, pow(t, 1.52))
		# Arch slightly proud of the river ribbon in the middle of the drop so it reads as a true pouring curtain
		var arch_fwd: float = sin(t * PI) * 1.15 + forward_offset
		var fall_envelope: float = sin(t * PI)

		for c: int in range(cols + 1):
			var u: float = float(c) / float(cols)
			var lat: float = u * 2.0 - 1.0
			# Uneven lateral stream breakup so water pours in organic columns, not a ruler edge
			var col_undul: float = (sin(u * 18.5 + float(idx) * 1.9) * 0.48 				+ sin(u * 35.0 - float(idx) * 0.7) * 0.24) * fall_envelope
			var edge_mask: float = clampf(1.0 - pow(absf(lat), 5.0), 0.0, 1.0)
			var p: Vector3 = center + right * (lat * hw_here) + tan_v * (arch_fwd + col_undul)
			p.y = parabola_y + col_undul * 0.22
			st.set_uv(Vector2(u, t))
			st.set_color(Color(edge_mask, t, 0.0, 1.0))
			st.add_vertex(p)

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

func _build_plunge_mesh(half_w: float, half_l: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gx: int = 16
	var gz: int = 14
	for rz: int in range(gz + 1):
		var vz: float = float(rz) / float(gz)
		var z: float = (vz * 2.0 - 1.0) * half_l
		for rx: int in range(gx + 1):
			var ux: float = float(rx) / float(gx)
			var x: float = (ux * 2.0 - 1.0) * half_w
			st.set_uv(Vector2(ux, vz))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, 0.0, z))
	var stride: int = gx + 1
	for rz: int in range(gz):
		for rx: int in range(gx):
			var i00: int = rz * stride + rx
			var i10: int = i00 + 1
			var i01: int = (rz + 1) * stride + rx
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)
	return st.commit()

func _build_waterfalls() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Waterfalls"
	add_child(root)

	var wf_shader: Shader = load(WATERFALL_SHADER_PATH) as Shader
	var plunge_shader: Shader = load(PLUNGE_SHADER_PATH) as Shader
	var mist_shader: Shader = load(MIST_SHADER_PATH) as Shader

	var wet_basalt_mat: StandardMaterial3D = _mat(Color(0.11, 0.12, 0.14), 0.42)
	var dark_ledge_mat: StandardMaterial3D = _mat(Color(0.19, 0.17, 0.18), 0.72)
	var warm_chute_mat: StandardMaterial3D = _mat(Color(0.48, 0.25, 0.17), 0.85)

	for wf: Dictionary in flow_field.get_waterfalls():
		var idx: int = int(wf["index"])
		var s_lip: float = float(wf["s"])
		var drop_m: float = float(wf["drop_m"])
		var drop_len: float = float(wf["drop_len"])
		var hw: float = float(wf["half_width"])

		var holder: Node3D = Node3D.new()
		holder.name = "Waterfall_%d" % idx
		root.add_child(holder)

		# 1. Primary parabolic curved cascade sheet (built in world space so it hugs the river curve)
		var main_mat: ShaderMaterial = ShaderMaterial.new()
		main_mat.shader = wf_shader
		main_mat.set_shader_parameter(&"flow_speed", 2.5 + float(idx) * 0.35)
		main_mat.set_shader_parameter(&"opacity", 0.94)
		var main_sheet: MeshInstance3D = MeshInstance3D.new()
		main_sheet.name = "CascadeSheet"
		main_sheet.mesh = _build_cascade_sheet(s_lip, drop_m, drop_len, hw, idx, 0.0, 1.04)
		main_sheet.material_override = main_mat
		holder.add_child(main_sheet)

		# 2. Secondary frothy aerated spray veil slightly forward for volumetric depth
		var veil_mat: ShaderMaterial = ShaderMaterial.new()
		veil_mat.shader = wf_shader
		veil_mat.set_shader_parameter(&"core_water_color", Color(0.22, 0.76, 0.88))
		veil_mat.set_shader_parameter(&"aqua_streak_color", Color(0.68, 0.94, 0.98))
		veil_mat.set_shader_parameter(&"flow_speed", 3.1 + float(idx) * 0.3)
		veil_mat.set_shader_parameter(&"opacity", 0.56)
		var veil_sheet: MeshInstance3D = MeshInstance3D.new()
		veil_sheet.name = "CascadeVeil"
		veil_sheet.mesh = _build_cascade_sheet(s_lip, drop_m, drop_len, hw, idx + 7, 0.65, 0.96)
		veil_sheet.material_override = veil_mat
		holder.add_child(veil_sheet)

		# 3. Rocky Chute Framing: wet dark basalt boulders & cliff ledges flanking the lip
		#    and peeking through the cascade edges so water visibly pours *through* rock!
		var rocks_node: Node3D = Node3D.new()
		rocks_node.name = "ChuteRocks"
		holder.add_child(rocks_node)
		var rock_specs: Array = [
			# [s_frac, lat_mult, y_off, radius, scale_v, mat_kind]
			[0.02, -1.02, 0.6, 3.4, Vector3(1.3, 1.0, 1.2), 0],
			[0.04, 1.02, 0.5, 3.5, Vector3(1.25, 1.05, 1.15), 0],
			[0.14, -1.10, -0.4, 2.8, Vector3(1.1, 1.2, 1.3), 1],
			[0.16, 1.12, -0.5, 2.9, Vector3(1.15, 1.25, 1.2), 1],
			[0.36, -0.96, -0.8, 2.5, Vector3(1.0, 1.35, 1.1), 0],
			[0.42, 0.95, -0.9, 2.6, Vector3(1.05, 1.3, 1.1), 0],
			[0.68, -1.05, -0.3, 3.0, Vector3(1.2, 1.1, 1.2), 1],
			[0.72, 1.06, -0.2, 3.1, Vector3(1.2, 1.05, 1.25), 2],
			# Wet rock outcrops peeking right through the outer edges of the falling water
			[0.26, -0.78, -0.2, 1.65, Vector3(0.95, 1.2, 0.9), 0],
			[0.30, 0.76, -0.3, 1.75, Vector3(1.0, 1.15, 0.95), 0],
			[0.58, -0.82, 0.0, 1.9, Vector3(1.1, 1.0, 1.0), 0],
			[0.62, 0.80, -0.1, 1.85, Vector3(1.0, 1.05, 1.05), 0],
		]
		for r_i: int in range(rock_specs.size()):
			var sp: Array = rock_specs[r_i]
			var s_r: float = s_lip + drop_len * float(sp[0])
			var fr: Array = _frame(s_r)
			var c_r: Vector3 = fr[0]
			var r_v: Vector3 = fr[2]
			var hw_r: float = fr[3]
			var b_mi: MeshInstance3D = MeshInstance3D.new()
			b_mi.mesh = _make_boulder_mesh(idx * 41 + r_i * 7 + 3, float(sp[3]), sp[4])
			b_mi.position = c_r + r_v * (hw_r * float(sp[1])) + Vector3(0.0, float(sp[2]), 0.0)
			b_mi.rotation = Vector3(float(r_i) * 0.25, float(r_i) * 1.1 + float(idx), float(r_i % 3) * 0.15)
			var mk: int = int(sp[5])
			b_mi.material_override = wet_basalt_mat if mk == 0 else (dark_ledge_mat if mk == 1 else warm_chute_mat)
			rocks_node.add_child(b_mi)

		# 4. Churning Plunge-Pool Boil & Expanding Foam Rings
		var plunge: MeshInstance3D = MeshInstance3D.new()
		plunge.name = "PlungePoolBoil"
		plunge.mesh = _build_plunge_mesh(hw * 1.22, 11.5)
		var p_mat: ShaderMaterial = ShaderMaterial.new()
		p_mat.shader = plunge_shader
		p_mat.set_shader_parameter(&"boil_speed", 2.3 + float(idx) * 0.3)
		plunge.material_override = p_mat
		holder.add_child(plunge)
		_place(plunge, s_lip + drop_len + 3.0, 0.0, 0.12)

		# 5. Rising Billowing Mist Plumes (soft radial-gradient billboards visible from upriver!)
		var mist_anchor: Node3D = Node3D.new()
		mist_anchor.name = "MistPlumes"
		holder.add_child(mist_anchor)
		_place(mist_anchor, s_lip + drop_len + 2.5, 0.0, 0.0)

		for m_i: int in range(11):
			var puff: MeshInstance3D = MeshInstance3D.new()
			var qm: QuadMesh = QuadMesh.new()
			var sz: float = 5.5 + float(m_i % 4) * 1.8
			qm.size = Vector2(sz, sz * 0.82)
			puff.mesh = qm
			var frac: float = (float(m_i) / 10.0) * 2.0 - 1.0
			var base_pos: Vector3 = Vector3(
				frac * (hw * 0.85),
				1.8 + float(m_i % 3) * 2.2 + (2.4 if m_i >= 7 else 0.0),
				sin(float(m_i) * 1.7) * 4.0 - float(m_i % 3) * 2.2
			)
			puff.position = base_pos
			var mm: ShaderMaterial = ShaderMaterial.new()
			mm.shader = mist_shader
			mm.set_shader_parameter(&"density", 0.34 if m_i < 7 else 0.24)
			mm.set_shader_parameter(&"drift_speed", 0.75 + float(m_i % 3) * 0.22)
			mm.set_shader_parameter(&"phase_offset", float(m_i) * 1.37 + float(idx) * 2.5)
			puff.material_override = mm
			mist_anchor.add_child(puff)
			_mist_nodes.append({"node": puff, "base_y": base_pos.y, "phase": float(m_i) * 0.9 + float(idx)})

		# 6. Rising Spray Droplet Particles at the Plunge Pool
		var spray: CPUParticles3D = CPUParticles3D.new()
		spray.name = "PlungeSpray"
		spray.amount = 44
		spray.lifetime = 1.6
		spray.preprocess = 0.8
		spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		spray.emission_box_extents = Vector3(hw * 0.82, 0.5, 4.5)
		spray.direction = Vector3(0.0, 1.0, -0.35)
		spray.spread = 38.0
		spray.initial_velocity_min = 4.5
		spray.initial_velocity_max = 9.5
		spray.gravity = Vector3(0.0, -6.2, 0.0)
		spray.scale_amount_min = 0.35
		spray.scale_amount_max = 0.95
		var sp_mesh: SphereMesh = SphereMesh.new()
		sp_mesh.radius = 0.22; sp_mesh.height = 0.44; sp_mesh.radial_segments = 6; sp_mesh.rings = 4
		var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
		sp_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.72)
		sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mesh.material = sp_mat
		spray.mesh = sp_mesh
		spray.position = Vector3(0.0, 0.5, 0.0)
		mist_anchor.add_child(spray)

func _build_vortex_funnel_mesh(radius: float) -> ArrayMesh:
	var rings: int = 24
	var segs: int = 48
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for r_i: int in range(rings + 1):
		var rn: float = float(r_i) / float(rings)
		var rad_here: float = rn * radius
		# Concave parabolic funnel dropping deep into the throat + subtle slingshot rim crest
		var y_dep: float = -WHIRLPOOL_DEPTH_M * pow(1.0 - rn, 2.25)
		var rim_wave: float = 0.14 * exp(-pow((rn - 0.82) / 0.10, 2.0))
		var y_here: float = y_dep + rim_wave + 0.04 * rn
		for s_i: int in range(segs + 1):
			var th: float = float(s_i) / float(segs) * TAU
			var cx: float = cos(th)
			var sz: float = sin(th)
			var p: Vector3 = Vector3(cx * rad_here, y_here, sz * rad_here)
			st.set_uv(Vector2(0.5 + cx * rn * 0.5, 0.5 + sz * rn * 0.5))
			st.add_vertex(p)

	var stride: int = segs + 1
	for r_i: int in range(rings):
		for s_i: int in range(segs):
			var i00: int = r_i * stride + s_i
			var i10: int = i00 + 1
			var i01: int = (r_i + 1) * stride + s_i
			var i11: int = i01 + 1
			st.add_index(i00); st.add_index(i01); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i10)

	st.generate_normals()
	return st.commit()

func _build_whirlpools() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Whirlpools"
	add_child(root)

	var wp_shader: Shader = load(WHIRLPOOL_SHADER_PATH) as Shader
	var fleck_mat: StandardMaterial3D = StandardMaterial3D.new()
	fleck_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.82)
	fleck_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fleck_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for wp: Dictionary in flow_field.get_whirlpools():
		var idx: int = int(wp["index"])
		var pos: Vector3 = wp["pos"]
		var rad: float = float(wp["radius"])
		var spin_dir: float = float(wp["spin_dir"])

		var holder: Node3D = Node3D.new()
		holder.name = "Whirlpool_%d" % idx
		holder.position = pos
		root.add_child(holder)

		# True 3D depressed concave funnel mesh with logarithmic spiral shader
		var funnel_mi: MeshInstance3D = MeshInstance3D.new()
		funnel_mi.name = "VortexFunnel"
		funnel_mi.mesh = _build_vortex_funnel_mesh(rad * 1.08)
		var f_mat: ShaderMaterial = ShaderMaterial.new()
		f_mat.shader = wp_shader
		f_mat.set_shader_parameter(&"spin_dir", spin_dir)
		funnel_mi.material_override = f_mat
		holder.add_child(funnel_mi)

		# Orbiting surface foam flecks & water spray streaks around the rim & funnel wall
		var flecks: Array[Dictionary] = []
		for fl_i: int in range(16):
			var fl: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 0.16 + float(fl_i % 3) * 0.08
			sm.height = 0.12
			sm.radial_segments = 6; sm.rings = 3
			fl.mesh = sm
			fl.scale = Vector3(2.4 + float(fl_i % 3) * 0.7, 0.45, 0.85)
			fl.material_override = fleck_mat
			var rn: float = 0.28 + (float(fl_i) / 16.0) * 0.60
			var y_f: float = -WHIRLPOOL_DEPTH_M * pow(1.0 - rn, 2.25) + 0.14 * exp(-pow((rn - 0.82) / 0.10, 2.0)) + 0.10
			var base_ang: float = float(fl_i) * 1.93
			var orbit_r: float = rn * rad * 1.04
			fl.position = Vector3(cos(base_ang) * orbit_r, y_f, sin(base_ang) * orbit_r)
			fl.rotation.y = -base_ang + (PI * 0.5 if spin_dir >= 0.0 else -PI * 0.5)
			holder.add_child(fl)
			flecks.append({
				"node": fl,
				"r": orbit_r,
				"y": y_f,
				"base_ang": base_ang,
				"omega": spin_dir * (1.25 + 2.8 / (rn + 0.24)),
			})

		_whirlpool_nodes.append({"holder": holder, "funnel": funnel_mi, "spin_dir": spin_dir, "flecks": flecks})

func _arch_gate(gate_name: String, s: float, color: Color) -> Node3D:
	var g: Node3D = Node3D.new()
	g.name = gate_name
	add_child(g)
	_place(g, s, 0.0, 0.0)
	var hw: float = flow_field.half_width_at_s(s)
	var mat: StandardMaterial3D = _mat(color, 0.4)
	var white: StandardMaterial3D = _mat(Color(0.98, 0.98, 0.98), 0.4)
	for side: float in [-1.0, 1.0]:
		_box(g, Vector3(1.2, 11.0, 1.2), Vector3(side * (hw + 1.4), 5.5, 0.0), mat)
	_box(g, Vector3((hw + 2.0) * 2.0, 1.4, 1.0), Vector3(0.0, 10.6, 0.0), mat)
	_box(g, Vector3((hw + 1.2) * 2.0, 0.45, 1.15), Vector3(0.0, 10.6, 0.0), white)
	return g

func _build_section_arches() -> void:
	var cfg: CourseConfig = flow_field.make_course_config()
	var colors: Array[Color] = [Color(0.96, 0.58, 0.10), Color(0.90, 0.25, 0.18)]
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
		_box(g, Vector3(1.5, 12.5, 1.5), Vector3(side * (hw + 1.5), 6.25, 0.0), pillar_mat)
	var check_mat: StandardMaterial3D = StandardMaterial3D.new()
	check_mat.albedo_texture = _checkered_texture()
	check_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	check_mat.roughness = 0.5
	_box(g, Vector3((hw + 2.2) * 2.0, 2.6, 0.5), Vector3(0.0, 11.2, 0.0), check_mat)

func _make_standing_wave_mesh(half_w: float, length: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 12
	var rows: int = 10
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		var z: float = lerpf(length * 0.5, -length * 0.5, v)
		var crest_h: float = sin(v * PI) * 1.25 * pow(v, 0.45)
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
		wave_mi.mesh = _make_standing_wave_mesh(hw * 1.15, length * 1.05)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = wf_shader
		mat.set_shader_parameter(&"flow_speed", 2.6)
		mat.set_shader_parameter(&"opacity", 0.90)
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
		cm.top_radius = 0.9; cm.bottom_radius = 1.1; cm.height = 0.7
		cm.radial_segments = 10; cm.rings = 1
		base_mi.mesh = cm
		base_mi.position = Vector3(0.0, 0.25, 0.0)
		base_mi.material_override = _mat(Color(0.96, 0.96, 0.98), 0.35)
		holder.add_child(base_mi)

		var orb: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.65; sm.height = 1.3
		sm.radial_segments = 10; sm.rings = 6
		orb.mesh = sm
		orb.position = Vector3(0.0, 1.55, 0.0)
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
		sm.radius = 1.05; sm.height = 2.1
		sm.radial_segments = 12; sm.rings = 6
		body.mesh = sm
		body.position = Vector3(0.0, 0.42, 0.0)
		body.material_override = hull_mat
		holder.add_child(body)

		for dir: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var sp_mi: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.04; cm.bottom_radius = 0.24; cm.height = 0.75
			cm.radial_segments = 6; cm.rings = 1
			sp_mi.mesh = cm
			sp_mi.position = Vector3(0.0, 0.42, 0.0) + dir * 1.15
			if dir != Vector3.UP:
				sp_mi.basis = Basis(Vector3.UP.cross(dir).normalized(), PI * 0.5)
			sp_mi.material_override = spike_mat
			holder.add_child(sp_mi)

		_mine_nodes[idx] = {"node": holder, "base_y": holder.position.y}

var _buoy_mmi: MultiMeshInstance3D = null
var _buoy_keys: Array = []
var _buoy_base_pos: Array[Vector3] = []
var _mine_mmi: MultiMeshInstance3D = null
var _mine_keys: Array = []
var _mine_base_pos: Array[Vector3] = []
var _whirlpool_spinners: Array[Dictionary] = []
var _mist_groups: Array[Dictionary] = []

func update_props(time_sec: float, buoy_cooldowns: Dictionary = {}, mine_cooldowns: Dictionary = {}) -> void:
	for sp: Dictionary in _whirlpool_spinners:
		var node: Node3D = sp["node"]
		if is_instance_valid(node):
			# Negative Y rotation advances atan2(z, x) in the +spin_dir direction, matching flow & shader.
			node.rotation.y = -time_sec * float(sp["omega"]) * 0.55

	for mg: Dictionary in _mist_groups:
		var mnode: Node3D = mg["node"]
		if is_instance_valid(mnode):
			mnode.position.y = float(mg["base_y"]) + sin(time_sec * 1.4 + float(mg["phase"])) * 0.55

	if _buoy_mmi != null and _buoy_mmi.multimesh != null:
		var mm: MultiMesh = _buoy_mmi.multimesh
		for i: int in range(_buoy_keys.size()):
			var idx: Variant = _buoy_keys[i]
			if buoy_cooldowns.has(idx):
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0)))
			else:
				var p: Vector3 = _buoy_base_pos[i]
				p.y += sin(time_sec * 2.8 + float(idx) * 0.9) * 0.16
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, time_sec * 1.8 + float(idx)), p))

	if _mine_mmi != null and _mine_mmi.multimesh != null:
		var mmm: MultiMesh = _mine_mmi.multimesh
		for j: int in range(_mine_keys.size()):
			var midx: Variant = _mine_keys[j]
			if mine_cooldowns.has(midx):
				mmm.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0)))
			else:
				var mp: Vector3 = _mine_base_pos[j]
				mp.y += sin(time_sec * 2.4 + float(midx) * 1.3) * 0.14
				mmm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, time_sec * 0.75 + float(midx)), mp))

func _build_shallow_beds() -> void:
	var zones: Array[Dictionary] = flow_field.get_shallow_zones()
	if zones.is_empty():
		return
	var bed_st: SurfaceTool = SurfaceTool.new()
	bed_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_base: int = 0
	var pebble_xforms: Array[Transform3D] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 32099

	for z: Dictionary in zones:
		var s0: float = float(z["s_start"])
		var s1: float = float(z["s_end"])
		var side: float = float(z["side"])
		var lat_in: float = float(z["lat_inner"])
		var steps_s: int = maxi(int(round((s1 - s0) / 4.0)), 6)
		var cols: int = 5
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
				p.y = c.y + lerpf(-0.72, -0.22, smoothstep(0.0, 1.0, v)) - end_dip * 0.45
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
		for _p: int in range(32):
			var ps: float = rng.randf_range(s0 + 5.0, s1 - 5.0)
			var pv: float = rng.randf_range(0.22, 0.94)
			var plat: float = lerpf(lat_in, 0.95, pv) * side
			var pf: Array = _frame(ps)
			var ppos: Vector3 = pf[0] + pf[2] * (plat * float(pf[3]))
			ppos.y = (pf[0] as Vector3).y + lerpf(-0.52, -0.20, pv)
			var sc: Vector3 = Vector3(rng.randf_range(0.32, 0.95), rng.randf_range(0.12, 0.25), rng.randf_range(0.28, 0.80))
			pebble_xforms.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc), ppos))

	bed_st.generate_normals()
	var sand_mat: StandardMaterial3D = _mat(Color(0.74, 0.56, 0.36), 0.94)
	_add_mesh("ZambeziShallowBeds", bed_st.commit(), sand_mat)

	if not pebble_xforms.is_empty():
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.5; sm.height = 0.6; sm.radial_segments = 8; sm.rings = 4
		mm.mesh = sm
		mm.instance_count = pebble_xforms.size()
		for i: int in range(pebble_xforms.size()):
			mm.set_instance_transform(i, pebble_xforms[i])
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "ZambeziShallowPebbles"
		mmi.multimesh = mm
		mmi.material_override = _mat(Color(0.46, 0.38, 0.30), 0.92)
		add_child(mmi)


## v0.4.2: Mobile WebGL2 draw-call batching, shadow-caster pruning & procedural detail textures.
func _optimize_and_batch_v042() -> void:
	var grass_tex: ImageTexture = SceneryTextures.get_grass_detail()
	var masonry_tex: ImageTexture = SceneryTextures.get_masonry_detail()

	for no_sh_name: String in ["WaterMesh", "ZambeziShallowBeds", "ZambeziShallowPebbles", "JumpRamps", "PowerUpBuoys", "RiverMines"]:
		var n: Node = get_node_or_null(no_sh_name)
		if n != null:
			MeshBatcher.disable_shadows_recursive(n)

	for rock_name: String in ["BasaltWalls", "CanyonCliffs"]:
		var rmi: MeshInstance3D = get_node_or_null(rock_name) as MeshInstance3D
		if rmi != null:
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var rm: StandardMaterial3D = rmi.material_override as StandardMaterial3D
			if rm != null:
				rm.albedo_texture = masonry_tex
				rm.uv1_scale = Vector3(10.0, 4.0, 10.0)

	var boulders: Node3D = get_node_or_null("BankBoulders") as Node3D
	if boulders != null:
		MeshBatcher.batch_subtree(boulders, {
			"batch_prefix": "BouldersBatched",
			"detail_texture": masonry_tex,
			"uv_scale": Vector3(2.0, 2.0, 2.0),
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		})
	var greenery: Node3D = get_node_or_null("TropicalGreenery") as Node3D
	if greenery != null:
		# v0.4.3: Batch each distance chunk with shadows OFF and visibility_range_end culling.
		for ch_node: Node in greenery.get_children():
			if ch_node is Node3D:
				var created_g: Array[MeshInstance3D] = MeshBatcher.batch_subtree(ch_node as Node3D, {
					"batch_prefix": ch_node.name + "Batched",
					"detail_texture": grass_tex,
					"uv_scale": Vector3(2.0, 2.0, 2.0),
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				for gmi: MeshInstance3D in created_g:
					gmi.visibility_range_end = 360.0
					gmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		MeshBatcher.disable_shadows_recursive(greenery)

	# Waterfalls: batch ChuteRocks and MistPlumes (preserving PlungeSpray) & disable shadows.
	_mist_groups.clear()
	_mist_nodes.clear()
	var wf_root: Node3D = get_node_or_null("Waterfalls") as Node3D
	if wf_root != null:
		MeshBatcher.disable_shadows_recursive(wf_root)
		var wf_i: int = 0
		for wf: Node in wf_root.get_children():
			var cr: Node3D = wf.get_node_or_null("ChuteRocks") as Node3D
			if cr != null:
				MeshBatcher.batch_subtree(cr, {
					"batch_prefix": "ChuteRocksBatched",
					"detail_texture": masonry_tex,
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
			var mp: Node3D = wf.get_node_or_null("MistPlumes") as Node3D
			if mp != null:
				MeshBatcher.batch_subtree(mp, {
					"preserve_names": ["PlungeSpray"],
					"batch_prefix": "MistPlumesBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				_mist_groups.append({"node": mp, "base_y": mp.position.y, "phase": float(wf_i) * 1.7})
			wf_i += 1

	# Whirlpools: batch flecks into 1 rotating mesh per whirlpool (VortexFunnel uses ShaderMaterial so stays intact).
	_whirlpool_spinners.clear()
	var wp_root: Node3D = get_node_or_null("Whirlpools") as Node3D
	if wp_root != null:
		var wp_i: int = 0
		for wp: Node in wp_root.get_children():
			if wp is Node3D:
				var created_wp: Array[MeshInstance3D] = MeshBatcher.batch_subtree(wp as Node3D, {
					"preserve_names": ["VortexFunnel"],
					"batch_prefix": "WhirlpoolFlecks",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				MeshBatcher.disable_shadows_recursive(wp)
				var omega: float = 2.6 if (wp_i % 2 == 0) else -2.6
				if wp_i < _whirlpool_nodes.size():
					var fl_arr: Array = _whirlpool_nodes[wp_i].get("flecks", [])
					if not fl_arr.is_empty():
						omega = float((fl_arr[0] as Dictionary).get("omega", omega))
				for cmi: MeshInstance3D in created_wp:
					_whirlpool_spinners.append({"node": cmi, "omega": omega})
			wp_i += 1
	_whirlpool_nodes.clear()

	# Pack all PowerUpBuoys and RiverMines into 2 MultiMeshInstance3Ds.
	_buoy_keys.clear()
	_buoy_base_pos.clear()
	_buoy_mmi = _pack_dict_props_to_multimesh(_buoy_nodes, _buoy_keys, _buoy_base_pos, "PowerUpBuoys", "ZambeziBuoysMMI")
	_buoy_nodes.clear()

	_mine_keys.clear()
	_mine_base_pos.clear()
	_mine_mmi = _pack_dict_props_to_multimesh(_mine_nodes, _mine_keys, _mine_base_pos, "RiverMines", "ZambeziMinesMMI")
	_mine_nodes.clear()

	# Batch JumpRamps into 1 mesh & section gates.
	var jr: Node3D = get_node_or_null("JumpRamps") as Node3D
	if jr != null:
		MeshBatcher.batch_subtree(jr, {
			"batch_prefix": "JumpRampsBatched",
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})
	for gate_name: String in ["SectionGate_1", "SectionGate_2", "FinishLine"]:
		var gn: Node3D = get_node_or_null(gate_name) as Node3D
		if gn != null:
			MeshBatcher.batch_subtree(gn, {
				"batch_prefix": gate_name + "Batched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})

func _pack_dict_props_to_multimesh(prop_dict: Dictionary, out_keys: Array, out_positions: Array[Vector3], group_name: String, mmi_name: String) -> MultiMeshInstance3D:
	if prop_dict.is_empty():
		return null
	var keys: Array = prop_dict.keys()
	var first_info: Dictionary = prop_dict[keys[0]]
	var proto_node: Node3D = first_info["node"] as Node3D
	if proto_node == null:
		return null
	var orig_pos: Vector3 = proto_node.position
	proto_node.position = Vector3.ZERO
	proto_node.rotation = Vector3.ZERO
	var created: Array[MeshInstance3D] = MeshBatcher.batch_subtree(proto_node, {
		"batch_prefix": mmi_name + "Proto",
		"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	})
	proto_node.position = orig_pos
	if created.is_empty() or created[0].mesh == null:
		return null
	var proto_mesh: ArrayMesh = created[0].mesh as ArrayMesh
	if created[0].material_override != null:
		proto_mesh.surface_set_material(0, created[0].material_override)
	for k: int in range(1, created.size()):
		var extra: MeshInstance3D = created[k]
		if extra.mesh != null and extra.mesh.get_surface_count() > 0:
			var arr: Array = extra.mesh.surface_get_arrays(0)
			var sidx: int = proto_mesh.get_surface_count()
			proto_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			if extra.material_override != null:
				proto_mesh.surface_set_material(sidx, extra.material_override)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = proto_mesh
	mm.instance_count = keys.size()
	for i: int in range(keys.size()):
		var info: Dictionary = prop_dict[keys[i]]
		var h: Node3D = info["node"] as Node3D
		var p: Vector3 = h.position
		out_keys.append(keys[i])
		out_positions.append(p)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		if h.get_parent() != null:
			h.get_parent().remove_child(h)
		h.free()

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = mmi_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grp: Node = get_node_or_null(group_name)
	if grp != null:
		grp.add_child(mmi)
	else:
		add_child(mmi)
	return mmi
