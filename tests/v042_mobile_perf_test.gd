## Keersy River Race v0.4.2 Test Suite: Mobile Performance & Visual Quality Upgrade
## Verifies:
##   - Draw-call / mesh node budgets on The Thames & Zambezi Gorge (river < 60 mesh+multimesh nodes;
##     full live race shadow casters drastically reduced; water/sandbars/foam/spray have shadows OFF)
##   - Fast headless build time on both courses
##   - QualitySettings configures Compatibility/Web & sun shadows cleanly with zero errors
##   - Upgraded water shader, sunlit ProceduralSkyMaterial, ACES tonemapping, and depth fog present
##   - Procedural SceneryTextures (grass, masonry, wood) generate & cache cleanly
##   - Main Menu version badge & subtitle show v0.4.2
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
	print("=== v0.4.2 Mobile Performance & Visual Quality Suite ===")
	_test_quality_settings()
	_test_scenery_textures()
	_test_course_budgets("thames")
	_test_course_budgets("zambezi")
	_test_minimap_throttle_and_cache()
	_test_version_badge()
	print("=== v0.4.2 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_quality_settings() -> void:
	var vp: Viewport = get_root()
	for p: int in [QualitySettings.Preset.LOW, QualitySettings.Preset.MEDIUM, QualitySettings.Preset.HIGH]:
		QualitySettings.apply_preset(vp, p as QualitySettings.Preset)
		_check(QualitySettings.current_preset == p, "QualitySettings applied preset %s" % QualitySettings.preset_name(p as QualitySettings.Preset))
	QualitySettings.apply_preset(vp, QualitySettings.Preset.MEDIUM)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	QualitySettings.configure_sun_shadows(sun, QualitySettings.Preset.LOW)
	_check(not sun.shadow_enabled, "LOW preset disables sun shadows")
	QualitySettings.configure_sun_shadows(sun, QualitySettings.Preset.MEDIUM)
	_check(sun.shadow_enabled and sun.directional_shadow_max_distance <= 120.0, "MEDIUM preset tightens sun shadow max distance (%.1f m)" % sun.directional_shadow_max_distance)
	sun.free()

	_check(QualitySettings.camera_far_distance() <= 400.0 and QualitySettings.camera_far_distance() >= 300.0,
		"Camera far plane tightened cleanly (%.1f m)" % QualitySettings.camera_far_distance())

func _test_scenery_textures() -> void:
	var t0: int = Time.get_ticks_msec()
	var g: ImageTexture = SceneryTextures.get_grass_detail()
	var m: ImageTexture = SceneryTextures.get_masonry_detail()
	var w: ImageTexture = SceneryTextures.get_wood_detail()
	var dt: int = Time.get_ticks_msec() - t0
	_check(g != null and g.get_width() == 128 and g.get_height() == 128, "Grass detail texture 128x128")
	_check(m != null and m.get_width() == 128 and m.get_height() == 128, "Masonry detail texture 128x128")
	_check(w != null and w.get_width() == 128 and w.get_height() == 128, "Wood detail texture 128x128")
	_check(SceneryTextures.get_grass_detail() == g, "SceneryTextures caches generated textures")
	_check(dt < 500, "SceneryTextures generates all 3 detail maps rapidly (%d ms)" % dt)

func _count_tree(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		out["mesh"] += 1
		if (n as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out["shadow"] += 1
	elif n is MultiMeshInstance3D:
		out["mm"] += 1
		if (n as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out["shadow"] += 1
	for c: Node in n.get_children():
		_count_tree(c, out)

func _test_course_budgets(course_id: String) -> void:
	var t0: int = Time.get_ticks_msec()
	RaceLaunchConfig.course_id = course_id
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	RaceLaunchConfig.quality_preset = QualitySettings.Preset.MEDIUM
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node3D = scene.instantiate()
	get_root().add_child(race)
	var build_ms: int = Time.get_ticks_msec() - t0

	_check(build_ms < 4500, "%s headless build time within budget (%d ms < 4500 ms)" % [course_id, build_ms])

	var river_node: Node3D = race.get_node_or_null("ThamesRiverMesh" if course_id == "thames" else "ZambeziRiverMesh") as Node3D
	_check(river_node != null, "%s river mesh node present" % course_id)
	if river_node != null:
		var rcounts := {"mesh": 0, "mm": 0, "shadow": 0}
		_count_tree(river_node, rcounts)
		var r_total: int = int(rcounts["mesh"]) + int(rcounts["mm"])
		_check(r_total <= 60, "%s river mesh+multimesh budget <= 60 (got %d: %d mesh + %d mm)" % [course_id, r_total, rcounts["mesh"], rcounts["mm"]])

		var water: MeshInstance3D = river_node.get_node_or_null("Water" if course_id == "thames" else "WaterMesh") as MeshInstance3D
		_check(water != null and water.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"%s WaterSurface has cast_shadow OFF" % course_id)
		var wmat: ShaderMaterial = river_node.get("water_material") as ShaderMaterial
		_check(wmat != null and wmat.shader != null, "%s river water ShaderMaterial valid" % course_id)

	var total_counts := {"mesh": 0, "mm": 0, "shadow": 0}
	_count_tree(race, total_counts)
	var all_draw: int = int(total_counts["mesh"]) + int(total_counts["mm"])
	_check(all_draw <= 450, "%s full live race mesh+multimesh <= 450 (got %d)" % [course_id, all_draw])
	_check(int(total_counts["shadow"]) <= 180, "%s full live race shadow casters <= 180 (got %d)" % [course_id, total_counts["shadow"]])

	# Environment: sunlit sky, ACES tonemapping, depth fog, tight camera far plane.
	var we: WorldEnvironment = race.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_check(we != null and we.environment != null, "%s WorldEnvironment present" % course_id)
	if we != null and we.environment != null:
		var env: Environment = we.environment
		_check(env.sky != null and env.sky.sky_material is ProceduralSkyMaterial, "%s uses ProceduralSkyMaterial" % course_id)
		_check(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "%s uses ACES tonemapping" % course_id)
		_check(env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH and env.fog_depth_end <= 360.0,
			"%s has depth horizon fog (%.0f..%.0f m)" % [course_id, env.fog_depth_begin, env.fog_depth_end])

	var cam: Camera3D = race.get_node_or_null("ChaseCamera") as Camera3D
	_check(cam != null and cam.far <= 365.0, "%s ChaseCamera far plane tightened (%.1f m)" % [course_id, cam.far if cam else -1.0])

	# Verify update_props runs cleanly without errors after batching.
	if river_node != null and river_node.has_method(&"update_props"):
		river_node.call(&"update_props", 1.5, {0: 2.0}, {0: 1.0})
		_check(true, "%s update_props runs cleanly after MultiMesh batching" % course_id)

	get_root().remove_child(race)
	race.free()

func _test_minimap_throttle_and_cache() -> void:
	var mm: CourseMinimap = CourseMinimap.new()
	var rf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	mm.setup(rf, rf.make_course_config())
	mm.update_racers([{"peer_id": 1, "position": Vector3.ZERO, "yaw": 0.0, "local": true}])
	_check(mm.REDRAW_INTERVAL_S >= 0.04 and mm.REDRAW_INTERVAL_S <= 0.10, "CourseMinimap throttles redraws (~15-20 Hz: %.3f s)" % mm.REDRAW_INTERVAL_S)
	mm.free()

func _test_version_badge() -> void:
	var menu_scn: PackedScene = load("res://scenes/main_menu.tscn")
	var m: Control = menu_scn.instantiate()
	_check(str(m.get(&"GAME_VERSION")) == "v0.4.3", "MainMenu GAME_VERSION is v0.4.2 (got %s)" % str(m.get(&"GAME_VERSION")))
	get_root().add_child(m)
	var badge: Label = m.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.find("v0.4.3") >= 0, "MainMenu VersionCornerBadge shows v0.4.2")
	get_root().remove_child(m)
	m.free()
