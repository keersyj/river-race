## v0.4.1 high-craft 3D visuals for Thames river traffic (src/obstacles/).
##   - Racing scull: glossy navy/white shell with varnished wood deck & pointed bow/stern, sliding
##     seat on rails, aluminium outriggers, two sculling oars with painted club-colour blades that
##     dip (drive) and feather (recovery), blade splashes, and a rower in Thames club stripes + cap
##     leaning and sliding through the stroke. Bow faces local -Z.
##   - Narrowboat: long forest-green / crimson hull with cream coachline & gold trim, curved cabin
##     roof, brass chimney & stove pipe, brass-rimmed portholes, bow cratch deck with coiled rope,
##     stern cruiser deck with tiller, and a subtle foam wake.
class_name ThamesTrafficVisuals
extends RefCounted

const STROKE_RATE_HZ: float = 0.52   # ~31 strokes / minute racing cadence

static func _mat(col: Color, rough: float = 0.4, metal: float = 0.0, clearcoat: float = 0.0, emit: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.1
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

static func _mi(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, nm: String = "") -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	if not nm.is_empty():
		mi.name = nm
	return mi

static func _sphere(r: float, seg: int = 16) -> SphereMesh:
	var s: SphereMesh = SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(seg / 2, 4)
	return s

static func _cyl(rt: float, rb: float, h: float, seg: int = 14) -> CylinderMesh:
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c: CapsuleMesh = CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0 + 0.01)
	c.radial_segments = 14
	c.rings = 6
	return c

static func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b

static func _torus(ri: float, ro: float) -> TorusMesh:
	var t: TorusMesh = TorusMesh.new()
	t.inner_radius = ri
	t.outer_radius = ro
	t.rings = 20
	t.ring_segments = 10
	return t

## Rod between two points (cylinder along Y).
static func _rod(parent: Node3D, p0: Vector3, p1: Vector3, r: float, mat: Material, rt: float = -1.0) -> MeshInstance3D:
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.001:
		return null
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _cyl(r if rt < 0.0 else rt, r, length, 10)
	mi.material_override = mat
	var dir: Vector3 = diff / length
	var up_ref: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.95 else Vector3.UP
	var x_ax: Vector3 = up_ref.cross(dir).normalized()
	var z_ax: Vector3 = dir.cross(x_ax).normalized()
	mi.transform = Transform3D(Basis(x_ax, dir, z_ax), (p0 + p1) * 0.5)
	parent.add_child(mi)
	return mi

## Lofts a smooth hull along Z from stations [z, half_beam, deck_y, keel_y, shoulder (0..1 squareness)].
## Deck is closed across the top between -deck_half and +deck_half (open cockpit handled separately).
static func _loft_hull(stations: Array, segs: int, side_col: Color, bottom_col: Color, deck_col: Color, deck_ratio: float = 0.86) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var cols: Array = []
	for s: Array in stations:
		var z: float = float(s[0])
		var hb: float = maxf(float(s[1]), 0.004)
		var dy: float = float(s[2])
		var ky: float = float(s[3])
		var sq: float = float(s[4])
		var ring: PackedVector3Array = PackedVector3Array()
		var cr: PackedColorArray = PackedColorArray()
		var half: int = segs / 2
		# Starboard deck edge -> keel -> port deck edge (lower hull), then back across deck.
		for i: int in range(half + 1):
			var a: float = float(i) / float(half) * PI   # 0 = starboard deck edge, PI = port deck edge
			var cx: float = cos(a)
			var sy: float = sin(a)
			var ex: float = lerpf(1.0, 0.55, sq)
			var x: float = cx * hb * (1.0 if sq <= 0.0 else pow(absf(cx), ex) * signf(cx) if absf(cx) > 0.0001 else 0.0)
			if sq > 0.0:
				x = signf(cx) * pow(absf(cx), lerpf(1.0, 0.45, sq)) * hb
			var y: float = dy - sy * (dy - ky) * (1.0 if sq <= 0.0 else pow(absf(sy), lerpf(1.0, 0.5, sq)))
			ring.append(Vector3(x, y, z))
			var depth: float = clampf((dy - y) / maxf(dy - ky, 0.001), 0.0, 1.0)
			cr.append(side_col.lerp(bottom_col, smoothstep(0.55, 0.95, depth)))
		var deck_n: int = 4
		var xr: float = ring[half].x
		var yr: float = ring[half].y
		var xl: float = ring[0].x
		for k: int in range(1, deck_n):
			var u: float = float(k) / float(deck_n)
			ring.append(Vector3(lerpf(xr, xl, u), lerpf(yr, dy, u) + sin(u * PI) * 0.015, z))
			cr.append(deck_col)
		rings.append(ring)
		cols.append(cr)
	var n: int = (rings[0] as PackedVector3Array).size()
	for si: int in range(rings.size() - 1):
		var r0: PackedVector3Array = rings[si]
		var r1: PackedVector3Array = rings[si + 1]
		var c0: PackedColorArray = cols[si]
		var c1: PackedColorArray = cols[si + 1]
		for i: int in range(n):
			var j: int = (i + 1) % n
			st.set_color(c0[i]); st.add_vertex(r0[i])
			st.set_color(c1[i]); st.add_vertex(r1[i])
			st.set_color(c1[j]); st.add_vertex(r1[j])
			st.set_color(c0[i]); st.add_vertex(r0[i])
			st.set_color(c1[j]); st.add_vertex(r1[j])
			st.set_color(c0[j]); st.add_vertex(r0[j])
	# End caps
	for endi: int in [0, rings.size() - 1]:
		var rr: PackedVector3Array = rings[endi]
		var cc: PackedColorArray = cols[endi]
		var ctr: Vector3 = Vector3.ZERO
		for v: Vector3 in rr:
			ctr += v
		ctr /= float(rr.size())
		for i: int in range(n):
			var j: int = (i + 1) % n
			st.set_color(cc[i]); st.add_vertex(ctr)
			st.set_color(cc[i]); st.add_vertex(rr[i])
			st.set_color(cc[j]); st.add_vertex(rr[j])
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	return mesh

# =====================================================================================
# Racing scull
# =====================================================================================

static func build_scull(colorway: int = 0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "UpriverScull"

	var hull_col: Color = Color(0.46, 0.25, 0.10) if colorway == 0 else Color(0.95, 0.95, 0.93)
	var hull: StandardMaterial3D = _mat(hull_col, 0.18, 0.05, 0.9)
	var bottom: StandardMaterial3D = hull
	var deck_wood: StandardMaterial3D = _mat(Color(0.70, 0.46, 0.22), 0.28, 0.0, 0.7)
	var white: StandardMaterial3D = _mat(Color(0.95, 0.96, 0.97), 0.3, 0.0, 0.4)
	var alu: StandardMaterial3D = _mat(Color(0.78, 0.80, 0.83), 0.28, 0.85)
	var carbon: StandardMaterial3D = _mat(Color(0.08, 0.08, 0.09), 0.32, 0.2, 0.5)
	var dark: StandardMaterial3D = _mat(Color(0.10, 0.10, 0.12), 0.6)

	# Hull stations: z from bow (-Z) to stern (+Z). Long, needle-like, pointed both ends.
	var stations: Array = [
		[-3.95, 0.012, 0.20, 0.12, 0.0],
		[-3.80, 0.045, 0.21, 0.02, 0.0],
		[-3.40, 0.105, 0.215, -0.07, 0.0],
		[-2.80, 0.175, 0.21, -0.12, 0.0],
		[-2.00, 0.235, 0.20, -0.15, 0.0],
		[-1.20, 0.275, 0.19, -0.165, 0.0],
		[-0.40, 0.29, 0.185, -0.17, 0.0],
		[0.40, 0.29, 0.185, -0.17, 0.0],
		[1.20, 0.27, 0.19, -0.165, 0.0],
		[2.00, 0.225, 0.20, -0.15, 0.0],
		[2.70, 0.165, 0.21, -0.11, 0.0],
		[3.30, 0.095, 0.215, -0.05, 0.0],
		[3.70, 0.04, 0.22, 0.03, 0.0],
		[3.85, 0.012, 0.22, 0.14, 0.0],
	]
	var hull_mesh: ArrayMesh = _loft_hull(stations, 20, hull_col, hull_col.darkened(0.35), Color(0.70, 0.46, 0.22))
	var hull_mat: StandardMaterial3D = _mat(Color.WHITE, 0.18, 0.05, 0.9)
	hull_mat.vertex_color_use_as_albedo = true
	root.add_child(_mi(hull_mesh, hull_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Hull"))

	# White sheer stripe along the gunwale line (thin long strips both sides)
	var stripe_col: Color = Color(0.08, 0.14, 0.36)
	var stripe: StandardMaterial3D = _mat(stripe_col, 0.25, 0.0, 0.6)
	for sx: float in [-1.0, 1.0]:
		var prev: Vector3 = Vector3.ZERO
		var zs: Array = [-3.3, -2.4, -1.2, 0.0, 1.2, 2.4, 3.2]
		for i: int in range(zs.size()):
			var z: float = float(zs[i])
			var hb: float = _scull_beam_at(z)
			var p: Vector3 = Vector3(sx * (hb + 0.004), 0.165, z)
			if i > 0:
				_rod(root, prev, p, 0.012, stripe)
			prev = p

	# Cockpit: recessed dark interior between canvas decks, with slide rails
	var cockpit: StandardMaterial3D = _mat(Color(0.16, 0.11, 0.07), 0.55)
	root.add_child(_mi(_box(Vector3(0.40, 0.03, 1.75)), cockpit, Vector3(0.0, 0.05, 0.10), Vector3.ZERO, Vector3.ONE, "CockpitFloor"))
	for sx2: float in [-1.0, 1.0]:
		root.add_child(_mi(_box(Vector3(0.018, 0.018, 1.05)), alu, Vector3(sx2 * 0.11, 0.15, 0.18)))
	# Foot stretcher (angled footplate with shoes)
	var stretch: Node3D = Node3D.new()
	stretch.name = "Stretcher"
	stretch.position = Vector3(0.0, 0.10, -0.62)
	stretch.rotation.x = -0.65
	root.add_child(stretch)
	stretch.add_child(_mi(_box(Vector3(0.26, 0.30, 0.025)), deck_wood))
	for fx: float in [-0.06, 0.06]:
		stretch.add_child(_mi(_box(Vector3(0.075, 0.17, 0.05)), white, Vector3(fx, -0.02, -0.03)))

	# Bow ball (safety ball) at the bow tip
	root.add_child(_mi(_sphere(0.035, 10), white, Vector3(0.0, 0.20, -3.96), Vector3.ZERO, Vector3.ONE, "BowBall"))

	# Outriggers (wing riggers) — aluminium tubes from the gunwales out to the swivels
	var swivel_x: float = 0.80
	var swivel_z: float = 0.12
	for side: float in [-1.0, 1.0]:
		var tag: String = "L" if side < 0.0 else "R"
		_rod(root, Vector3(side * 0.24, 0.20, -0.35), Vector3(side * swivel_x, 0.30, swivel_z), 0.018, alu)
		_rod(root, Vector3(side * 0.25, 0.20, 0.55), Vector3(side * swivel_x, 0.30, swivel_z), 0.018, alu)
		_rod(root, Vector3(side * 0.26, 0.19, 0.12), Vector3(side * swivel_x, 0.30, swivel_z), 0.014, alu)
		# Swivel / gate
		root.add_child(_mi(_box(Vector3(0.05, 0.09, 0.06)), carbon, Vector3(side * swivel_x, 0.33, swivel_z), Vector3.ZERO, Vector3.ONE, "Swivel" + tag))

		# Oar pivot at the swivel. Oar local: shaft along X (outboard = side*X).
		var pivot: Node3D = Node3D.new()
		pivot.name = "OarPivot" + tag
		pivot.position = Vector3(side * swivel_x, 0.34, swivel_z)
		root.add_child(pivot)
		# Handle (inboard, toward the boat centre, crossing over)
		_rod(pivot, Vector3(-side * 0.02, 0.0, 0.0), Vector3(-side * 1.12, 0.0, 0.0), 0.019, carbon)
		_rod(pivot, Vector3(-side * 0.86, 0.0, 0.0), Vector3(-side * 1.12, 0.0, 0.0), 0.024, _mat(Color(0.20, 0.42, 0.30), 0.7))
		# Shaft outboard to the blade
		_rod(pivot, Vector3(side * 0.02, 0.0, 0.0), Vector3(side * 2.05, -0.02, 0.0), 0.017, carbon, 0.014)
		# Sleeve / collar at the swivel
		pivot.add_child(_mi(_cyl(0.026, 0.026, 0.12, 10), _mat(Color(0.25, 0.55, 0.85), 0.4), Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5)))
		# Blade: spoon blade, club colours (stripes)
		var blade: Node3D = Node3D.new()
		blade.name = "Blade" + tag
		blade.position = Vector3(side * 2.05, -0.02, 0.0)
		pivot.add_child(blade)
		var blade_main: StandardMaterial3D = _mat(Color(0.10, 0.22, 0.55), 0.3, 0.0, 0.5)
		var blade_alt: StandardMaterial3D = _mat(Color(0.97, 0.97, 0.95), 0.3, 0.0, 0.5)
		blade.add_child(_mi(_box(Vector3(0.62, 0.018, 0.20)), blade_main, Vector3(side * 0.31, 0.0, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 1.0)))
		blade.add_child(_mi(_box(Vector3(0.16, 0.022, 0.205)), blade_alt, Vector3(side * 0.30, 0.0, 0.0)))
		blade.add_child(_mi(_box(Vector3(0.06, 0.022, 0.205)), _mat(Color(0.85, 0.12, 0.14), 0.3), Vector3(side * 0.46, 0.0, 0.0)))
		# Spoon tip curve
		blade.add_child(_mi(_sphere(0.1, 10), blade_main, Vector3(side * 0.60, 0.0, 0.0), Vector3.ZERO, Vector3(0.35, 0.10, 1.0)))

		# Blade splash: small foam ring + droplets that appear during the drive
		var splash: Node3D = Node3D.new()
		splash.name = "Splash" + tag
		splash.position = Vector3(side * (2.05 + 0.30), -0.30, 0.0)
		pivot.add_child(splash)
		var foam: StandardMaterial3D = _mat(Color(0.95, 0.99, 1.0, 0.75), 0.2)
		foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		splash.add_child(_mi(_torus(0.10, 0.26), foam))
		for d: int in range(4):
			var a: float = float(d) / 4.0 * TAU
			splash.add_child(_mi(_sphere(0.035, 8), foam, Vector3(cos(a) * 0.2, 0.08 + 0.03 * float(d % 2), sin(a) * 0.2)))

	# Sliding seat + rower assembly (slides along Z)
	var slider: Node3D = Node3D.new()
	slider.name = "Slider"
	slider.position = Vector3(0.0, 0.17, 0.2)
	root.add_child(slider)
	slider.add_child(_mi(_box(Vector3(0.24, 0.035, 0.20)), _mat(Color(0.12, 0.12, 0.14), 0.5), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Seat"))
	for wx: float in [-0.12, 0.12]:
		slider.add_child(_mi(_cyl(0.022, 0.022, 0.02, 8), dark, Vector3(wx, -0.02, 0.06), Vector3(0.0, 0.0, PI * 0.5)))
		slider.add_child(_mi(_cyl(0.022, 0.022, 0.02, 8), dark, Vector3(wx, -0.02, -0.06), Vector3(0.0, 0.0, PI * 0.5)))

	_build_rower(slider)
	# v0.4.2: batch static scull shell, oars & animated rower bones for minimal mobile draw calls
	var wood_tex: ImageTexture = SceneryTextures.get_wood_detail()
	MeshBatcher.batch_subtree(root, {
		"preserve_names": ["Slider", "OarPivotL", "OarPivotR", "Wake"],
		"batch_prefix": "ScullShellBatched",
		"detail_texture": wood_tex,
		"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	})
	for piv_name: String in ["OarPivotL", "OarPivotR"]:
		var piv: Node3D = root.get_node_or_null(piv_name) as Node3D
		if piv != null:
			MeshBatcher.batch_subtree(piv, {
				"preserve_names": ["BladeL", "BladeR", "SplashL", "SplashR"],
				"batch_prefix": piv_name + "Batched",
				"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			})
			MeshBatcher.disable_shadows_recursive(piv)
	var wake_s: Node3D = root.get_node_or_null("Wake") as Node3D
	if wake_s != null:
		MeshBatcher.batch_subtree(wake_s, {
			"batch_prefix": "ScullWakeBatched",
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})
		MeshBatcher.disable_shadows_recursive(wake_s)
	if slider != null:
		var hips: Node3D = slider.get_node_or_null("RowerHips") as Node3D
		if hips != null:
			var torso: Node3D = hips.get_node_or_null("RowerTorso") as Node3D
			if torso != null:
				MeshBatcher.batch_subtree(torso, {
					"preserve_names": ["ShoulderL", "ShoulderR"],
					"batch_prefix": "RowerTorsoBatched",
					"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				})
				for sh_n: String in ["ShoulderL", "ShoulderR"]:
					var sh: Node3D = torso.get_node_or_null(sh_n) as Node3D
					if sh != null:
						MeshBatcher.batch_subtree(sh, {
							"preserve_names": ["Elbow"],
							"batch_prefix": sh_n + "Batched",
							"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
						})
						var el: Node3D = sh.get_node_or_null("Elbow") as Node3D
						if el != null:
							MeshBatcher.batch_subtree(el, { "batch_prefix": "ElbowBatched", "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF })
			for leg_n: String in ["LegHipL", "LegHipR"]:
				var leg: Node3D = hips.get_node_or_null(leg_n) as Node3D
				if leg != null:
					MeshBatcher.batch_subtree(leg, {
						"preserve_names": ["Knee"],
						"batch_prefix": leg_n + "Batched",
						"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					})
					var kn: Node3D = leg.get_node_or_null("Knee") as Node3D
					if kn != null:
						MeshBatcher.batch_subtree(kn, { "batch_prefix": "KneeBatched", "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF })
		MeshBatcher.batch_subtree(slider, {
			"preserve_names": ["RowerHips"],
			"batch_prefix": "SliderBatched",
			"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		})
	return root

static func _scull_beam_at(z: float) -> float:
	var az: float = absf(z)
	if z < 0.0:
		return clampf(0.29 * (1.0 - pow(clampf((az - 0.4) / 3.55, 0.0, 1.0), 1.3)), 0.02, 0.29)
	return clampf(0.29 * (1.0 - pow(clampf((az - 0.4) / 3.45, 0.0, 1.0), 1.3)), 0.02, 0.29)

## Rower seated facing the stern (+Z), because rowers row backwards.
static func _build_rower(slider: Node3D) -> void:
	var skin: StandardMaterial3D = _mat(Color(0.93, 0.76, 0.62), 0.55)
	var stripe_a: StandardMaterial3D = _mat(Color(0.08, 0.16, 0.42), 0.6)   # navy
	var stripe_b: StandardMaterial3D = _mat(Color(0.96, 0.96, 0.94), 0.6)   # white
	var shorts: StandardMaterial3D = _mat(Color(0.07, 0.10, 0.22), 0.65)
	var cap_mat: StandardMaterial3D = _mat(Color(0.10, 0.18, 0.45), 0.55)

	var hips: Node3D = Node3D.new()
	hips.name = "RowerHips"
	hips.position = Vector3(0.0, 0.02, 0.0)
	slider.add_child(hips)
	hips.add_child(_mi(_sphere(0.15, 12), shorts, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, Vector3(1.15, 0.8, 1.0)))

	# Legs: thigh from hip toward the bow (-Z) to the knee, shin down to the stretcher.
	for side: float in [-1.0, 1.0]:
		var hip: Node3D = Node3D.new()
		hip.name = "LegHip" + ("L" if side < 0.0 else "R")
		hip.position = Vector3(side * 0.10, 0.08, -0.04)
		hips.add_child(hip)
		hip.add_child(_mi(_capsule(0.075, 0.46), shorts, Vector3(0.0, 0.0, -0.22), Vector3(PI * 0.5, 0.0, 0.0)))
		var knee: Node3D = Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0.0, 0.0, -0.45)
		hip.add_child(knee)
		knee.add_child(_mi(_sphere(0.07, 10), skin, Vector3.ZERO))
		knee.add_child(_mi(_capsule(0.055, 0.44), skin, Vector3(0.0, -0.21, -0.02)))

	# Torso pivots at the hips and leans through the stroke
	var torso: Node3D = Node3D.new()
	torso.name = "RowerTorso"
	torso.position = Vector3(0.0, 0.10, 0.02)
	hips.add_child(torso)
	# Hooped club vest: stacked bands of navy / white
	for i: int in range(6):
		var y: float = 0.08 + float(i) * 0.085
		var m: StandardMaterial3D = stripe_a if i % 2 == 0 else stripe_b
		var w: float = 0.30 + 0.05 * sin(float(i) / 5.0 * PI)
		torso.add_child(_mi(_cyl(w * 0.5, (w + 0.01) * 0.5, 0.088, 16), m, Vector3(0.0, y, 0.0), Vector3.ZERO, Vector3(1.12, 1.0, 0.78)))
	torso.add_child(_mi(_cyl(0.06, 0.07, 0.08, 10), skin, Vector3(0.0, 0.60, 0.0)))
	# Head + club cap with peak (peak faces +Z, the way the rower looks)
	var head: Node3D = Node3D.new()
	head.name = "RowerHead"
	head.position = Vector3(0.0, 0.64, 0.0)
	torso.add_child(head)
	head.add_child(_mi(_sphere(0.115, 16), skin, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, Vector3(0.92, 1.05, 0.98)))
	head.add_child(_mi(_sphere(0.022, 8), skin, Vector3(0.0, 0.06, 0.11), Vector3.ZERO, Vector3(0.8, 1.0, 1.2)))
	head.add_child(_mi(_sphere(0.12, 16), cap_mat, Vector3(0.0, 0.12, -0.005), Vector3.ZERO, Vector3(1.0, 0.62, 1.02)))
	head.add_child(_mi(_cyl(0.125, 0.125, 0.035, 16), stripe_b, Vector3(0.0, 0.095, 0.0)))
	head.add_child(_mi(_box(Vector3(0.15, 0.012, 0.10)), cap_mat, Vector3(0.0, 0.085, 0.14), Vector3(-0.15, 0.0, 0.0)))
	# Sunglasses
	head.add_child(_mi(_box(Vector3(0.17, 0.035, 0.02)), _mat(Color(0.05, 0.06, 0.08), 0.1, 0.4), Vector3(0.0, 0.075, 0.105)))

	# Arms: shoulder pivots; upper arm + forearm reaching back (+Z) to the handles
	for side: float in [-1.0, 1.0]:
		var sh: Node3D = Node3D.new()
		sh.name = "Shoulder" + ("L" if side < 0.0 else "R")
		sh.position = Vector3(side * 0.20, 0.50, 0.0)
		torso.add_child(sh)
		sh.add_child(_mi(_sphere(0.065, 10), stripe_b if true else skin))
		sh.add_child(_mi(_capsule(0.05, 0.30), skin, Vector3(0.0, -0.14, 0.0)))
		var el: Node3D = Node3D.new()
		el.name = "Elbow"
		el.position = Vector3(0.0, -0.29, 0.0)
		sh.add_child(el)
		el.add_child(_mi(_capsule(0.042, 0.28), skin, Vector3(0.0, -0.13, 0.0)))
		el.add_child(_mi(_sphere(0.048, 8), skin, Vector3(0.0, -0.28, 0.0)))

## Stroke cycle animation. phase in [0,1): 0 = catch, ~0.38 = finish (drive), then recovery.
static func animate_scull(root: Node3D, time_sec: float, seed: float = 0.0) -> void:
	if root == null:
		return
	var ph: float = fposmod(time_sec * STROKE_RATE_HZ + seed, 1.0)
	var drive_frac: float = 0.38
	# sweep: -1 = blade toward bow (catch), +1 = blade toward stern (finish)
	var sweep: float
	var drive: bool = ph < drive_frac
	if drive:
		sweep = lerpf(-1.0, 1.0, _ease(ph / drive_frac))
	else:
		sweep = lerpf(1.0, -1.0, _ease((ph - drive_frac) / (1.0 - drive_frac)))
	# slide: 0 = compressed at catch (seat toward stern... rowers slide toward stern on recovery)
	# At catch legs are compressed: seat is forward (toward bow, -Z)? The rower faces stern, so the
	# catch has the seat close to the feet which are toward the bow (-Z). So seat z small at catch.
	var compression: float = (sweep + 1.0) * 0.5   # 0 at catch, 1 at finish
	var slider: Node3D = root.get_node_or_null("Slider") as Node3D
	if slider != null:
		slider.position.z = lerpf(-0.12, 0.42, compression)
		var hips: Node3D = slider.get_node_or_null("RowerHips") as Node3D
		if hips != null:
			var torso: Node3D = hips.get_node_or_null("RowerTorso") as Node3D
			if torso != null:
				# Lean: catch = leaning toward bow? Facing +Z, at the catch the body reaches forward
				# toward the stern (+Z)... actually at the catch the torso leans toward the stern (+Z)?
				# No: feet are at the bow, the rower faces the stern; at the catch the shins are
				# vertical and the torso leans forward over the knees, i.e. toward the bow (-Z).
				torso.rotation.x = lerpf(0.42, -0.38, compression) * (1.0 if drive else 1.0)
			for tag: String in ["L", "R"]:
				var side: float = -1.0 if tag == "L" else 1.0
				var hip: Node3D = hips.get_node_or_null("LegHip" + tag) as Node3D
				if hip != null:
					# thigh angle: at catch thigh angled up toward chest, at finish nearly flat
					hip.rotation.x = lerpf(-0.55, 0.10, compression)
					var knee: Node3D = hip.get_node_or_null("Knee") as Node3D
					if knee != null:
						knee.rotation.x = lerpf(1.25, 0.05, compression)
				if torso != null:
					var sh: Node3D = torso.get_node_or_null("Shoulder" + tag) as Node3D
					if sh != null:
						# arms: straight at catch, drawn in at finish
						var arm_draw: float = compression if drive else compression * 0.8
						sh.rotation.x = lerpf(-1.35, -0.55, arm_draw)
						sh.rotation.z = side * lerpf(0.05, 0.45, arm_draw)
						var el: Node3D = sh.get_node_or_null("Elbow") as Node3D
						if el != null:
							el.rotation.x = -lerpf(0.05, 1.35, arm_draw) if drive else -0.1
	# Oars: yaw sweep around vertical + feather roll around shaft during recovery
	var sweep_ang: float = sweep * 0.55
	for tag2: String in ["L", "R"]:
		var side2: float = -1.0 if tag2 == "L" else 1.0
		var piv: Node3D = root.get_node_or_null("OarPivot" + tag2) as Node3D
		if piv == null:
			continue
		piv.rotation.y = -side2 * sweep_ang
		# feather: blade flat on recovery
		var feather: float = 0.0 if drive else 1.0
		var trans: float = 0.0
		if ph >= drive_frac and ph < drive_frac + 0.08:
			trans = (ph - drive_frac) / 0.08
			feather = trans
		elif ph > 0.92:
			feather = 1.0 - (ph - 0.92) / 0.08
		piv.rotation.x = 0.0
		var blade: Node3D = piv.get_node_or_null("Blade" + tag2) as Node3D
		if blade != null:
			blade.rotation.x = feather * PI * 0.5
		# blade height: dips into water on the drive, lifted on recovery
		piv.rotation.z = side2 * (0.02 if drive else -0.10)
		var splash: Node3D = piv.get_node_or_null("Splash" + tag2) as Node3D
		if splash != null:
			splash.visible = drive
			var k: float = 0.8 + 0.5 * sin(ph / drive_frac * PI) if drive else 0.01
			splash.scale = Vector3(k, 1.0, k)
			splash.rotation.y = -piv.rotation.y

static func _ease(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

# =====================================================================================
# Narrowboat
# =====================================================================================

static func build_narrowboat(colorway: int = 0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ThamesNarrowboat"
	var hull_col: Color = Color(0.06, 0.24, 0.13) if colorway == 0 else Color(0.50, 0.07, 0.08)
	var cabin_col: Color = hull_col.lightened(0.05)
	var cream: StandardMaterial3D = _mat(Color(0.95, 0.90, 0.74), 0.35, 0.0, 0.4)
	var gold: StandardMaterial3D = _mat(Color(0.86, 0.66, 0.22), 0.28, 0.8)
	var brass: StandardMaterial3D = _mat(Color(0.82, 0.62, 0.25), 0.22, 0.9)
	var black: StandardMaterial3D = _mat(Color(0.05, 0.05, 0.06), 0.45, 0.2)
	var roof_col: Color = Color(0.10, 0.30, 0.17) if colorway == 0 else Color(0.55, 0.10, 0.10)

	# Hull: bow (-Z) with rounded stem, long parallel sides, stern (+Z) counter.
	var st: Array = [
		[-6.75, 0.03, 0.62, 0.40, 0.2],
		[-6.55, 0.22, 0.58, 0.05, 0.3],
		[-6.10, 0.55, 0.52, -0.30, 0.45],
		[-5.40, 0.85, 0.46, -0.55, 0.6],
		[-4.60, 1.00, 0.42, -0.66, 0.7],
		[-3.00, 1.06, 0.40, -0.70, 0.75],
		[0.00, 1.07, 0.40, -0.70, 0.75],
		[3.00, 1.07, 0.40, -0.70, 0.75],
		[4.80, 1.04, 0.42, -0.68, 0.7],
		[5.80, 0.92, 0.46, -0.58, 0.6],
		[6.40, 0.66, 0.50, -0.38, 0.5],
		[6.75, 0.30, 0.54, -0.10, 0.4],
	]
	var hull_mesh: ArrayMesh = _loft_hull(st, 24, hull_col, Color(0.05, 0.05, 0.05), Color(0.55, 0.36, 0.18))
	var hull_mat: StandardMaterial3D = _mat(Color.WHITE, 0.25, 0.05, 0.75)
	hull_mat.vertex_color_use_as_albedo = true
	root.add_child(_mi(hull_mesh, hull_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Hull"))

	# Cream coachline & gold trim along the hull sides
	for sx: float in [-1.0, 1.0]:
		var prev: Vector3 = Vector3.ZERO
		var prevg: Vector3 = Vector3.ZERO
		var zs: Array = [-6.2, -5.4, -4.0, -2.0, 0.0, 2.0, 4.0, 5.6, 6.5]
		for i: int in range(zs.size()):
			var z: float = float(zs[i])
			var hb: float = _nb_beam_at(z)
			var p: Vector3 = Vector3(sx * (hb + 0.012), 0.30, z)
			var pg: Vector3 = Vector3(sx * (hb + 0.012), 0.12, z)
			if i > 0:
				_rod(root, prev, p, 0.035, cream)
				_rod(root, prevg, pg, 0.018, gold)
			prev = p
			prevg = pg
		# Gunwale rubbing strake
		var prevr: Vector3 = Vector3.ZERO
		for i2: int in range(zs.size()):
			var z2: float = float(zs[i2])
			var hb2: float = _nb_beam_at(z2)
			var pr: Vector3 = Vector3(sx * (hb2 + 0.02), 0.40, z2)
			if i2 > 0:
				_rod(root, prevr, pr, 0.03, black)
			prevr = pr

	# Bow deck (fore well) plank
	var plank: StandardMaterial3D = _mat(Color(0.58, 0.38, 0.20), 0.5)
	root.add_child(_mi(_box(Vector3(1.2, 0.04, 1.3)), plank, Vector3(0.0, 0.40, -5.55)))
	# Cratch cover: cream canvas triangular canopy over the bow deck
	var cratch: StandardMaterial3D = _mat(Color(0.93, 0.88, 0.72), 0.8)
	var cratch_mesh: PrismMesh = PrismMesh.new()
	cratch_mesh.size = Vector3(1.7, 0.55, 1.5)
	root.add_child(_mi(cratch_mesh, cratch, Vector3(0.0, 0.80, -5.35), Vector3(0.0, 0.0, 0.0), Vector3.ONE, "CratchCover"))
	# Coiled rope on the bow deck
	var rope: StandardMaterial3D = _mat(Color(0.80, 0.70, 0.48), 0.9)
	for k: int in range(3):
		root.add_child(_mi(_torus(0.13 + 0.05 * float(k), 0.17 + 0.05 * float(k)), rope, Vector3(0.45, 0.60 + 0.035 * float(k), -6.05)))
	# Bow fender
	root.add_child(_mi(_sphere(0.16, 12), black, Vector3(0.0, 0.30, -6.72), Vector3.ZERO, Vector3(1.0, 1.3, 0.8)))

	# Cabin: long box with curved roof, from z=-4.6 to z=4.6
	var cabin: Node3D = Node3D.new()
	cabin.name = "Cabin"
	root.add_child(cabin)
	var cab_mat: StandardMaterial3D = _mat(cabin_col, 0.28, 0.05, 0.7)
	cabin.add_child(_mi(_box(Vector3(1.78, 0.95, 9.2)), cab_mat, Vector3(0.0, 0.86, 0.0)))
	# Cream cabin band + gold pinstripes
	for sx3: float in [-1.0, 1.0]:
		cabin.add_child(_mi(_box(Vector3(0.02, 0.20, 9.22)), cream, Vector3(sx3 * 0.895, 1.12, 0.0)))
		cabin.add_child(_mi(_box(Vector3(0.025, 0.025, 9.22)), gold, Vector3(sx3 * 0.90, 1.24, 0.0)))
		cabin.add_child(_mi(_box(Vector3(0.025, 0.025, 9.22)), gold, Vector3(sx3 * 0.90, 1.00, 0.0)))
	# Curved roof: half-cylinder lying along Z
	var roof_mesh: CylinderMesh = CylinderMesh.new()
	roof_mesh.top_radius = 0.92
	roof_mesh.bottom_radius = 0.92
	roof_mesh.height = 9.3
	roof_mesh.radial_segments = 24
	var roof_mat: StandardMaterial3D = _mat(roof_col, 0.4, 0.0, 0.4)
	cabin.add_child(_mi(roof_mesh, roof_mat, Vector3(0.0, 1.33, 0.0), Vector3(PI * 0.5, 0.0, 0.0), Vector3(1.0, 1.0, 0.42), "CabinRoof"))
	# Roof trim edge
	for sx4: float in [-1.0, 1.0]:
		cabin.add_child(_mi(_box(Vector3(0.05, 0.04, 9.32)), gold, Vector3(sx4 * 0.90, 1.34, 0.0)))
	# Cabin front & rear cream panels
	cabin.add_child(_mi(_box(Vector3(1.2, 0.6, 0.03)), cream, Vector3(0.0, 0.95, -4.61)))
	cabin.add_child(_mi(_box(Vector3(0.8, 0.7, 0.04)), _mat(Color(0.35, 0.22, 0.12), 0.4), Vector3(0.0, 0.85, 4.62)))

	# Brass-rimmed portholes along both cabin sides
	var glass: StandardMaterial3D = _mat(Color(0.18, 0.30, 0.38), 0.08, 0.3, 0.8)
	for sx5: float in [-1.0, 1.0]:
		for pz: float in [-3.6, -2.3, -1.0, 0.3, 1.6, 2.9]:
			var port: Node3D = Node3D.new()
			port.position = Vector3(sx5 * 0.90, 0.80, pz)
			cabin.add_child(port)
			port.add_child(_mi(_torus(0.15, 0.20), brass, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5)))
			port.add_child(_mi(_cyl(0.155, 0.155, 0.02, 18), glass, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5)))
		# Traditional side doors with painted decoration near the stern
		cabin.add_child(_mi(_box(Vector3(0.03, 0.8, 0.62)), cream, Vector3(sx5 * 0.90, 0.82, 3.9)))
		cabin.add_child(_mi(_box(Vector3(0.035, 0.5, 0.42)), cab_mat, Vector3(sx5 * 0.905, 0.86, 3.9)))

	# Chimney & stove pipe with brass band and rain cap
	var chim: Node3D = Node3D.new()
	chim.name = "Chimney"
	chim.position = Vector3(0.25, 1.66, -2.6)
	root.add_child(chim)
	chim.add_child(_mi(_cyl(0.075, 0.08, 0.62, 14), black, Vector3(0.0, 0.31, 0.0)))
	chim.add_child(_mi(_cyl(0.088, 0.088, 0.08, 14), brass, Vector3(0.0, 0.12, 0.0)))
	chim.add_child(_mi(_cyl(0.13, 0.10, 0.08, 14), black, Vector3(0.0, 0.66, 0.0)))
	chim.add_child(_mi(_cyl(0.11, 0.11, 0.02, 14), brass, Vector3(0.0, 0.02, 0.0)))
	# Chimney smoke (soft translucent puffs)
	var smoke_mat: StandardMaterial3D = _mat(Color(0.85, 0.86, 0.88, 0.35), 0.9)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var smoke: Node3D = Node3D.new()
	smoke.name = "Smoke"
	smoke.position = Vector3(0.25, 2.40, -2.6)
	root.add_child(smoke)
	for q: int in range(3):
		smoke.add_child(_mi(_sphere(0.10 + 0.05 * float(q), 10), smoke_mat, Vector3(0.04 * float(q), 0.18 * float(q), 0.12 * float(q))))
	# Roof details: mushroom vent, water can
	root.add_child(_mi(_cyl(0.12, 0.08, 0.12, 12), brass, Vector3(-0.3, 1.74, 0.8)))
	var can: StandardMaterial3D = _mat(Color(0.20, 0.42, 0.62), 0.35, 0.3, 0.5)
	root.add_child(_mi(_cyl(0.13, 0.15, 0.30, 12), can, Vector3(0.35, 1.80, 1.6)))
	root.add_child(_mi(_torus(0.15, 0.18), brass, Vector3(0.35, 1.82, 1.6), Vector3(0.0, 0.0, PI * 0.5)))

	# Stern cruiser deck
	root.add_child(_mi(_box(Vector3(1.6, 0.04, 1.6)), plank, Vector3(0.0, 0.40, 5.55)))
	# Tiller: brass/wood swan-neck tiller
	var tiller: StandardMaterial3D = _mat(Color(0.62, 0.40, 0.20), 0.35, 0.0, 0.5)
	_rod(root, Vector3(0.0, 0.62, 6.35), Vector3(0.0, 0.95, 5.75), 0.03, brass)
	_rod(root, Vector3(0.0, 0.95, 5.75), Vector3(0.0, 0.92, 5.05), 0.035, tiller)
	root.add_child(_mi(_cyl(0.06, 0.06, 0.25, 10), black, Vector3(0.0, 0.55, 6.38)))
	# Stern seat / locker
	root.add_child(_mi(_box(Vector3(1.5, 0.35, 0.35)), cab_mat, Vector3(0.0, 0.58, 4.85)))
	# Stern rope fender
	root.add_child(_mi(_torus(0.12, 0.20), rope, Vector3(0.0, 0.42, 6.72), Vector3(PI * 0.5, 0.0, 0.0)))

	# Foam wake: trailing V foam behind the stern + bow wave
	var foam2: StandardMaterial3D = _mat(Color(0.94, 0.99, 1.0, 0.55), 0.25)
	foam2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wake: Node3D = Node3D.new()
	wake.name = "Wake"
	root.add_child(wake)
	for side: float in [-1.0, 1.0]:
		var arm: MeshInstance3D = _mi(_box(Vector3(0.35, 0.02, 5.0)), foam2, Vector3(side * 1.1, 0.03, 9.0), Vector3(0.0, -side * 0.22, 0.0))
		wake.add_child(arm)
	wake.add_child(_mi(_box(Vector3(1.0, 0.02, 3.2)), foam2, Vector3(0.0, 0.025, 8.2)))
	var bowfoam: Node3D = Node3D.new()
	bowfoam.name = "BowWave"
	root.add_child(bowfoam)
	for side2: float in [-1.0, 1.0]:
		bowfoam.add_child(_mi(_box(Vector3(0.22, 0.02, 2.2)), foam2, Vector3(side2 * 0.75, 0.03, -6.6), Vector3(0.0, side2 * 0.35, 0.0)))
	# v0.4.2: batch entire narrowboat static hull + cabin into 1-2 draw calls; disable shadows on wake/smoke
	MeshBatcher.batch_subtree(root, {
		"preserve_names": ["Wake", "Smoke"],
		"batch_prefix": "NarrowboatBatched",
		"detail_texture": SceneryTextures.get_wood_detail(),
		"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	})
	for no_sh_nb: String in ["Wake", "Smoke"]:
		var nbn: Node = root.get_node_or_null(no_sh_nb)
		if nbn != null:
			MeshBatcher.batch_subtree(nbn as Node3D, { "batch_prefix": no_sh_nb + "Batched", "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF })
			MeshBatcher.disable_shadows_recursive(nbn)
	return root

static func _nb_beam_at(z: float) -> float:
	if z < -4.6:
		return lerpf(0.03, 1.0, clampf((z + 6.75) / 2.15, 0.0, 1.0))
	if z > 4.8:
		return lerpf(1.04, 0.30, clampf((z - 4.8) / 1.95, 0.0, 1.0))
	return 1.06

static func animate_narrowboat(root: Node3D, time_sec: float, seed: float = 0.0) -> void:
	if root == null:
		return
	var wake: Node3D = root.get_node_or_null("Wake") as Node3D
	if wake != null:
		var k: float = 0.92 + 0.08 * sin(time_sec * 3.1 + seed)
		wake.scale = Vector3(k, 1.0, 1.0)
	var smoke: Node3D = root.get_node_or_null("Smoke") as Node3D
	if smoke != null:
		smoke.position.y = 2.40 + 0.05 * sin(time_sec * 1.7 + seed)
		var s: float = 0.9 + 0.15 * sin(time_sec * 2.3 + seed)
		smoke.scale = Vector3(s, s, s)
