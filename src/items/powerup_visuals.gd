## High-craft sculpted 3D power-up visuals for Keersy River Race v0.4.0 (src/items/).
## Uses smooth lofted SurfaceTool organic ArrayMeshes with vertex counter-shading,
## wet clearcoat specular materials, and animated swimming kinematics:
##   - Humpback Whale: smooth curved cetacean body (dark slate-blue wet back, pale
##     pleated throat/belly), knobby rostrum tubercles, long curved white-edged pectoral
##     flippers, sculpted notched crescent tail fluke beating up & down, bow-wave wake & spout!
##   - Great White Shark: sleek hydrodynamic torpedo body with sharp steel-grey / crisp-white
##     counter-shading, iconic tall curved dorsal fin slicing the surface, gill slits & dark eyes,
##     swept pectorals, asymmetric crescent caudal fin swishing side-to-side, foaming wake!
##   - Iron Cannonball: polished cast-iron sphere with glowing trail, smoke puff & water-skim spray!
class_name PowerUpVisuals
extends RefCounted

static func _mat(col: Color, rough: float = 0.35, metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0, vcolor: bool = false, clearcoat: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.vertex_color_use_as_albedo = vcolor
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.14
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

static func _mesh_part(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, p_name: String = "") -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	if not p_name.is_empty():
		mi.name = p_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	return mi

## Lofts a smooth closed organic body from an array of cross-section stations:
## Each station: [z, y_center, rx, ry_top, ry_bot, dorsal_col, ventral_col]
static func _loft_organic_body(stations: Array, radial_segs: int = 20, pleat_amp: float = 0.0, sharp_countershade: bool = false) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var cols: Array = []
	for si: int in range(stations.size()):
		var s: Array = stations[si]
		var z: float = float(s[0])
		var yc: float = float(s[1])
		var rx: float = float(s[2])
		var ryt: float = float(s[3])
		var ryb: float = float(s[4])
		var d_col: Color = s[5]
		var v_col: Color = s[6]
		var ring: PackedVector3Array = PackedVector3Array()
		var cring: PackedColorArray = PackedColorArray()
		for ri: int in range(radial_segs):
			var a: float = float(ri) / float(radial_segs) * TAU
			var ca: float = cos(a)
			var sa: float = sin(a) # +1 = dorsal top, -1 = ventral belly
			var ry: float = ryt if sa >= 0.0 else ryb
			var r_mod: float = 1.0
			# Pleated ventral throat grooves on Humpback Whale
			if pleat_amp > 0.0 and sa < -0.15 and z < 0.6 and z > -2.8:
				var groove: float = sin(a * 16.0) * pleat_amp * (-sa)
				r_mod += groove
			var vx: float = ca * rx * r_mod
			var vy: float = yc + sa * ry * r_mod
			ring.append(Vector3(vx, vy, z))
			var blend: float
			if sharp_countershade:
				blend = clampf((sa + 0.14) / 0.24, 0.0, 1.0)
			else:
				blend = clampf((sa + 0.35) / 0.70, 0.0, 1.0)
			var vc: Color = v_col.lerp(d_col, blend)
			if pleat_amp > 0.0 and sa < -0.15 and z < 0.6 and z > -2.8:
				vc = vc.darkened(0.08 * maxf(0.0, -sin(a * 16.0)))
			cring.append(vc)
		rings.append(ring)
		cols.append(cring)

	for si: int in range(stations.size() - 1):
		var r0: PackedVector3Array = rings[si]
		var r1: PackedVector3Array = rings[si + 1]
		var c0: PackedColorArray = cols[si]
		var c1: PackedColorArray = cols[si + 1]
		for ri: int in range(radial_segs):
			var rn: int = (ri + 1) % radial_segs
			st.set_color(c0[ri]); st.add_vertex(r0[ri])
			st.set_color(c1[ri]); st.add_vertex(r1[ri])
			st.set_color(c1[rn]); st.add_vertex(r1[rn])

			st.set_color(c0[ri]); st.add_vertex(r0[ri])
			st.set_color(c1[rn]); st.add_vertex(r1[rn])
			st.set_color(c0[rn]); st.add_vertex(r0[rn])

	st.generate_normals()
	return st.commit()

## Lofts a curved swept fin/flipper/fluke from spanwise airfoil stations:
## Each station: [x, y, z_lead, z_trail, thickness, color]
static func _loft_fin(stations: Array) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var cols: Array = []
	for si: int in range(stations.size()):
		var s: Array = stations[si]
		var x: float = float(s[0])
		var y: float = float(s[1])
		var zl: float = float(s[2])
		var zt: float = float(s[3])
		var th: float = float(s[4])
		var col: Color = s[5]
		var zm: float = lerpf(zl, zt, 0.34)
		# 6-point smooth airfoil cross-section
		var r: PackedVector3Array = PackedVector3Array([
			Vector3(x, y, zl),
			Vector3(x, y + th * 0.55, zm),
			Vector3(x, y + th * 0.20, lerpf(zm, zt, 0.65)),
			Vector3(x, y, zt),
			Vector3(x, y - th * 0.16, lerpf(zm, zt, 0.65)),
			Vector3(x, y - th * 0.42, zm),
		])
		rings.append(r)
		cols.append(col)
	var n: int = 6
	for si: int in range(stations.size() - 1):
		var r0: PackedVector3Array = rings[si]
		var r1: PackedVector3Array = rings[si + 1]
		var c0: Color = cols[si]
		var c1: Color = cols[si + 1]
		for i: int in range(n):
			var j: int = (i + 1) % n
			st.set_color(c0); st.add_vertex(r0[i])
			st.set_color(c1); st.add_vertex(r1[i])
			st.set_color(c1); st.add_vertex(r1[j])
			st.set_color(c0); st.add_vertex(r0[i])
			st.set_color(c1); st.add_vertex(r1[j])
			st.set_color(c0); st.add_vertex(r0[j])
	st.generate_normals()
	return st.commit()

## Lofts a vertical fin (shark dorsal fin or caudal tail lobe) from height stations:
## Each station: [y, z_lead, z_trail, half_thick, color]
static func _loft_vertical_fin(stations: Array) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var cols: Array = []
	for si: int in range(stations.size()):
		var s: Array = stations[si]
		var y: float = float(s[0])
		var zl: float = float(s[1])
		var zt: float = float(s[2])
		var ht: float = float(s[3])
		var col: Color = s[4]
		var zm: float = lerpf(zl, zt, 0.32)
		var r: PackedVector3Array = PackedVector3Array([
			Vector3(0.0, y, zl),
			Vector3(ht, y, zm),
			Vector3(ht * 0.45, y, lerpf(zm, zt, 0.62)),
			Vector3(0.0, y, zt),
			Vector3(-ht * 0.45, y, lerpf(zm, zt, 0.62)),
			Vector3(-ht, y, zm),
		])
		rings.append(r)
		cols.append(col)
	var n: int = 6
	for si: int in range(stations.size() - 1):
		var r0: PackedVector3Array = rings[si]
		var r1: PackedVector3Array = rings[si + 1]
		var c0: Color = cols[si]
		var c1: Color = cols[si + 1]
		for i: int in range(n):
			var j: int = (i + 1) % n
			st.set_color(c0); st.add_vertex(r0[i])
			st.set_color(c1); st.add_vertex(r1[i])
			st.set_color(c1); st.add_vertex(r1[j])
			st.set_color(c0); st.add_vertex(r0[i])
			st.set_color(c1); st.add_vertex(r1[j])
			st.set_color(c0); st.add_vertex(r0[j])
	st.generate_normals()
	return st.commit()

## Builds a sculpted, smooth lofted 3D Humpback Whale facing -Z.
static func build_humpback_whale() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "HumpbackWhaleVisual"

	var whale_skin: StandardMaterial3D = _mat(Color.WHITE, 0.22, 0.08, Color.BLACK, 0.0, true, 0.85)
	var dorsal_c: Color = Color(0.11, 0.19, 0.30)
	var dorsal_hi: Color = Color(0.16, 0.25, 0.38)
	var belly_c: Color = Color(0.86, 0.90, 0.94)
	var flip_w: Color = Color(0.90, 0.94, 0.97)
	var spout_mat: StandardMaterial3D = _mat(Color(0.90, 0.98, 1.0, 0.78), 0.18, 0.0, Color(0.68, 0.94, 1.0), 0.55)
	spout_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var foam_mat: StandardMaterial3D = _mat(Color(0.94, 0.99, 1.0, 0.84), 0.20, 0.0, Color(0.75, 0.96, 1.0), 0.45)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var knob_mat: StandardMaterial3D = _mat(Color(0.18, 0.26, 0.36), 0.28, 0.06, Color.BLACK, 0.0, false, 0.65)
	var eye_mat: StandardMaterial3D = _mat(Color(0.03, 0.04, 0.06), 0.08, 0.2)

	# 1. Smooth 13-station lofted whale torso from rostrum tip (-3.6) to tail base (+2.8)
	var body_stations: Array = [
		[-3.65, 0.28, 0.05, 0.04, 0.04, dorsal_c, belly_c],
		[-3.35, 0.32, 0.58, 0.28, 0.24, dorsal_c, belly_c],
		[-2.75, 0.40, 1.08, 0.54, 0.48, dorsal_c, belly_c],
		[-1.95, 0.52, 1.38, 0.82, 0.74, dorsal_hi, belly_c],
		[-1.00, 0.64, 1.54, 1.02, 0.90, dorsal_hi, belly_c],
		[ 0.00, 0.68, 1.48, 1.04, 0.84, dorsal_hi, belly_c],
		[ 0.90, 0.62, 1.22, 0.92, 0.68, dorsal_c, Color(0.60, 0.68, 0.76)],
		[ 1.70, 0.52, 0.88, 0.70, 0.50, dorsal_c, Color(0.32, 0.40, 0.50)],
		[ 2.35, 0.44, 0.58, 0.48, 0.38, dorsal_c, dorsal_c],
		[ 2.85, 0.40, 0.40, 0.34, 0.30, dorsal_c, dorsal_c],
	]
	var body_mesh: ArrayMesh = _loft_organic_body(body_stations, 22, 0.045, false)
	root.add_child(_mesh_part(body_mesh, whale_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Torso"))

	# Characteristic Humpback rostrum tubercles (knobs along upper snout!)
	var knob_m: SphereMesh = SphereMesh.new()
	knob_m.radius = 0.11; knob_m.height = 0.18; knob_m.radial_segments = 8; knob_m.rings = 6
	for ki: int in range(5):
		var kz: float = -3.15 + float(ki) * 0.38
		var kx: float = 0.28 + float(ki) * 0.13
		root.add_child(_mesh_part(knob_m, knob_mat, Vector3(-kx, 0.56 + float(ki) * 0.05, kz), Vector3.ZERO, Vector3(1.0, 0.75, 1.2)))
		root.add_child(_mesh_part(knob_m, knob_mat, Vector3(kx, 0.56 + float(ki) * 0.05, kz), Vector3.ZERO, Vector3(1.0, 0.75, 1.2)))
	# Dark glossy eyes set near the jaw corner
	var eye_m: SphereMesh = SphereMesh.new(); eye_m.radius = 0.09; eye_m.height = 0.18
	root.add_child(_mesh_part(eye_m, eye_mat, Vector3(-1.26, 0.46, -1.95)))
	root.add_child(_mesh_part(eye_m, eye_mat, Vector3(1.26, 0.46, -1.95)))

	# Curved dorsal hump/fin ridge
	var hump_st: Array = [
		[0.00, -0.58, 0.75, 0.22, dorsal_c],
		[0.24, -0.35, 0.68, 0.16, dorsal_c],
		[0.48, -0.02, 0.66, 0.10, dorsal_hi],
		[0.64,  0.26, 0.70, 0.04, dorsal_hi],
	]
	root.add_child(_mesh_part(_loft_vertical_fin(hump_st), whale_skin, Vector3(0.0, 1.38, 1.05), Vector3.ZERO, Vector3.ONE, "DorsalHump"))

	# Iconic long curved white-edged Humpback pectoral flippers (left & right)
	for side: float in [-1.0, 1.0]:
		var flip_st: Array = [
			[side * 1.15,  0.14, -1.35, -0.20, 0.28, dorsal_c],
			[side * 1.85,  0.02, -1.05,  0.15, 0.22, flip_w],
			[side * 2.65, -0.14, -0.55,  0.55, 0.16, flip_w],
			[side * 3.35, -0.26,  0.15,  0.90, 0.10, flip_w],
			[side * 3.78, -0.30,  0.72,  1.05, 0.03, flip_w],
		]
		var fname: String = "PecLeft" if side < 0.0 else "PecRight"
		root.add_child(_mesh_part(_loft_fin(flip_st), whale_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, fname))

	# Animated tail peduncle + broad sculpted NOTCHED crescent tail fluke!
	var tail_pivot: Node3D = Node3D.new()
	tail_pivot.name = "TailPivot"
	tail_pivot.position = Vector3(0.0, 0.40, 2.72)
	root.add_child(tail_pivot)

	var ped_stations: Array = [
		[0.00, 0.00, 0.40, 0.34, 0.30, dorsal_c, dorsal_c],
		[0.75, 0.02, 0.28, 0.28, 0.24, dorsal_c, dorsal_c],
		[1.48, 0.02, 0.20, 0.18, 0.16, dorsal_c, dorsal_c],
		[1.82, 0.00, 0.12, 0.10, 0.10, dorsal_c, dorsal_c],
	]
	tail_pivot.add_child(_mesh_part(_loft_organic_body(ped_stations, 14, 0.0, false), whale_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Peduncle"))

	# Sculpted notched two-lobe crescent whale fluke
	for fside: float in [-1.0, 1.0]:
		var fluke_st: Array = [
			[fside * 0.04, 0.00, 1.52, 2.12, 0.14, dorsal_c],   # Central fluke notch!
			[fside * 0.55, 0.03, 1.60, 2.55, 0.14, dorsal_c],
			[fside * 1.25, 0.06, 1.85, 2.68, 0.10, dorsal_hi],
			[fside * 1.88, 0.08, 2.25, 2.74, 0.05, flip_w],
			[fside * 2.22, 0.08, 2.62, 2.80, 0.02, flip_w],
		]
		tail_pivot.add_child(_mesh_part(_loft_fin(fluke_st), whale_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TailFluke_%s" % ("L" if fside < 0.0 else "R")))

	# Soft wispy V-shaped blowhole mist plumes (organic overlapping mist puffs, no hard caps!)
	var spout_root: Node3D = Node3D.new()
	spout_root.name = "Spout"
	spout_root.position = Vector3(0.0, 1.12, -1.75)
	root.add_child(spout_root)
	var mist_soft: StandardMaterial3D = _mat(Color(0.92, 0.98, 1.0, 0.52), 0.35, 0.0, Color(0.75, 0.95, 1.0), 0.35)
	mist_soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var puff_m: SphereMesh = SphereMesh.new(); puff_m.radius = 0.32; puff_m.height = 0.64; puff_m.radial_segments = 10; puff_m.rings = 6
	for pi: int in range(5):
		var pf: float = float(pi) / 4.0
		var py: float = 0.25 + pf * 1.65
		var spread: float = 0.08 + pf * 0.42
		var sc: float = 0.42 + pf * 0.95
		spout_root.add_child(_mesh_part(puff_m, mist_soft, Vector3(-spread, py, pf * 0.18), Vector3.ZERO, Vector3(sc, sc * 1.15, sc)))
		spout_root.add_child(_mesh_part(puff_m, mist_soft, Vector3(spread, py, pf * 0.18), Vector3.ZERO, Vector3(sc, sc * 1.15, sc)))

	# Dramatic foaming bow-wave collar & trailing wake V-plumes
	var wake_m: TorusMesh = TorusMesh.new()
	wake_m.inner_radius = 1.35; wake_m.outer_radius = 2.35; wake_m.rings = 20; wake_m.ring_segments = 8
	root.add_child(_mesh_part(wake_m, foam_mat, Vector3(0.0, 0.06, -0.45), Vector3.ZERO, Vector3(1.08, 0.24, 1.85), "WakeRing"))
	return root

## Animates a Humpback Whale visual (vertical swimming fluke beat, breaching pitch, pulsing spout).
static func animate_whale(node: Node3D, t: float) -> void:
	if node == null:
		return
	var tail: Node3D = node.get_node_or_null("TailPivot") as Node3D
	if tail != null:
		tail.rotation.x = sin(t * 7.2) * 0.36
	var spout: Node3D = node.get_node_or_null("Spout") as Node3D
	if spout != null:
		var pulse: float = 0.76 + 0.34 * absf(sin(t * 4.5))
		spout.scale = Vector3(pulse, 0.82 + 0.42 * absf(sin(t * 4.5)), pulse)

## Builds a sleek, sculpted 3D Great White Shark facing -Z with tall curved dorsal fin & counter-shading.
static func build_shark() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "SharkAttackVisual"

	var shark_skin: StandardMaterial3D = _mat(Color.WHITE, 0.20, 0.14, Color.BLACK, 0.0, true, 0.88)
	var steel_top: Color = Color(0.28, 0.34, 0.41)
	var steel_mid: Color = Color(0.34, 0.40, 0.47)
	var crisp_white: Color = Color(0.94, 0.96, 0.98)
	var fin_dark: Color = Color(0.20, 0.25, 0.31)
	var eye_mat: StandardMaterial3D = _mat(Color(0.02, 0.02, 0.03), 0.06, 0.25)
	var gill_mat: StandardMaterial3D = _mat(Color(0.14, 0.17, 0.21), 0.45, 0.0)
	var danger_mat: StandardMaterial3D = _mat(Color(1.0, 0.20, 0.16), 0.22, 0.0, Color(1.0, 0.16, 0.12), 0.85)
	var foam_mat: StandardMaterial3D = _mat(Color(0.94, 0.99, 1.0, 0.84), 0.18, 0.0, Color(0.76, 0.96, 1.0), 0.45)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# 1. Smooth 11-station hydrodynamic torpedo Great White body with sharp counter-shading
	var shark_stations: Array = [
		[-3.35, 0.16, 0.03, 0.03, 0.03, steel_top, crisp_white],
		[-2.95, 0.18, 0.32, 0.22, 0.16, steel_top, crisp_white],
		[-2.30, 0.22, 0.60, 0.44, 0.34, steel_mid, crisp_white],
		[-1.45, 0.28, 0.82, 0.64, 0.54, steel_mid, crisp_white],
		[-0.50, 0.32, 0.88, 0.72, 0.58, steel_mid, crisp_white],
		[ 0.45, 0.30, 0.76, 0.62, 0.48, steel_top, crisp_white],
		[ 1.25, 0.26, 0.54, 0.45, 0.36, steel_top, Color(0.84, 0.88, 0.92)],
		[ 1.95, 0.22, 0.32, 0.28, 0.24, steel_top, steel_mid],
	]
	var body_mesh: ArrayMesh = _loft_organic_body(shark_stations, 22, 0.0, true)
	root.add_child(_mesh_part(body_mesh, shark_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Torso"))

	# Dark predatory eyes & 5 sculpted gill slits per side!
	var eye_m: SphereMesh = SphereMesh.new(); eye_m.radius = 0.068; eye_m.height = 0.136
	root.add_child(_mesh_part(eye_m, eye_mat, Vector3(-0.52, 0.28, -2.35)))
	root.add_child(_mesh_part(eye_m, eye_mat, Vector3(0.52, 0.28, -2.35)))
	var gill_m: BoxMesh = BoxMesh.new(); gill_m.size = Vector3(0.03, 0.34, 0.035)
	for gi: int in range(5):
		var gz: float = -1.78 + float(gi) * 0.13
		root.add_child(_mesh_part(gill_m, gill_mat, Vector3(-0.77, 0.24, gz), Vector3(0.14, 0.0, 0.06)))
		root.add_child(_mesh_part(gill_m, gill_mat, Vector3(0.77, 0.24, gz), Vector3(0.14, 0.0, -0.06)))

	# Iconic TALL curved Great White Dorsal Fin slicing high out of the water!
	var dorsal_st: Array = [
		[0.00, -0.78, 0.72, 0.16, steel_top],
		[0.45, -0.52, 0.56, 0.13, fin_dark],
		[0.95, -0.18, 0.50, 0.09, fin_dark],
		[1.42,  0.18, 0.56, 0.05, fin_dark],
		[1.72,  0.48, 0.68, 0.02, fin_dark],
	]
	root.add_child(_mesh_part(_loft_vertical_fin(dorsal_st), shark_skin, Vector3(0.0, 0.78, -0.22), Vector3.ZERO, Vector3.ONE, "DorsalFin"))
	# Subtle crimson danger beacon accent at dorsal tip so the leader spots the 105 km/h shark immediately
	var tip_m: SphereMesh = SphereMesh.new(); tip_m.radius = 0.085; tip_m.height = 0.17
	root.add_child(_mesh_part(tip_m, danger_mat, Vector3(0.0, 2.48, 0.36), Vector3.ZERO, Vector3(0.75, 1.35, 1.35), "DorsalTip"))

	# Swept-back hydrodynamic pectoral fins (left & right)
	for side: float in [-1.0, 1.0]:
		var pec_st: Array = [
			[side * 0.66, 0.02, -1.20, -0.35, 0.16, steel_top],
			[side * 1.25, -0.08, -0.92, -0.18, 0.11, fin_dark],
			[side * 1.85, -0.18, -0.45,  0.08, 0.06, fin_dark],
			[side * 2.18, -0.22, -0.05,  0.22, 0.02, fin_dark],
		]
		root.add_child(_mesh_part(_loft_fin(pec_st), shark_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Pec_%s" % ("L" if side < 0.0 else "R")))

	# Animated flexing tail stalk + asymmetric crescent Great White caudal fin!
	var tail_pivot: Node3D = Node3D.new()
	tail_pivot.name = "TailPivot"
	tail_pivot.position = Vector3(0.0, 0.22, 1.88)
	root.add_child(tail_pivot)

	var t_stations: Array = [
		[0.00, 0.00, 0.32, 0.28, 0.24, steel_top, steel_mid],
		[0.65, 0.00, 0.20, 0.22, 0.18, steel_top, steel_mid],
		[1.15, 0.00, 0.12, 0.16, 0.14, fin_dark, fin_dark],
	]
	tail_pivot.add_child(_mesh_part(_loft_organic_body(t_stations, 12, 0.0, false), shark_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TailStalk"))

	# Tall upper crescent lobe + sleek lower lobe of Great White tail fin
	var upper_caudal: Array = [
		[0.00, 0.92, 1.56, 0.10, fin_dark],
		[0.48, 1.15, 1.66, 0.08, fin_dark],
		[0.98, 1.50, 1.85, 0.05, fin_dark],
		[1.42, 1.88, 2.08, 0.02, fin_dark],
	]
	tail_pivot.add_child(_mesh_part(_loft_vertical_fin(upper_caudal), shark_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "UpperLobe"))
	var lower_caudal: Array = [
		[ 0.00, 0.96, 1.52, 0.09, fin_dark],
		[-0.38, 1.16, 1.60, 0.06, fin_dark],
		[-0.78, 1.48, 1.74, 0.02, fin_dark],
	]
	tail_pivot.add_child(_mesh_part(_loft_vertical_fin(lower_caudal), shark_skin, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "LowerLobe"))

	# Aggressive foaming slicing wake collar & dorsal-fin spray
	var wake_m: TorusMesh = TorusMesh.new()
	wake_m.inner_radius = 0.82; wake_m.outer_radius = 1.62; wake_m.rings = 18; wake_m.ring_segments = 8
	root.add_child(_mesh_part(wake_m, foam_mat, Vector3(0.0, 0.05, -0.35), Vector3.ZERO, Vector3(0.95, 0.20, 2.05), "WakeRing"))
	var fin_spray: CylinderMesh = CylinderMesh.new(); fin_spray.top_radius = 0.34; fin_spray.bottom_radius = 0.10; fin_spray.height = 0.95; fin_spray.radial_segments = 10
	root.add_child(_mesh_part(fin_spray, foam_mat, Vector3(0.0, 0.38, 0.55), Vector3(0.85, 0.0, 0.0), Vector3.ONE, "FinSpray"))
	return root

## Animates a Great White Shark visual (rapid powerful side-to-side tail thrash!).
static func animate_shark(node: Node3D, t: float) -> void:
	if node == null:
		return
	var tail: Node3D = node.get_node_or_null("TailPivot") as Node3D
	if tail != null:
		tail.rotation.y = sin(t * 17.5) * 0.44

## Builds a polished 3D cast-iron cannonball with fiery ember trail, smoke puff & water-skim spray.
static func build_cannonball() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "CannonballVisual"

	var iron_mat: StandardMaterial3D = _mat(Color(0.12, 0.13, 0.16), 0.24, 0.92, Color.BLACK, 0.0, false, 0.6)
	var glow_mat: StandardMaterial3D = _mat(Color(1.0, 0.64, 0.16, 0.90), 0.2, 0.0, Color(1.0, 0.50, 0.08), 2.2)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var smoke_mat: StandardMaterial3D = _mat(Color(0.88, 0.90, 0.92, 0.55), 0.9, 0.0)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var spray_mat: StandardMaterial3D = _mat(Color(0.94, 0.99, 1.0, 0.82), 0.2, 0.0, Color(0.75, 0.95, 1.0), 0.4)
	spray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var ball_m: SphereMesh = SphereMesh.new()
	ball_m.radius = 0.48; ball_m.height = 0.96; ball_m.radial_segments = 18; ball_m.rings = 12
	root.add_child(_mesh_part(ball_m, iron_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "IronBall"))

	var trail_m: SphereMesh = SphereMesh.new()
	trail_m.radius = 0.30; trail_m.height = 0.60
	root.add_child(_mesh_part(trail_m, glow_mat, Vector3(0.0, 0.0, 0.52), Vector3.ZERO, Vector3(0.82, 0.82, 1.75), "TrailGlow"))

	var smoke_m: SphereMesh = SphereMesh.new()
	smoke_m.radius = 0.38; smoke_m.height = 0.76
	root.add_child(_mesh_part(smoke_m, smoke_mat, Vector3(0.0, 0.08, 1.05), Vector3.ZERO, Vector3(0.9, 0.8, 1.4), "SmokeTrail"))

	var spray_m: TorusMesh = TorusMesh.new()
	spray_m.inner_radius = 0.36; spray_m.outer_radius = 0.92
	root.add_child(_mesh_part(spray_m, spray_mat, Vector3(0.0, -0.45, 0.15), Vector3.ZERO, Vector3(1.0, 0.2, 1.35), "SkimSpray"))
	return root
