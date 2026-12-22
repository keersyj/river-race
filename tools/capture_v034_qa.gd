extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var world: Node3D = Node3D.new()
	root.add_child(world)
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.58, 0.88)
	sky_mat.sky_horizon_color = Color(0.78, 0.88, 0.96)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env_node.environment = env
	world.add_child(env_node)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 20.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	world.add_child(sun)
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	world.add_child(mesh)
	mesh.build(field)
	var hd: Node3D = mesh.get_node_or_null("ThamesRiversideScenery/HarrodsDepository") as Node3D
	var cam: Camera3D = Camera3D.new()
	cam.fov = 50.0
	cam.far = 600.0
	world.add_child(cam)
	cam.current = true
	# From the river, slightly downstream-left, looking across at the depository
	var basis_x: Vector3 = hd.global_transform.basis.x   # points away from river
	var to_river: Vector3 = -basis_x
	cam.global_position = hd.global_position + to_river * 64.0 - hd.global_transform.basis.z * 10.0 + Vector3(0.0, 3.0, 0.0)
	cam.look_at(hd.global_position + Vector3(0.0, 13.0, 0.0), Vector3.UP)
	for _f: int in range(10):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v034-harrods-depository.png")
	print("saved")
	quit(0)
