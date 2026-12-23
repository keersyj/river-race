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
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	world.add_child(env_node)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -30.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	world.add_child(sun)
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	world.add_child(mesh)
	mesh.build(field)
	var br: Node3D = mesh.get_node("Bridge1") as Node3D
	var cam: Camera3D = Camera3D.new()
	cam.fov = 48.0
	cam.far = 900.0
	world.add_child(cam)
	cam.current = true
	var bx: Vector3 = br.global_transform.basis.x
	var bz: Vector3 = br.global_transform.basis.z   # points upstream (local -Z faces downstream)
	var side: float = float(OS.get_environment("QA_SIDE")) if OS.has_environment("QA_SIDE") else -1.0
	var dist: float = float(OS.get_environment("QA_DIST")) if OS.has_environment("QA_DIST") else 62.0
	var off: float = float(OS.get_environment("QA_OFF")) if OS.has_environment("QA_OFF") else 22.0
	cam.global_position = br.global_position + bz * side * dist + bx * off + Vector3(0.0, 2.2, 0.0)
	cam.look_at(br.global_position + Vector3(0.0, 8.0, 0.0), Vector3.UP)
	for _f: int in range(12):
		await process_frame
	var out: String = OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/workspace/v0310-barnes-bridge.png"
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit(0)
