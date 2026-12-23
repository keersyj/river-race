## Keersy River Race v0.3.10 Test Suite:
## Barnes Railway Bridge rebuilt to match Greg's photo: 3 cream bowstring truss spans above the deck
## on both sides, flat cream side-girder fascia, 3 ribbed cast-iron arches below the deck,
## 2 chunky Victorian brick/stone river piers, solid pier collisions unchanged, fast Thames build.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: " + msg)
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _count(n: Node) -> int:
	var c: int = 0
	for ch: Node in n.get_children():
		c += 1 + _count(ch)
	return c

func _mesh_of(b: Node, nm: String) -> MeshInstance3D:
	return b.get_node_or_null(nm) as MeshInstance3D

## Counts disjoint "humps" of vertices above y_min inside an x range (used to count arch spans).
func _verts(mi: MeshInstance3D) -> PackedVector3Array:
	if mi == null or mi.mesh == null:
		return PackedVector3Array()
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array

func _initialize() -> void:
	print("=== v0.3.10 Barnes Railway Bridge Suite ===")
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	var t0: int = Time.get_ticks_usec()
	mesh.build(field)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("  Thames mesh build: %.0f ms" % ms)
	_check(ms < 4000.0, "Thames scenery (incl. rebuilt Barnes bridge) builds in < 4 s headless (%.0f ms)" % ms)

	var b1: Node3D = mesh.get_node_or_null("Bridge1") as Node3D
	_check(b1 != null, "Bridge1 (Barnes Railway Bridge) present")
	_check(mesh.get_node_or_null("Bridge2") != null, "Bridge2 (Hammersmith Bridge) left intact")
	_check(mesh.find_child("HarrodsDepository", true, false) != null, "Harrods Depository left intact")
	if b1 == null:
		quit(1)
		return

	var n_nodes: int = _count(b1)
	_check(n_nodes <= 14, "Barnes bridge geometry batched into few nodes (%d MeshInstance3D/Node children)" % n_nodes)
	_check(int(b1.get_meta("barnes_upper_bowstring_spans_per_row", 0)) == 3, "3 upper bowstring arch spans per row")
	_check(int(b1.get_meta("barnes_bowstring_rows", 0)) == 2, "2 parallel bowstring rows (upstream + downstream faces)")
	_check(int(b1.get_meta("barnes_lower_arch_spans_per_face", 0)) == 3, "3 lower cast-iron arch spans per face")
	_check(int(b1.get_meta("barnes_river_piers", 0)) == 2, "2 river piers")

	var bs: float = field.get_bridge_positions_s()[0]
	var hw: float = field.half_width_at_s(bs)
	var pier_xs: Array = b1.get_meta("barnes_pier_x", [])
	_check(pier_xs.size() == 2 and absf(float(pier_xs[0]) + hw * 0.44) < 0.01 and absf(float(pier_xs[1]) - hw * 0.44) < 0.01,
		"Visual pier centres stay at +/-0.44 * half-width (x=%s)" % str(pier_xs))

	# Solid pier colliders unchanged from v0.3.3 coordinates.
	var piers: Array = field.get_bridge_piers()
	_check(piers.size() == 4, "4 solid bridge pier colliders (2 Barnes + 2 Hammersmith)")
	var ok_col: bool = piers.size() >= 2
	for i: int in range(mini(2, piers.size())):
		var pd: Dictionary = piers[i]
		var local: Vector3 = b1.transform.affine_inverse() * (pd["pos"] as Vector3)
		var want_x: float = (-1.0 if i == 0 else 1.0) * hw * 0.44
		if absf(local.x - want_x) > 0.05 or absf(local.z) > 0.05:
			ok_col = false
		if absf(float(pd["half_x"]) - 1.85) > 1e-4 or absf(float(pd["half_z"]) - 6.2) > 1e-4 or absf(float(pd["s"]) - bs) > 1e-3:
			ok_col = false
	_check(ok_col, "Barnes pier colliders still centred on the visual piers with half_x=1.85, half_z=6.2")

	# Geometry checks from the batched meshes (bridge-local coordinates).
	var deck_top: float = 8.2 + 0.55
	var fascia_bottom: float = 8.2 - 1.05
	var dark: PackedVector3Array = _verts(_mesh_of(b1, "BarnesCharcoalTruss"))
	var cream: PackedVector3Array = _verts(_mesh_of(b1, "BarnesCreamIronwork"))
	_check(dark.size() > 0 and cream.size() > 0, "Charcoal truss mesh and cream ironwork mesh present")

	# Upper bowstrings: charcoal vertices well above the deck, grouped into 3 spans x 2 rows.
	var edges: Array[float] = [-(hw + 1.0), float(pier_xs[0]) if pier_xs.size() == 2 else 0.0, float(pier_xs[1]) if pier_xs.size() == 2 else 0.0, hw + 1.0]
	var spans_up: int = 0
	var rows_seen: Dictionary = {}
	var max_y: float = -INF
	for sp: int in range(3):
		var xa: float = edges[sp] + (1.8 if sp > 0 else 0.5)
		var xb: float = edges[sp + 1] - (1.8 if sp < 2 else 0.5)
		var hi: int = 0
		for v: Vector3 in dark:
			if v.x > xa and v.x < xb and v.y > deck_top + 2.0:
				hi += 1
				max_y = maxf(max_y, v.y)
				rows_seen[1 if v.z > 0.0 else -1] = true
		if hi >= 20:
			spans_up += 1
	_check(spans_up == 3, "Charcoal bowstring top chords rise above the deck over all 3 spans (%d/3, crown y=%.1f)" % [spans_up, max_y])
	_check(rows_seen.size() == 2, "Bowstring arches present on both upstream and downstream sides (%d rows)" % rows_seen.size())

	# Lower cast-iron arches: cream vertices below the deck underside, in each of the 3 spans, with spandrel ribs.
	var spans_low: int = 0
	var spandrel_ok: int = 0
	for sp2: int in range(3):
		var la: float = edges[sp2] + 1.0
		var lb: float = edges[sp2 + 1] - 1.0
		var mid: float = (la + lb) * 0.5
		var arch_v: int = 0
		var spandrel_v: int = 0
		for v2: Vector3 in cream:
			if v2.y < fascia_bottom - 0.1 and v2.y > 2.5 and absf(v2.z) > 3.0:
				if v2.x > la and v2.x < lb:
					arch_v += 1
				if absf(v2.x - mid) < (lb - la) * 0.2 and v2.y > 6.0:
					spandrel_v += 1
		if arch_v >= 40:
			spans_low += 1
		if spandrel_v > 0:
			spandrel_ok += 1
	_check(spans_low == 3, "Cream cast-iron arch ribs below the deck across all 3 spans (%d/3)" % spans_low)
	_check(spandrel_ok == 3, "Open vertical spandrel ribs between lower arch crowns and deck underside (%d/3 spans)" % spandrel_ok)

	# Piers: dark brick bodies + cream quoins + dark waterline bases at both pier x positions.
	var brick: PackedVector3Array = _verts(_mesh_of(b1, "BarnesBrickwork"))
	var quoin: PackedVector3Array = _verts(_mesh_of(b1, "BarnesStoneQuoins"))
	var base: PackedVector3Array = _verts(_mesh_of(b1, "BarnesWaterlineBases"))
	var bx0: float = INF
	var bx1: float = -INF
	for vb: Vector3 in brick:
		bx0 = minf(bx0, vb.x)
		bx1 = maxf(bx1, vb.x)
	print("  brick x range ", bx0, " ", bx1, " n=", brick.size(), " quoin n=", quoin.size(), " base n=", base.size())
	var pier_hits: int = 0
	for px: float in pier_xs:
		var hb: bool = false
		var hq: bool = false
		var hw2: bool = false
		for v3: Vector3 in brick:
			if absf(v3.x - px) < 1.7 and v3.y > 1.6 and v3.y < 8.0:
				hb = true
				break
		for v4: Vector3 in quoin:
			if absf(v4.x - px) < 2.2 and v4.y > 1.6 and v4.y < 8.2:
				hq = true
				break
		for v5: Vector3 in base:
			if absf(v5.x - px) < 2.2 and v5.y < 1.6:
				hw2 = true
				break
		if hb and hq and hw2:
			pier_hits += 1
	_check(pier_hits == 2, "Both river piers have brick bodies, cream stone quoins/pilasters and dark waterline bases (%d/2)" % pier_hits)

	# Drive a boat into a Barnes pier: still a solid collision.
	var pier0: Dictionary = piers[0]
	var p_pos: Vector3 = pier0["pos"]
	var p_tan: Vector3 = pier0["tangent"]
	var hz: float = float(pier0["half_z"])
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var course: CourseConfig = CourseConfig.new()
	var wakes: WakeField = WakeField.new()
	var st: VesselState = VesselState.new()
	st.peer_id = 1
	st.position = p_pos - p_tan * (hz + stats.collision_radius + 0.15)
	st.position.y = field.sample_at(st.position).water_height
	st.yaw = atan2(-p_tan.x, -p_tan.z)
	st.velocity = p_tan * 14.0
	st.speed = 14.0
	var inp: VesselInput = VesselInput.create(1, 1.0, 0.0, 0.0, false, false, false, false, false)
	var stopped: bool = false
	for t: int in range(12):
		inp.tick = t + 1
		st = VesselSimulation.step(st, inp, stats, field, wakes, course, 1.0 / 60.0)
		if VesselSimulation.horizontal_speed_of(st) < 2.2:
			stopped = true
			break
	_check(stopped, "Charging into a Barnes Railway Bridge pier still stops the boat (spd=%.2f m/s)" % VesselSimulation.horizontal_speed_of(st))

	var menu_src: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_check(menu_src.contains("const GAME_VERSION: String = \"v0.3.10\"") and menu_src.contains("v0.3.10  •  The Thames"), "Main Menu badge & subtitle show v0.3.10")

	mesh.free()
	print("=== v0.3.10 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
