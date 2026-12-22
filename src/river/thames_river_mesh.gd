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

func _ready() -> void:
	if get_child_count() == 0:
		build(null)

## Builds (or rebuilds) the whole course. Pass null to create the default Thames field.
func build(field: ThamesRiverFlowField) -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	flow_field = field if field != null else ThamesRiverFlowField.new()
	_st_count_bank = 0
	_st_count_wall = 0
	_build_water()
	_build_banks_and_walls()
	_build_bridges()
	_build_section_arches()
	_build_finish()
	_build_jump_ramps()
	_build_powerup_buoys()
	_build_river_mines()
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
			var smp: RiverSample = flow_field.sample_at(c + right * (lat * hw))
			p.y = smp.water_height - 0.02
			st.set_uv(Vector2(lat * (1.0 + ext), s))
			st.set_color(Color(smp.flow_velocity.length() / base / SPEED_COLOR_SCALE, smp.turbulence, absf(lat), 1.0))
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

func _build_bridges() -> void:
	var stone: StandardMaterial3D = _mat(Color(0.72, 0.68, 0.60), 0.9)
	var stone_dark: StandardMaterial3D = _mat(Color(0.55, 0.52, 0.47), 0.9)
	var idx: int = 0
	for bs: float in flow_field.get_bridge_positions_s():
		idx += 1
		var bridge: Node3D = Node3D.new()
		bridge.name = "Bridge%d" % idx
		add_child(bridge)
		_place(bridge, bs, 0.0, 0.0)
		var hw: float = flow_field.half_width_at_s(bs)
		var span: float = (hw + BANK_SLOPE_WIDTH + 4.0) * 2.0
		var deck_y: float = 7.0
		var depth: float = 9.0
		# Deck.
		_box(bridge, Vector3(span, 1.0, depth), Vector3(0.0, deck_y, 0.0), stone)
		# Parapets.
		for z: float in [-depth * 0.5 + 0.3, depth * 0.5 - 0.3]:
			_box(bridge, Vector3(span, 1.1, 0.5), Vector3(0.0, deck_y + 1.05, z), stone_dark)
		# Piers in the river and abutments on the banks.
		var pier_x: Array[float] = [-hw - 1.5, -hw * 0.36, hw * 0.36, hw + 1.5]
		for px: float in pier_x:
			_box(bridge, Vector3(3.0, deck_y, depth + 1.0), Vector3(px, deck_y * 0.5 - 0.5, 0.0), stone_dark)
			# Cutwater noses.
			_box(bridge, Vector3(1.6, deck_y - 1.0, depth + 3.0), Vector3(px, (deck_y - 1.0) * 0.5 - 0.5, 0.0), stone_dark)
		# Clean high stone girders & spandrel brackets under the deck (wide open river clearance, no hanging loops!)
		for a: int in pier_x.size() - 1:
			var x0: float = pier_x[a] + 1.5
			var x1: float = pier_x[a + 1] - 1.5
			var cx: float = (x0 + x1) * 0.5
			var span_w: float = maxf(x1 - x0, 1.0)
			_box(bridge, Vector3(span_w, 0.55, depth - 0.8), Vector3(cx, deck_y - 0.72, 0.0), stone)
		# Lamp posts on the parapets.
		var lamp: StandardMaterial3D = _mat(Color(0.12, 0.14, 0.16), 0.5)
		for lx: float in [-hw * 0.7, 0.0, hw * 0.7]:
			_box(bridge, Vector3(0.25, 3.2, 0.25), Vector3(lx, deck_y + 3.1, 0.0), lamp)
			var bulb: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 0.4
			sm.height = 0.8
			bulb.mesh = sm
			var glow: StandardMaterial3D = _mat(Color(1.0, 0.92, 0.6), 0.3)
			glow.emission_enabled = true
			glow.emission = Color(1.0, 0.88, 0.5)
			bulb.material_override = glow
			bulb.position = Vector3(lx, deck_y + 4.9, 0.0)
			bridge.add_child(bulb)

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
		tm.rings = 16
		tm.ring_segments = 8
		base_ring.mesh = tm
		base_ring.material_override = base_mat
		base_ring.position = Vector3(0.0, 0.18, 0.0)
		root_node.add_child(base_ring)

		# Glowing cyan beacon ring above the water
		var halo: MeshInstance3D = MeshInstance3D.new()
		var tm2: TorusMesh = TorusMesh.new()
		tm2.inner_radius = 1.05
		tm2.outer_radius = 1.25
		tm2.rings = 16
		tm2.ring_segments = 6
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
func update_props(time_sec: float, buoy_cooldowns: Dictionary = {}, mine_cooldowns: Dictionary = {}) -> void:
	for i: int in _buoy_nodes.size():
		var bn: Node3D = _buoy_nodes[i]
		var cd: float = float(buoy_cooldowns.get(i, 0.0))
		bn.visible = cd <= 0.01
		if bn.visible:
			bn.position.y = sin(time_sec * 2.8 + float(i) * 1.3) * 0.18
			if i < _buoy_cores.size():
				_buoy_cores[i].rotation.y = time_sec * 2.2 + float(i)
	for j: int in _mine_nodes.size():
		var mn: Node3D = _mine_nodes[j]
		var mcd: float = float(mine_cooldowns.get(j, 0.0))
		if mcd > 0.01:
			# Briefly submerged after detonation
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
