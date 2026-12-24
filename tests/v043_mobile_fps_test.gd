## Keersy River Race v0.4.3 Test Suite: Mobile FPS Deep Optimization
## Verifies:
##   - ThamesRiverFlowField.sample_at & sample_at_near_s fast lookup budget + exact determinism
##   - Thames full simulation tick + _process CPU budget (< 8 ms/frame headless)
##   - ThamesTraffic.poses_at_tick per-tick caching
##   - QualitySettings.is_mobile_web() helper & lower mobile 3D scale floor (< 0.65 at DPR 2.625+)
##   - project.godot Web overrides: max_physics_steps_per_frame.web <= 3 & directional_shadow/size.web <= 1024
##   - Low draw-call & triangle budgets on Thames & Zambezi (Zambezi greenery < 40k tris, mines < 10k tris,
##     vessel mesh nodes drastically reduced, Zambezi greenery shadows OFF)
##   - Water shader renders opaque (no ALPHA assignment)
##   - TouchControlsOverlay does not unconditionally redraw every frame when idle
##   - MainMenu shows v0.4.3
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: %s" % msg)
	else:
		_fail += 1
		printerr("  FAIL: %s" % msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("=== v0.4.3 Mobile FPS Deep Optimization Suite ===")
	_test_thames_lookup_speed_and_accuracy()
	_test_traffic_pose_cache()
	_test_quality_and_project_web_overrides()
	_test_vessel_batching_and_shadows()
	_test_course_triangle_and_shadow_budgets()
	_test_thames_cpu_frame_budget()
	_test_water_opaque_and_touch_idle()
	_test_version_badge()
	print("=== v0.4.3 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	var total: int = 0
	for si: int in range(m.get_surface_count()):
		var arr: Array = m.surface_get_arrays(si)
		if arr.is_empty():
			continue
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if not idx.is_empty():
			total += idx.size() / 3
		else:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			total += v.size() / 3
	return total

func _subtree_tris_and_shadows(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		out["meshes"] += 1
		out["tris"] += _mesh_tris(mi.mesh)
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out["shadows"] += 1
	elif n is MultiMeshInstance3D:
		var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
		out["meshes"] += 1
		if mmi.multimesh != null:
			out["tris"] += _mesh_tris(mmi.multimesh.mesh) * mmi.multimesh.instance_count
		if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out["shadows"] += 1
	for c: Node in n.get_children():
		_subtree_tris_and_shadows(c, out)

func _test_thames_lookup_speed_and_accuracy() -> void:
	var rf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var length: float = rf.get_length()
	var max_err: float = 0.0
	var pts: Array[Vector3] = []
	var hints: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(60):
		var s: float = lerpf(10.0, length - 10.0, float(i) / 59.0)
		var lat: float = sin(float(i) * 1.7) * 0.75
		var p: Vector3 = rf.point_at(s, lat)
		pts.append(p)
		hints.append(s)
		var r_full: RiverSample = rf.sample_at_tick(p, 120)
		var r_near: RiverSample = rf.sample_at_near_s(p, s, 120)
		max_err = maxf(max_err, absf(r_full.progress_s - r_near.progress_s))
		max_err = maxf(max_err, absf(r_full.water_height - r_near.water_height))
	_check(max_err < 1e-4, "Thames sample_at_near_s matches sample_at_tick exactly (max_err=%.6f)" % max_err)

	var t0: int = Time.get_ticks_usec()
	for _rep: int in range(5):
		for i: int in range(pts.size()):
			rf.sample_at_tick(pts[i], 120)
	var full_us: float = float(Time.get_ticks_usec() - t0) / float(pts.size() * 5)
	_check(full_us < 250.0, "Thames sample_at_tick fast grid lookup (%.1f us/call < 250 us)" % full_us)

	var t1: int = Time.get_ticks_usec()
	for _rep2: int in range(5):
		for i: int in range(pts.size()):
			rf.sample_at_near_s(pts[i], hints[i], 120)
	var near_us: float = float(Time.get_ticks_usec() - t1) / float(pts.size() * 5)
	_check(near_us < 80.0, "Thames sample_at_near_s ultra-fast lookup (%.1f us/call < 80 us)" % near_us)

func _test_traffic_pose_cache() -> void:
	var rf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var p1: Array[Dictionary] = ThamesTraffic.poses_at_tick(rf, 42)
	var p2: Array[Dictionary] = ThamesTraffic.poses_at_tick(rf, 42)
	_check(p1.size() == 7 and p1 == p2, "ThamesTraffic.poses_at_tick caches per-tick poses (%d poses)" % p1.size())

func _test_quality_and_project_web_overrides() -> void:
	_check(QualitySettings.is_mobile_web() == false, "QualitySettings.is_mobile_web() is false on headless desktop")
	var sc_low_2625: float = QualitySettings.mobile_3d_scale_for(QualitySettings.Preset.LOW, 2.625)
	var sc_low_30: float = QualitySettings.mobile_3d_scale_for(QualitySettings.Preset.LOW, 3.0)
	_check(sc_low_2625 < 0.65 and sc_low_2625 >= 0.42, "LOW mobile 3D scale at DPR 2.625 lowers pixel load (%.3f)" % sc_low_2625)
	_check(sc_low_30 < 0.50 and sc_low_30 >= 0.42, "LOW mobile 3D scale at DPR 3.0 lowers pixel load (%.3f)" % sc_low_30)

	var pg: String = FileAccess.get_file_as_string("res://project.godot")
	_check(pg.contains("common/max_physics_steps_per_frame.web=2"), "project.godot caps max_physics_steps_per_frame.web=2")
	_check(pg.contains("lights_and_shadows/directional_shadow/size.web=1024"), "project.godot caps directional_shadow/size.web=1024")
	_check(pg.contains("lights_and_shadows/directional_shadow/soft_shadow_filter_quality.web=0"), "project.godot sets soft_shadow_filter_quality.web=0")

func _is_node_visible_in_subtree(n: Node, stop_at: Node) -> bool:
	var p: Node = n
	while p != null and p != stop_at:
		if p is Node3D and not (p as Node3D).visible:
			return false
		p = p.get_parent()
	return true

func _test_vessel_batching_and_shadows() -> void:
	var total_vis_meshes: int = 0
	var total_shadows: int = 0
	for vid: String in VesselRoster.STARTER_IDS:
		var v: VesselVisual = VesselVisual.new()
		v.setup(vid)
		var vis_m: int = 0
		var sh_m: int = 0
		for c: Node in v.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = c as MeshInstance3D
			if _is_node_visible_in_subtree(mi, v):
				vis_m += 1
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				sh_m += 1
		total_vis_meshes += vis_m
		total_shadows += sh_m
		_check(vis_m <= 22, "%s visible batched mesh count <= 22 (got %d)" % [vid, vis_m])
		_check(sh_m <= 3, "%s shadow casters <= 3 (got %d)" % [vid, sh_m])
		v.free()
	_check(total_vis_meshes <= 60, "All 3 vessels combined visible meshes <= 60 (got %d)" % total_vis_meshes)
	_check(total_shadows <= 9, "All 3 vessels combined shadow casters <= 9 (got %d)" % total_shadows)

func _test_course_triangle_and_shadow_budgets() -> void:
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
	zm.build(zf)
	var gr: Node3D = zm.get_node_or_null("TropicalGreenery") as Node3D
	var gr_st := {"meshes": 0, "tris": 0, "shadows": 0}
	if gr != null:
		_subtree_tris_and_shadows(gr, gr_st)
	_check(int(gr_st["tris"]) > 0 and int(gr_st["tris"]) < 40000, "Zambezi TropicalGreenery < 40k tris (got %d)" % gr_st["tris"])
	_check(int(gr_st["shadows"]) == 0, "Zambezi TropicalGreenery has 0 shadow casters (got %d)" % gr_st["shadows"])
	_check(gr != null and gr.get_child_count() >= 4, "Zambezi TropicalGreenery split into distance chunks (%d)" % (gr.get_child_count() if gr else 0))

	var z_mines: Node = zm.find_child("ZambeziMinesMMI", true, false)
	var zm_st := {"meshes": 0, "tris": 0, "shadows": 0}
	if z_mines != null:
		_subtree_tris_and_shadows(z_mines, zm_st)
	_check(int(zm_st["tris"]) > 0 and int(zm_st["tris"]) < 10000, "Zambezi RiverMines total < 10k tris (got %d)" % zm_st["tris"])
	zm.free()

	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var tm: ThamesRiverMesh = ThamesRiverMesh.new()
	tm.build(tf)
	var t_mines: Node = tm.find_child("RiverMinesMMI", true, false)
	var tm_st := {"meshes": 0, "tris": 0, "shadows": 0}
	if t_mines != null:
		_subtree_tris_and_shadows(t_mines, tm_st)
	_check(int(tm_st["tris"]) > 0 and int(tm_st["tris"]) < 10000, "Thames RiverMines total < 10k tris (got %d)" % tm_st["tris"])

	var fb: Node = tm.get_node_or_null("FinishBanner")
	var fb_st := {"meshes": 0, "tris": 0, "shadows": 0}
	if fb != null:
		_subtree_tris_and_shadows(fb, fb_st)
	_check(int(fb_st["tris"]) > 0 and int(fb_st["tris"]) < 5000, "Thames FinishBanner < 5k tris (got %d)" % fb_st["tris"])
	tm.free()

func _test_thames_cpu_frame_budget() -> void:
	RaceLaunchConfig.course_id = "thames"
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	RaceLaunchConfig.quality_preset = QualitySettings.Preset.LOW
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node3D = scene.instantiate()
	get_root().add_child(race)
	# Warm up a few ticks
	for _w: int in range(5):
		race.call(&"step_simulation_tick")
		race.call(&"_process", 1.0 / 60.0)
	var t0: int = Time.get_ticks_usec()
	var frames: int = 30
	for _f: int in range(frames):
		race.call(&"step_simulation_tick")
		race.call(&"_process", 1.0 / 60.0)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / (1000.0 * float(frames))
	_check(avg_ms < 6.0, "Thames avg CPU (step_simulation_tick + _process) < 6.0 ms/frame (got %.2f ms)" % avg_ms)
	get_root().remove_child(race)
	race.free()

func _test_water_opaque_and_touch_idle() -> void:
	var sh_src: String = FileAccess.get_file_as_string("res://shaders/river_water.gdshader")
	_check(not sh_src.contains("ALPHA ="), "river_water.gdshader renders opaque (no ALPHA assignment)")

	var tc: TouchControlsOverlay = TouchControlsOverlay.new()
	get_root().add_child(tc)
	tc.set_controls_enabled(true)
	tc.attachment_active = false
	var before: int = tc.redraw_count
	for _i: int in range(30):
		tc._process(1.0 / 60.0)
	_check(tc.redraw_count == before, "TouchControlsOverlay does not redraw during idle _process frames (delta=%d)" % (tc.redraw_count - before))
	get_root().remove_child(tc)
	tc.free()

func _test_version_badge() -> void:
	var menu_scn: PackedScene = load("res://scenes/main_menu.tscn")
	var m: Control = menu_scn.instantiate()
	_check(str(m.get(&"GAME_VERSION")) == "v0.4.3", "MainMenu GAME_VERSION is v0.4.3 (got %s)" % str(m.get(&"GAME_VERSION")))
	get_root().add_child(m)
	var badge: Label = m.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.find("v0.4.3") >= 0, "MainMenu VersionCornerBadge shows v0.4.3")
	get_root().remove_child(m)
	m.free()
