extends SceneTree

func _initialize() -> void:
	_run()

func _run() -> void:
	var world: Node3D = Node3D.new()
	root.add_child(world)

	# Daylight sky + warm sun lighting (matching Thames race scene)
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.56, 0.88)
	sky_mat.sky_horizon_color = Color(0.70, 0.86, 0.96)
	sky_mat.ground_bottom_color = Color(0.22, 0.36, 0.20)
	sky_mat.ground_horizon_color = Color(0.55, 0.68, 0.58)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env_node.environment = env
	world.add_child(env_node)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 1.25
	world.add_child(sun)

	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	world.add_child(mesh)
	mesh.build(field)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 66.0
	cam.far = 450.0
	world.add_child(cam)
	cam.current = true

	var bridges: PackedFloat32Array = field.get_bridge_positions_s()
	var b1_s: float = bridges[0]  # Barnes Railway Bridge
	var b2_s: float = bridges[1]  # Hammersmith Bridge

	# Shot 1: Approaching Hammersmith Bridge (green-and-gold suspension towers, catenary chains, Putney/Hammersmith banks)
	var cam_p2: Vector3 = field.point_at(b2_s - 56.0, -0.18) + Vector3(0.0, 12.5, 0.0)
	var look_p2: Vector3 = field.point_at(b2_s + 4.0, 0.0) + Vector3(0.0, 9.5, 0.0)
	cam.global_position = cam_p2
	cam.look_at(look_p2, Vector3.UP)
	for _i in range(6):
		await process_frame
	var img1: Image = root.get_viewport().get_texture().get_image()
	img1.save_png("/workspace/v032-hammersmith-bridge.png")
	print("Saved /workspace/v032-hammersmith-bridge.png")

	# Shot 2: Barnes Railway Bridge + Barnes/Chiswick riverside terraces, weeping willows & transparent shallow shoal
	var cam_p1: Vector3 = field.point_at(b1_s - 54.0, 0.22) + Vector3(0.0, 11.5, 0.0)
	var look_p1: Vector3 = field.point_at(b1_s + 6.0, -0.08) + Vector3(0.0, 6.2, 0.0)
	cam.global_position = cam_p1
	cam.look_at(look_p1, Vector3.UP)
	for _i in range(6):
		await process_frame
	var img2: Image = root.get_viewport().get_texture().get_image()
	img2.save_png("/workspace/v032-barnes-putney.png")
	print("Saved /workspace/v032-barnes-putney.png")

	quit(0)
