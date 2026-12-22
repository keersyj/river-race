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
	sky_mat.sky_top_color = Color(0.24, 0.56, 0.88)
	sky_mat.sky_horizon_color = Color(0.72, 0.88, 0.98)
	sky_mat.ground_bottom_color = Color(0.20, 0.34, 0.22)
	sky_mat.ground_horizon_color = Color(0.55, 0.72, 0.65)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env_node.environment = env
	world.add_child(env_node)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 38.0, 0.0)
	sun.light_energy = 1.30
	sun.shadow_enabled = true
	world.add_child(sun)

	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	world.add_child(mesh)
	mesh.build(field)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 52.0
	cam.far = 480.0
	world.add_child(cam)
	cam.current = true

	var s_show: float = 132.0
	var c0: Vector3 = field.point_at(s_show, 0.0)
	var tan0: Vector3 = (field.point_at(s_show + 2.0, 0.0) - field.point_at(s_show - 2.0, 0.0))
	tan0.y = 0.0
	tan0 = tan0.normalized()
	var right0: Vector3 = tan0.cross(Vector3.UP).normalized()
	var yaw0: float = atan2(-tan0.x, -tan0.z)

	var ids: Array[String] = [VesselRoster.LOG_FLUME, VesselRoster.RUBBER_DUCK, VesselRoster.KAYAK]
	var offsets: Array[float] = [-3.3, 0.0, 3.2]
	var visuals: Array[VesselVisual] = []
	for i: int in range(3):
		var v: VesselVisual = VesselVisual.new()
		world.add_child(v)
		v.setup(ids[i])
		var st: VesselState = VesselState.new()
		st.peer_id = i + 1
		st.position = c0 + right0 * offsets[i] + tan0 * (0.25 if i == 1 else -0.15)
		st.position.y = field.sample_at(st.position).water_height
		st.yaw = yaw0
		st.speed = 9.0
		st.is_paddling = true
		if i == 2:
			st.held_item = VesselState.ITEM_WATER_CANNON
		v.apply_state(st, field)
		visuals.append(v)

	cam.global_position = c0 + tan0 * 6.8 + right0 * 4.4 + Vector3(0.0, 3.1, 0.0)
	cam.look_at(c0 + Vector3(0.0, 0.72, 0.0), Vector3.UP)
	for _f: int in range(8):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v033-vessels-closeup.png")

	# Shot 2: Racing past Harrods Furniture Depository on the right bank just past Hammersmith Bridge!
	var b2_s: float = field.get_bridge_positions_s()[1]
	var s_race: float = b2_s + 38.0
	var cr: Vector3 = field.point_at(s_race, 0.0)
	var tanr: Vector3 = (field.point_at(s_race + 2.0, 0.0) - field.point_at(s_race - 2.0, 0.0))
	tanr.y = 0.0
	tanr = tanr.normalized()
	var rightr: Vector3 = tanr.cross(Vector3.UP).normalized()
	var yawr: float = atan2(-tanr.x, -tanr.z)

	var race_offs: Array[Vector2] = [Vector2(-2.2, 0.0), Vector2(2.6, 5.5), Vector2(-0.5, 11.0)]
	for i: int in range(3):
		var st2: VesselState = VesselState.new()
		st2.peer_id = i + 1
		st2.position = cr + rightr * race_offs[i].x + tanr * race_offs[i].y
		st2.position.y = field.sample_at(st2.position).water_height
		st2.yaw = yawr
		st2.speed = 13.5
		st2.is_paddling = true
		visuals[i].apply_state(st2, field)

	var hd: Node3D = mesh.get_node_or_null("ThamesRiversideScenery/HarrodsDepository") as Node3D
	cam.fov = 66.0
	cam.global_position = cr - tanr * 10.5 - rightr * 6.5 + Vector3(0.0, 6.2, 0.0)
	var look_pt: Vector3 = (hd.global_position + Vector3(0.0, 9.5, 0.0)).lerp(cr + tanr * 16.0, 0.42) if hd != null else (cr + tanr * 35.0)
	cam.look_at(look_pt, Vector3.UP)
	for _f2: int in range(8):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v033-vessels-race.png")
	print("Saved both v0.3.3 QA screenshots!")
	quit(0)
