## Zambezi Gorge 3D procedural canyon & whitewater mesh builder (v0.3.0, src/river/).
## Builds the elevation-following water ribbon (with frothy rapids), steep terracotta & basalt
## canyon gorge cliffs, lush tropical rim greenery, foaming 3D waterfall curtains + splash mist,
## animated spinning 3D whirlpool vortex rings, section gates, finish banner, ramps, buoys & mines.
class_name ZambeziRiverMesh
extends Node3D

const WATER_SHADER_PATH: String = "res://shaders/river_water.gdshader"

const ROW_STEP: float = 3.0
const WATER_COLS: int = 12
const BANK_WALL_HEIGHT: float = 1.6
const CLIFF_MID_HEIGHT: float = 11.0
const CLIFF_TOP_HEIGHT: float = 22.0
const CLIFF_OUTER_W: float = 24.0

var flow_field: ZambeziRiverFlowField = null
var water_material: ShaderMaterial = null
var water_mesh_instance: MeshInstance3D = null

var _buoy_nodes: Dictionary = {}
var _mine_nodes: Dictionary = {}
var _whirlpool_nodes: Array[Dictionary] = []
var _mist_nodes: Array[Node3D] = []

func build(field: ZambeziRiverFlowField) -> void:
	flow_field = field
	for c: Node in get_children():
		c.queue_free()
	_buoy_nodes.clear()
	_mine_nodes.clear()
	_whirlpool_nodes.clear()
	_mist_nodes.clear()

	_build_water()
	_build_canyon_cliffs()
	_build_greenery()
	_build_waterfalls()
	_build_whirlpools()
	_build_section_arches()
	_build_finish()
	_build_jump_ramps()
	_build_powerup_buoys()
	_build_river_mines()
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
	while s < length:
		out.append(s)
		# Higher resolution through waterfall drops so the waterfall curve is silky smooth!
		var step: float = ROW_STEP
		for wf: Dictionary in flow_field.get_waterfalls():
			var ws: float = float(wf["s"])
			var dl: float = float(wf["drop_len"])
			if s >= ws - 8.0 and s <= ws + dl + 8.0:
				step = 1.2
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

func _add_mesh(mesh_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi

func _build_water() -> void:
	var rows: PackedFloat32Array = _rows()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cols_plus: int = WATER_COLS + 1
	for r: int in range(rows.size()):
		var s: float = rows[r]
		var f: Array = _frame(s)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		var rap: float = flow_field.rapids_intensity_at(s)
		var in_wf: bool = false
		for wf: Dictionary in flow_field.get_waterfalls():
			var ws: float = float(wf["s"])
			var dl: float = float(wf["drop_len"])
			if s >= ws - 2.0 and s <= ws + dl + 6.0:
				in_wf = true
				break
		for c: int in range(cols_plus):
			var lat: float = lerpf(-1.0, 1.0, float(c) / float(WATER_COLS))
			var pos: Vector3 = center + right * (lat * hw)
			var sample: RiverSample = flow_field.sample_at(pos)
			var speed_ratio: float = sample.flow_velocity.length() / ZambeziRiverFlowField.BASE_FLOW
			if in_wf:
				speed_ratio = maxf(speed_ratio, 2.2)
			var turb_vis: float = clampf(sample.turbulence + 0.25 * rap + (0.45 if in_wf else 0.0), 0.0, 1.0)
			st.set_color(Color(clampf(speed_ratio / 2.5, 0.0, 1.0), turb_vis, 0.0, 1.0))
			st.set_uv(Vector2(lat, s))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(pos.x, center.y, pos.z))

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
	# Vibrant tropical whitewater palette for Zambezi Gorge!
	mat.set_shader_parameter(&"deep_color", Color(0.02, 0.26, 0.38))
	mat.set_shader_parameter(&"mid_color", Color(0.04, 0.48, 0.56))
	mat.set_shader_parameter(&"fast_color", Color(0.24, 0.86, 0.96))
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

	# Dark basalt lower river walls + warm terracotta upper canyon cliffs
	for side: float in [-1.0, 1.0]:
		var base_b: int = 0 if side < 0.0 else rows.size() * 3
		var base_c: int = 0 if side < 0.0 else rows.size() * 3
		for r: int in range(rows.size()):
			var s: float = rows[r]
			var f: Array = _frame(s)
			var center: Vector3 = f[0]
			var right: Vector3 = f[2]
			var hw: float = f[3]
			var out_v: Vector3 = right * side
			var y0: float = center.y
			var wobble: float = sin(s * 0.06 + side * 1.7) * 2.4 + cos(s * 0.13) * 1.2

			# Lower dark basalt rock wall (waterline -> mid ledge)
			var b0: Vector3 = center + out_v * (hw - 0.4) + Vector3(0.0, -1.8, 0.0)
			var b1: Vector3 = center + out_v * (hw + 1.2) + Vector3(0.0, BANK_WALL_HEIGHT + 1.5, 0.0)
			var b2: Vector3 = center + out_v * (hw + 5.0 + wobble * 0.4) + Vector3(0.0, CLIFF_MID_HEIGHT + wobble * 0.4, 0.0)
			for p: Vector3 in [b0, b1, b2]:
				basalt_st.add_vertex(p)

			# Upper terracotta sandstone canyon rim (mid ledge -> high canyon rim)
			var c0: Vector3 = b2
			var c1: Vector3 = center + out_v * (hw + 11.0 + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + wobble * 0.7, 0.0)
			var c2: Vector3 = center + out_v * (hw + CLIFF_OUTER_W + wobble) + Vector3(0.0, CLIFF_TOP_HEIGHT + 2.0, 0.0)
			for p2: Vector3 in [c0, c1, c2]:
				cliff_st.add_vertex(p2)

		var flip: bool = side > 0.0
		_strip_indices(basalt_st, base_b, rows.size(), 3, flip)
		_strip_indices(cliff_st, base_c, rows.size(), 3, flip)

	basalt_st.generate_normals()
	cliff_st.generate_normals()
	_add_mesh("BasaltWalls", basalt_st.commit(), _mat(Color(0.24, 0.22, 0.23), 0.92))
	_add_mesh("CanyonCliffs", cliff_st.commit(), _mat(Color(0.68, 0.34, 0.20), 0.90))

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
	var length: float = flow_field.get_length()
	var s: float = 30.0
	var idx: int = 0
	while s < length - 30.0:
		var f: Array = _frame(s)
		var center: Vector3 = f[0]
		var right: Vector3 = f[2]
		var hw: float = f[3]
		for side: float in [-1.0, 1.0]:
			var tree: Node3D = Node3D.new()
			var ledge_y: float = (CLIFF_MID_HEIGHT + 0.5) if (idx % 2 == 0) else (CLIFF_TOP_HEIGHT + 0.2)
			var out_dist: float = hw + (6.5 if (idx % 2 == 0) else 13.0) + sin(float(idx) * 2.1) * 1.5
			tree.position = center + right * (side * out_dist) + Vector3(0.0, ledge_y, 0.0)
			root.add_child(tree)

			var trunk: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.25; cm.bottom_radius = 0.42; cm.height = 4.2
			trunk.mesh = cm
			trunk.position = Vector3(0.0, 2.1, 0.0)
			trunk.material_override = trunk_mat
			tree.add_child(trunk)

			var canopy: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 2.8 if (idx % 3 != 0) else 3.4
			sm.height = 2.2
			canopy.mesh = sm
			canopy.position = Vector3(0.0, 4.4, 0.0)
			canopy.material_override = leaf_bright if ((idx + int(side > 0.0)) % 2 == 0) else leaf_dark
			tree.add_child(canopy)
		s += 48.0
		idx += 1

func _build_waterfalls() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Waterfalls"
	add_child(root)

	var foam_mat: StandardMaterial3D = StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.92, 0.98, 1.0, 0.90)
	foam_mat.emission_enabled = true
	foam_mat.emission = Color(0.60, 0.88, 1.0)
	foam_mat.emission_energy_multiplier = 0.35
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.roughness = 0.25

	var mist_mat: StandardMaterial3D = StandardMaterial3D.new()
	mist_mat.albedo_color = Color(0.96, 0.99, 1.0, 0.55)
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var lip_rock_mat: StandardMaterial3D = _mat(Color(0.20, 0.18, 0.19), 0.92)

	for wf: Dictionary in flow_field.get_waterfalls():
		var idx: int = int(wf["index"])
		var s_lip: float = float(wf["s"])
		var drop_m: float = float(wf["drop_m"])
		var drop_len: float = float(wf["drop_len"])
		var hw: float = float(wf["half_width"])

		var holder: Node3D = Node3D.new()
		holder.name = "Waterfall_%d" % idx
		root.add_child(holder)
		_place(holder, s_lip + drop_len * 0.5, 0.0, 0.0)

		# Frothy waterfall curtain ribs spanning the full gorge width
		for k: int in range(-4, 5):
			var rib: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(hw * 0.22, drop_m * 0.95, 1.2)
			rib.mesh = bm
			rib.position = Vector3(float(k) * (hw * 0.22), 0.0, -drop_len * 0.12 + sin(float(k) * 1.3) * 0.8)
			rib.rotation.x = 0.42
			rib.material_override = foam_mat
			holder.add_child(rib)

		# Lip boulders framing both sides of the waterfall crest
		for side: float in [-1.0, 1.0]:
			var rock: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 3.2; sm.height = 4.6
			rock.mesh = sm
			rock.position = Vector3(side * (hw + 1.2), drop_m * 0.45, drop_len * 0.48)
			rock.material_override = lip_rock_mat
			holder.add_child(rock)

		# Plunge pool mist & spray clouds at the bottom of the drop
		var mist_group: Node3D = Node3D.new()
		mist_group.position = Vector3(0.0, -drop_m * 0.42, -drop_len * 0.55)
		holder.add_child(mist_group)
		for m_i: int in range(7):
			var puff: MeshInstance3D = MeshInstance3D.new()
			var pm: SphereMesh = SphereMesh.new()
			pm.radius = 2.6 + float(m_i % 3) * 0.9
			pm.height = 2.4 + float(m_i % 2) * 0.8
			puff.mesh = pm
			var frac: float = (float(m_i) / 6.0) * 2.0 - 1.0
			puff.position = Vector3(frac * (hw * 0.82), 0.6 + float(m_i % 2) * 0.8, sin(float(m_i) * 1.9) * 2.2)
			puff.material_override = mist_mat
			mist_group.add_child(puff)
		_mist_nodes.append(mist_group)

func _build_whirlpools() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Whirlpools"
	add_child(root)

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.86, 0.98, 1.0, 0.85)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.30, 0.85, 0.98)
	ring_mat.emission_energy_multiplier = 0.65
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.01, 0.14, 0.24, 0.92)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for wp: Dictionary in flow_field.get_whirlpools():
		var idx: int = int(wp["index"])
		var pos: Vector3 = wp["pos"]
		var rad: float = float(wp["radius"])
		var spin_dir: float = float(wp["spin_dir"])

		var holder: Node3D = Node3D.new()
		holder.name = "Whirlpool_%d" % idx
		holder.position = pos + Vector3(0.0, 0.08, 0.0)
		root.add_child(holder)

		# Dark vortex eye
		var eye: MeshInstance3D = MeshInstance3D.new()
		var em: CylinderMesh = CylinderMesh.new()
		em.top_radius = rad * 0.30; em.bottom_radius = rad * 0.12; em.height = 0.3
		eye.mesh = em
		eye.position = Vector3(0.0, -0.05, 0.0)
		eye.material_override = core_mat
		holder.add_child(eye)

		# Concentric swirling foam rings + spiral arms
		var spinner: Node3D = Node3D.new()
		holder.add_child(spinner)
		for ring_i: int in range(3):
			var tm: TorusMesh = TorusMesh.new()
			var rr: float = rad * (0.42 + 0.26 * float(ring_i))
			tm.inner_radius = maxf(rr - 0.36, 0.3)
			tm.outer_radius = rr + 0.36
			var ring_mi: MeshInstance3D = MeshInstance3D.new()
			ring_mi.mesh = tm
			ring_mi.scale = Vector3(1.0, 0.18, 1.0)
			ring_mi.material_override = ring_mat
			spinner.add_child(ring_mi)

		# 4 curved foam spokes so rotation is unmistakable!
		for spoke: int in range(4):
			var ang: float = float(spoke) * (PI * 0.5)
			var arm: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(rad * 0.72, 0.12, 0.55)
			arm.mesh = bm
			arm.position = Vector3(cos(ang) * rad * 0.45, 0.04, sin(ang) * rad * 0.45)
			arm.rotation.y = -ang + 0.45 * spin_dir
			arm.material_override = ring_mat
			spinner.add_child(arm)

		_whirlpool_nodes.append({"spinner": spinner, "spin_dir": spin_dir})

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

func _build_jump_ramps() -> void:
	var root: Node3D = Node3D.new()
	root.name = "JumpRamps"
	add_child(root)
	var wood_mat: StandardMaterial3D = _mat(Color(0.84, 0.52, 0.18), 0.65)
	var stripe_mat: StandardMaterial3D = _mat(Color(1.0, 0.92, 0.16), 0.35)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.80, 0.10)
	stripe_mat.emission_energy_multiplier = 0.35
	var pontoon_mat: StandardMaterial3D = _mat(Color(0.92, 0.28, 0.16), 0.45)

	for ramp: Dictionary in flow_field.get_jump_ramps():
		var idx: int = int(ramp["index"])
		var hw: float = float(ramp["half_width_m"])
		var length: float = float(ramp["length_m"])
		var holder: Node3D = Node3D.new()
		holder.name = "JumpRamp_%d" % idx
		holder.position = ramp["pos"]
		holder.rotation.y = float(ramp["yaw"])
		root.add_child(holder)

		var deck: MeshInstance3D = _box(holder, Vector3(hw * 2.0, 0.35, length), Vector3(0.0, 0.72, 0.0), wood_mat)
		deck.rotation.x = 0.19
		var chevron: MeshInstance3D = _box(holder, Vector3(hw * 1.45, 0.38, 1.3), Vector3(0.0, 1.25, -length * 0.32), stripe_mat)
		chevron.rotation.x = 0.19
		for side: float in [-1.0, 1.0]:
			_box(holder, Vector3(0.65, 0.75, length * 0.95), Vector3(side * (hw + 0.25), 0.12, 0.0), pontoon_mat)

func _build_powerup_buoys() -> void:
	var root: Node3D = Node3D.new()
	root.name = "PowerUpBuoys"
	add_child(root)

	for buoy: Dictionary in flow_field.get_powerup_buoys():
		var idx: int = int(buoy["index"])
		var item_id: int = int(buoy["item_id"])
		var col: Color = Color(0.18, 0.88, 1.0)
		match item_id:
			VesselState.ITEM_HOOK: col = Color(0.15, 0.90, 1.0)
			VesselState.ITEM_ANCHOR: col = Color(1.0, 0.45, 0.12)
			VesselState.ITEM_BOOST_SPEED: col = Color(0.22, 0.98, 0.38)
			VesselState.ITEM_BOOST_MANOEUVRE: col = Color(0.84, 0.32, 1.0)
			VesselState.ITEM_BOOST_MASS: col = Color(1.0, 0.82, 0.12)

		var holder: Node3D = Node3D.new()
		holder.name = "PowerUpBuoy_%d" % idx
		holder.position = buoy["pos"]
		root.add_child(holder)

		var ring_mat: StandardMaterial3D = _mat(col, 0.35)
		ring_mat.emission_enabled = true
		ring_mat.emission = col
		ring_mat.emission_energy_multiplier = 0.55

		var base_mi: MeshInstance3D = MeshInstance3D.new()
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = 0.72; tm.outer_radius = 1.28
		base_mi.mesh = tm
		base_mi.position = Vector3(0.0, 0.18, 0.0)
		base_mi.material_override = _mat(Color(0.96, 0.96, 0.98), 0.35)
		holder.add_child(base_mi)

		var orb: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.65; sm.height = 1.3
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
		body.mesh = sm
		body.position = Vector3(0.0, 0.42, 0.0)
		body.material_override = hull_mat
		holder.add_child(body)

		for dir: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var sp_mi: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.04; cm.bottom_radius = 0.24; cm.height = 0.75
			sp_mi.mesh = cm
			sp_mi.position = Vector3(0.0, 0.42, 0.0) + dir * 1.15
			if dir != Vector3.UP:
				sp_mi.basis = Basis(Vector3.UP.cross(dir).normalized(), PI * 0.5)
			sp_mi.material_override = spike_mat
			holder.add_child(sp_mi)

		_mine_nodes[idx] = {"node": holder, "base_y": holder.position.y}

func update_props(time_sec: float, buoy_cooldowns: Dictionary = {}, mine_cooldowns: Dictionary = {}) -> void:
	for wp: Dictionary in _whirlpool_nodes:
		var sp: Node3D = wp["spinner"]
		var sdir: float = float(wp["spin_dir"])
		sp.rotation.y = time_sec * 2.4 * sdir

	for m_i: int in range(_mist_nodes.size()):
		var mg: Node3D = _mist_nodes[m_i]
		mg.position.y = -4.2 + sin(time_sec * 2.2 + float(m_i)) * 0.55

	for idx: Variant in _buoy_nodes.keys():
		var info: Dictionary = _buoy_nodes[idx]
		var holder: Node3D = info["node"]
		var hidden: bool = buoy_cooldowns.has(idx)
		holder.visible = not hidden
		if not hidden:
			holder.position.y = float(info["base_y"]) + sin(time_sec * 2.8 + float(idx) * 0.9) * 0.16
			var orb: Node3D = info["orb"]
			orb.rotation.y = time_sec * 2.2 + float(idx)

	for midx: Variant in _mine_nodes.keys():
		var minfo: Dictionary = _mine_nodes[midx]
		var mholder: Node3D = minfo["node"]
		var mhidden: bool = mine_cooldowns.has(midx)
		mholder.visible = not mhidden
		if not mhidden:
			mholder.position.y = float(minfo["base_y"]) + sin(time_sec * 2.4 + float(midx) * 1.3) * 0.14
			mholder.rotation.y = time_sec * 0.75 + float(midx)
