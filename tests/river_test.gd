## Headless test for Workstream 1: Thames river flow field, water mesh and gameplay wakes.
## Run: godot --headless --path . --script res://tests/river_test.gd
extends SceneTree

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  ", label)

func _initialize() -> void:
	print("== Keersy River Race: river / water / wake test ==")
	_test_course_layout()
	_test_sampling_geometry()
	_test_bend_currents()
	_test_determinism()
	_test_sections()
	_test_wakes()
	_test_mesh()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _downstream_speed(smp: RiverSample) -> float:
	return smp.flow_velocity.dot(smp.tangent)

func _test_course_layout() -> void:
	print("[Thames layout]")
	var f: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var length: float = f.get_length()
	_check(length > 1700.0 and length < 1900.0, "centreline is ~1,800 m (%.1f m)" % length)
	_check(not f.is_loop(), "Thames is point-to-point (is_loop = false)")
	_check(f.get_bridge_positions_s().size() == 2, "two bridge narrows")
	for bs: float in f.get_bridge_positions_s():
		_check(f.half_width_at_s(bs) < f.half_width_at_s(bs - 120.0) - 5.0, "bridge at %.0f m narrows the channel" % bs)
	# Sweeping bends of both directions exist (S-bends).
	var left: int = 0
	var right: int = 0
	for i: int in f.get_point_count():
		var k: float = f.get_point_curvature(i)
		if k > 0.004:
			left += 1
		elif k < -0.004:
			right += 1
	_check(left > 50 and right > 50, "sweeping bends both ways (%d left-turn, %d right-turn samples)" % [left, right])

func _test_sampling_geometry() -> void:
	print("[Sampling geometry]")
	var f: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var max_prog_err: float = 0.0
	var max_lat_err: float = 0.0
	var s: float = 5.0
	while s < f.get_length() - 5.0:
		for lat: float in [-0.9, -0.4, 0.0, 0.45, 0.9]:
			var smp: RiverSample = f.sample_at(f.point_at(s, lat))
			max_prog_err = maxf(max_prog_err, absf(smp.progress_s - s))
			max_lat_err = maxf(max_lat_err, absf(smp.signed_lateral - lat))
		s += 7.0
	_check(max_prog_err < 0.5, "progress_s matches centreline distance (max err %.4f m)" % max_prog_err)
	_check(max_lat_err < 0.01, "signed_lateral recovered (max err %.4f)" % max_lat_err)
	var l: RiverSample = f.sample_at(f.point_at(400.0, -0.5))
	var r: RiverSample = f.sample_at(f.point_at(400.0, 0.5))
	_check(l.signed_lateral < 0.0 and r.signed_lateral > 0.0, "-1 = left bank, +1 = right bank")
	var hw: float = f.half_width_at_s(400.0)
	_check(absf(l.bank_distance - 0.5 * hw) < 0.1, "bank_distance = half width - |lateral offset|")
	var out: RiverSample = f.sample_at(f.point_at(400.0, 1.4))
	_check(not out.in_river and out.bank_distance < 0.0, "outside the banks: in_river false, bank_distance negative")
	var inside: RiverSample = f.sample_at(f.point_at(400.0, 0.2))
	_check(inside.in_river and inside.bank_distance > 0.0, "inside the banks: in_river true")
	_check(absf(inside.tangent.length() - 1.0) < 1e-4, "tangent is unit length")
	var before: RiverSample = f.sample_at(f.point_at(-15.0, 0.0))
	var after: RiverSample = f.sample_at(f.point_at(f.get_length() + 15.0, 0.0))
	_check(before.progress_s < -14.9 and after.progress_s > f.get_length() + 14.9, "progress extends before start / past finish")
	# Curvature sign: positive = turning left. On a left bend the centreline tangent swings toward the left.
	var found_left: bool = false
	for i: int in range(2, f.get_point_count() - 2):
		if f.get_point_curvature(i) > 0.005:
			var t0: Vector3 = f.get_point_tangent(i - 2)
			var t1: Vector3 = f.get_point_tangent(i + 2)
			var right0: Vector3 = Vector3.UP.cross(t0)
			_check(t1.dot(right0) < 0.0, "positive curvature = centreline turning left")
			found_left = true
			break
	_check(found_left, "found a left-hand bend")
	var h: float = 0.0
	s = 0.0
	while s < f.get_length():
		h = maxf(h, absf(f.sample_at(f.point_at(s, 0.3)).water_height))
		s += 3.0
	_check(h > 0.005 and h < 0.3, "subtle ripple height (max %.3f m)" % h)

func _test_bend_currents() -> void:
	print("[Bend currents]")
	var f: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var bends: int = 0
	var all_outer_faster: bool = true
	var min_ratio: float = INF
	var max_outer: float = 0.0
	var min_inner: float = INF
	var base: float = ThamesRiverFlowField.BASE_FLOW
	var s: float = 10.0
	while s < f.get_length() - 10.0:
		var c: RiverSample = f.sample_at(f.point_at(s, 0.0))
		var wide: bool = f.half_width_at_s(s) > ThamesRiverFlowField.HALF_WIDTH_NORMAL - 0.5
		if absf(c.curvature) > 0.004 and wide:
			bends += 1
			# Positive curvature = left turn => outer bank on the right (+).
			var outer_lat: float = 0.8 * signf(c.curvature)
			var outer: RiverSample = f.sample_at(f.point_at(s, outer_lat))
			var inner: RiverSample = f.sample_at(f.point_at(s, -outer_lat))
			var so: float = _downstream_speed(outer)
			var si: float = _downstream_speed(inner)
			if not (so > si):
				all_outer_faster = false
			min_ratio = minf(min_ratio, so / si)
			max_outer = maxf(max_outer, so / base)
			min_inner = minf(min_inner, si / base)
		s += 2.0
	_check(bends > 100, "sampled %d sweeping-bend cross-sections" % bends)
	_check(all_outer_faster, "outer-bend current strictly faster than inner-bend current on every sweeping bend")
	_check(min_ratio > 1.25, "outer/inner speed ratio clearly different (min %.2f)" % min_ratio)
	_check(max_outer >= 1.70 and max_outer < 2.2, "outer bend reaches ~1.85x base (max %.2fx)" % max_outer)
	_check(min_inner <= 0.45 and min_inner > 0.10, "inner bend slack water <= 0.45x base (min %.2fx)" % min_inner)
	# Straightaway: symmetric flow near base speed.
	var straight_s: float = -1.0
	s = 10.0
	while s < f.get_length() - 10.0:
		var c2: RiverSample = f.sample_at(f.point_at(s, 0.0))
		if absf(c2.curvature) < 0.0003 and f.half_width_at_s(s) > ThamesRiverFlowField.HALF_WIDTH_NORMAL - 0.5:
			straight_s = s
			break
		s += 2.0
	_check(straight_s >= 0.0, "found a straightaway")
	if straight_s >= 0.0:
		var a: float = _downstream_speed(f.sample_at(f.point_at(straight_s, -0.8)))
		var b: float = _downstream_speed(f.sample_at(f.point_at(straight_s, 0.8)))
		_check(absf(a - b) < 0.05 * base and absf(a - base) < 0.1 * base, "straightaway flow even across the channel (%.2f / %.2f m/s)" % [a, b])
	# Turbulence higher at bridge narrows than on a calm straight.
	var bs: float = f.get_bridge_positions_s()[0]
	var tb: float = f.sample_at(f.point_at(bs, 0.0)).turbulence
	var ts: float = f.sample_at(f.point_at(straight_s if straight_s >= 0.0 else 20.0, 0.0)).turbulence
	_check(tb > ts + 0.1, "bridge narrows are more turbulent (%.2f vs %.2f)" % [tb, ts])
	var bn: float = _downstream_speed(f.sample_at(f.point_at(bs, 0.0)))
	_check(bn > base, "flow speeds up through bridge narrows (%.2f m/s)" % bn)

func _same_sample(a: RiverSample, b: RiverSample) -> bool:
	return a.in_river == b.in_river and a.water_height == b.water_height and a.flow_velocity == b.flow_velocity 		and a.turbulence == b.turbulence and a.bank_distance == b.bank_distance and a.signed_lateral == b.signed_lateral 		and a.progress_s == b.progress_s and a.curvature == b.curvature and a.nearest_center == b.nearest_center 		and a.tangent == b.tangent

func _test_determinism() -> void:
	print("[Determinism]")
	var f1: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var f2: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var same: bool = true
	var tick_differs: bool = false
	var positions: Array[Vector3] = []
	var s: float = -10.0
	while s < f1.get_length() + 10.0:
		for lat: float in [-1.3, -0.7, 0.0, 0.6, 1.2]:
			positions.append(f1.point_at(s, lat) + Vector3(0.3, 0.0, -0.2))
		s += 11.0
	positions.append(Vector3(5000.0, 0.0, 5000.0))
	for p: Vector3 in positions:
		var a: RiverSample = f1.sample_at(p)
		for rep: int in 3:
			if not _same_sample(a, f1.sample_at(p)):
				same = false
		if not _same_sample(a, f2.sample_at(p)):
			same = false
		for tick: int in [0, 1, 37, 600, 100000]:
			var t1: RiverSample = f1.sample_at_tick(p, tick)
			var t2: RiverSample = f2.sample_at_tick(p, tick)
			if not _same_sample(t1, t2):
				same = false
			if t1.flow_velocity != a.flow_velocity or t1.progress_s != a.progress_s:
				same = false
			if t1.water_height != f1.sample_at_tick(p, 0).water_height:
				tick_differs = true
	_check(same, "sample_at / sample_at_tick identical across repeated calls and instances (%d positions)" % positions.size())
	_check(tick_differs, "sample_at_tick animates ripple height with the tick")
	_check(f1.course_hash() == f2.course_hash(), "course_hash stable across instances (%d)" % f1.course_hash())
	_check(f1.course_hash() != GameConfig.COURSE_HASH_SEED, "course_hash differs from bare seed")
	var ff: RiverFlowField = f1
	_check(ff.sample_at(Vector3.ZERO) is RiverSample and ff.get_length() == f1.get_length(), "usable through RiverFlowField interface")

func _test_sections() -> void:
	print("[Point-to-point sections]")
	var f: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var cfg: CourseConfig = f.make_course_config()
	_check(not cfg.is_loop and cfg.section_count == 3, "CourseConfig: point-to-point, 3 timed sections")
	_check(absf(cfg.course_length_m - f.get_length()) < 1e-3, "CourseConfig length = river length")
	var third: float = f.get_length() / 3.0
	_check(absf(third - 600.0) < 35.0, "sections are ~600 m each (%.1f m)" % third)
	var ok: bool = true
	var prev: int = 1
	var s: float = 0.0
	while s < f.get_length():
		var smp: RiverSample = f.sample_at(f.point_at(s, 0.1))
		var sec: int = cfg.section_for_progress(smp.progress_s)
		if sec < prev or sec > prev + 1:
			ok = false
		prev = sec
		s += 1.0
	_check(ok and prev == 3, "sections progress 1 -> 2 -> 3 from start to finish")
	_check(cfg.section_for_progress(10.0) == 1 and cfg.section_for_progress(third + 1.0) == 2 and cfg.section_for_progress(2.0 * third + 1.0) == 3, "section boundaries at 1/3 and 2/3")
	_check(not cfg.is_past_finish(f.get_length() - 1.0) and cfg.is_past_finish(f.get_length() + 0.5), "finish detected at course length")

func _mk_state(peer: int, tick: int, pos: Vector3, yaw: float, speed: float) -> VesselState:
	var s: VesselState = VesselState.new()
	s.peer_id = peer
	s.tick = tick
	s.position = pos
	s.yaw = yaw
	s.speed = speed
	s.velocity = RiverWakeField.heading_vector(yaw) * speed
	return s

func _test_wakes() -> void:
	print("[RiverWakeField]")
	var w: RiverWakeField = RiverWakeField.new()
	var st: VesselStats = VesselStats.log_flume()
	# Rival (peer 2) drives straight along -Z at 10 m/s, recorded every tick for 2 s.
	for t: int in 120:
		w.record(_mk_state(2, t, Vector3(0.0, 0.0, -10.0 * float(t) / 60.0), 0.0, 10.0), st)
	var tick: int = 119
	var boat: Vector3 = Vector3(0.0, 0.0, -10.0 * float(tick) / 60.0)
	var fwd: Vector3 = RiverWakeField.heading_vector(0.0)
	_check(w.get_node_count() == 120, "recorded 120 wake nodes")
	# Duplicate record for same tick does not add nodes.
	w.record(_mk_state(2, 50, Vector3(0.0, 0.0, -10.0 * 50.0 / 60.0), 0.0, 10.0), st)
	_check(w.get_node_count() == 120, "record is idempotent per (peer, tick)")

	var aligned_boost: float = 0.0
	var sideways_roll: float = 0.0
	var arm_hits: int = 0
	for back: float in [3.0, 6.0, 10.0, 15.0, 20.0]:
		var stern: Vector3 = boat - fwd * (st.collision_radius + back)
		var arm: float = back * tan(RiverWakeField.KELVIN_HALF_ANGLE)
		for side: float in [-1.0, 1.0]:
			var p: Vector3 = stern + Vector3(side * arm, 0.0, 0.0)
			var a: WakeSample = w.sample_wake(p, 0.0, 1, st, tick)
			var x: WakeSample = w.sample_wake(p, PI / 2.0, 1, st, tick)
			if a.in_wake and a.surf_boost > 0.0:
				arm_hits += 1
			aligned_boost = maxf(aligned_boost, a.surf_boost)
			if absf(x.roll_nudge) > absf(sideways_roll):
				sideways_roll = x.roll_nudge
			_check(a.source_peer_id == 2, "wake source is rival peer 2 (back %.0f m)" % back)
			_check(absf(a.roll_nudge) < 1e-6, "aligned riding gets no roll nudge")
			_check(x.surf_boost < 1e-6, "sideways crossing gets no surf boost")
	_check(arm_hits == 10, "V-wake arms found at the Kelvin angle on both sides (%d/10)" % arm_hits)
	_check(aligned_boost > 0.5, "positive surf_boost when aligned (%.2f m/s)" % aligned_boost)
	_check(absf(sideways_roll) > 0.01, "non-zero roll_nudge when crossing sideways (%.3f rad/s)" % sideways_roll)
	# Outside the V: no wake.
	var far: Vector3 = boat - fwd * 11.8 + Vector3(14.0, 0.0, 0.0)
	_check(not w.sample_wake(far, 0.0, 1, st, tick).in_wake, "no wake far to the side")
	# Ahead of the rival: no wake.
	_check(not w.sample_wake(boat + fwd * 6.0, 0.0, 1, st, tick).in_wake, "no wake ahead of the source")
	# Own wake never affects the boat that made it.
	var self_hits: int = 0
	for back: float in [3.0, 6.0, 10.0, 15.0]:
		var stern2: Vector3 = boat - fwd * (st.collision_radius + back)
		var arm2: float = back * tan(RiverWakeField.KELVIN_HALF_ANGLE)
		for p2: Vector3 in [stern2, stern2 + Vector3(arm2, 0.0, 0.0), stern2 - Vector3(arm2, 0.0, 0.0)]:
			var own: WakeSample = w.sample_wake(p2, 0.0, 2, st, tick)
			if own.in_wake or own.surf_boost != 0.0 or own.roll_nudge != 0.0:
				self_hits += 1
	_check(self_hits == 0, "never self-hits own wake")
	# Stability scales the sideways nudge down.
	var duck: VesselStats = VesselStats.rubber_duck()
	var pa: Vector3 = boat - fwd * (st.collision_radius + 6.0) + Vector3(6.0 * tan(RiverWakeField.KELVIN_HALF_ANGLE), 0.0, 0.0)
	var stable: WakeSample = w.sample_wake(pa, PI / 2.0, 1, st, tick)
	var tippy: WakeSample = w.sample_wake(pa, PI / 2.0, 1, duck, tick)
	_check(absf(tippy.roll_nudge) > absf(stable.roll_nudge), "lower Stability -> larger sideways roll nudge")
	# wave_bonus scales surf boost.
	var surfboard: VesselStats = VesselStats.log_flume()
	surfboard.wave_bonus = 1.5
	_check(w.sample_wake(pa, 0.0, 1, surfboard, tick).surf_boost > w.sample_wake(pa, 0.0, 1, st, tick).surf_boost, "wave_bonus scales surf boost")
	# Determinism.
	var d1: WakeSample = w.sample_wake(pa, 0.3, 1, st, tick)
	var d2: WakeSample = w.sample_wake(pa, 0.3, 1, st, tick)
	_check(d1.surf_boost == d2.surf_boost and d1.roll_nudge == d2.roll_nudge and d1.strength == d2.strength, "wake sampling deterministic")
	# Future ticks cannot see wakes not yet made; old wakes expire.
	var life: int = RiverWakeField.lifetime_ticks()
	_check(not w.sample_wake(pa, 0.0, 1, st, tick + life + 5).in_wake, "wake fades after WAKE_LIFETIME_SEC")
	w.prune(tick + life + 5)
	_check(w.get_node_count() == 0, "prune drops expired nodes")

func _count_surfaces(n: Node) -> Array[int]:
	var res: Array[int] = [0, 0]  # mesh instances, empty surfaces
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		res[0] += 1
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			res[1] += 1
		elif mi.mesh is ArrayMesh:
			for sfc: int in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(sfc)
				if arr.is_empty() or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
					res[1] += 1
	for c: Node in n.get_children():
		var r: Array[int] = _count_surfaces(c)
		res[0] += r[0]
		res[1] += r[1]
	return res

func _test_mesh() -> void:
	print("[ThamesRiverMesh]")
	var m: ThamesRiverMesh = ThamesRiverMesh.new()
	root.add_child(m)
	m.build(null)
	_check(m.water_instance != null and m.water_instance.mesh != null and m.water_instance.mesh.get_surface_count() > 0, "water ribbon mesh built")
	var counts: Array[int] = _count_surfaces(m)
	_check(counts[0] > 20, "course has %d mesh instances (water, banks, walls, bridges, arches, finish)" % counts[0])
	_check(counts[1] == 0, "no empty mesh surfaces")
	for nm: String in ["Embankments", "ThamesWalls", "Bridge1", "Bridge2", "Section2Arch", "Section3Arch", "FinishBanner"]:
		_check(m.get_node_or_null(NodePath(nm)) != null, "%s present" % nm)
	var arr: Array = m.water_instance.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	_check(uvs.size() > 0 and cols.size() == uvs.size(), "water has UVs and vertex colours")
	var uv_ok: bool = true
	var min_y: float = INF
	var max_y: float = -INF
	for uv: Vector2 in uvs:
		if absf(uv.x) > 1.1:
			uv_ok = false
		min_y = minf(min_y, uv.y)
		max_y = maxf(max_y, uv.y)
	_check(uv_ok, "UV.x is signed lateral (-1..1)")
	_check(min_y < 0.0 and max_y > m.flow_field.get_length(), "UV.y is progress along the river (%.0f..%.0f m)" % [min_y, max_y])
	var cmin: float = INF
	var cmax: float = -INF
	for c: Color in cols:
		cmin = minf(cmin, c.r * 2.0)
		cmax = maxf(cmax, c.r * 2.0)
	_check(cmax > 1.2 and cmin < 0.8, "vertex colour R encodes current speed (%.2f..%.2f x base)" % [cmin, cmax])
	_check(m.water_material != null and m.water_material.shader != null, "water shader material assigned")
	m.set_water_detail(2.0)
	_check(float(m.water_material.get_shader_parameter(&"water_detail")) == 2.0, "water_detail material parameter settable")
	# Rebuild is clean.
	m.build(null)
	var counts2: Array[int] = _count_surfaces(m)
	_check(counts2[0] == counts[0] and counts2[1] == 0, "rebuild produces the same clean course")
	m.queue_free()
