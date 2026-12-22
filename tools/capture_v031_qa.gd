extends SceneTree

func _init() -> void:
	# Build Zambezi Gorge scene directly for crisp, deterministic OpenGL3 visual QA screenshots
	var zf: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var zm: ZambeziRiverMesh = ZambeziRiverMesh.new()
	root.add_child(zm)
	zm.build(zf)
	zm.set_water_detail(2.0)

	# Environment matching thames_race.gd Zambezi setup
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.44, 0.84)
	sky_mat.sky_horizon_color = Color(0.98, 0.82, 0.60)
	sky_mat.sky_curve = 0.14
	sky_mat.ground_bottom_color = Color(0.16, 0.24, 0.18)
	sky_mat.ground_horizon_color = Color(0.62, 0.68, 0.60)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.88, 0.84)
	env.fog_aerial_perspective = 0.35
	env.fog_density = 0.0014
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.48
	sun.rotation_degrees = Vector3(-40.0, -34.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)

	# Add a sample Log Flume boat for scale near the waterfall and whirlpool
	var boat: VesselVisual = VesselVisual.new()
	root.add_child(boat)
	boat.setup(VesselRoster.LOG_FLUME)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 62.0
	cam.far = 600.0
	root.add_child(cam)
	cam.current = true

	call_deferred("_run_captures", zf, zm, boat, cam)

func _run_captures(zf: ZambeziRiverFlowField, zm: ZambeziRiverMesh, boat: VesselVisual, cam: Camera3D) -> void:
	# 1. Waterfall shot: dramatic 3/4 view looking UP at Devil's Chute (s=520, drop=9m, len=18m)
	#    from the lower plunge pool side so the full curved cascade, rocky chute, plunge boil & mist shine!
	var wf0: Dictionary = zf.get_waterfalls()[0]
	var s_lip: float = float(wf0["s"])
	var dl: float = float(wf0["drop_len"])
	var p_mid: Vector3 = zf.point_at(s_lip + dl * 0.55, 0.0)
	var p_below: Vector3 = zf.point_at(s_lip + dl + 28.0, 0.25)
	var t_lip: Vector3 = zf.tangent_at_s(s_lip)
	boat.global_position = zf.point_at(s_lip + dl + 14.0, -0.25)
	boat.rotation.y = atan2(-t_lip.x, -t_lip.z)

	cam.global_position = p_below + Vector3(0.0, 10.5, 0.0)
	cam.look_at(p_mid + Vector3(0.0, 1.5, 0.0), Vector3.UP)

	for i: int in range(18):
		zm.update_props(float(i) * 0.05, {}, {})
		await process_frame

	var img1: Image = root.get_viewport().get_texture().get_image()
	img1.save_png("/workspace/v031-waterfall.png")
	print("Saved /workspace/v031-waterfall.png (%dx%d)" % [img1.get_width(), img1.get_height()])

	# 2. Whirlpool shot: close-up 3/4 elevated view of Whirlpool 0 (s=290, r=10m)
	var wp0: Dictionary = zf.get_whirlpools()[0]
	var wpos: Vector3 = wp0["pos"]
	var wt: Vector3 = zf.tangent_at_s(float(wp0["s"]))
	var wr: Vector3 = Vector3.UP.cross(wt).normalized()
	boat.global_position = wpos + wr * 10.5 - wt * 4.0
	boat.rotation.y = atan2(-wt.x, -wt.z)

	cam.global_position = wpos - wt * 19.0 + wr * 6.5 + Vector3(0.0, 13.5, 0.0)
	cam.look_at(wpos + Vector3(0.0, -1.0, 0.0), Vector3.UP)

	for i: int in range(18):
		zm.update_props(1.0 + float(i) * 0.05, {}, {})
		await process_frame

	var img2: Image = root.get_viewport().get_texture().get_image()
	img2.save_png("/workspace/v031-whirlpool.png")
	print("Saved /workspace/v031-whirlpool.png (%dx%d)" % [img2.get_width(), img2.get_height()])

	quit(0)
