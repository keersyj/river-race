extends SceneTree

func _find_tick(race: Node, pair_s: float, rower_id: int, nb_id: int) -> int:
	var river: RiverFlowField = race.river
	var best: int = 0
	var best_score: float = INF
	for tick: int in range(0, 60 * 400):
		var rs: float = -1.0
		var ns: float = -1.0
		var rv: float = 0.0
		var nv: float = 0.0
		for p: Dictionary in ThamesTraffic.poses_at_tick(river, tick):
			if int(p["id"]) == rower_id:
				rs = float(p["s"])
				rv = float(p["visibility"])
			elif int(p["id"]) == nb_id:
				ns = float(p["s"])
				nv = float(p["visibility"])
		if rv < 0.99 or nv < 0.99:
			continue
		# rower ahead of the pair, narrowboat a bit further ahead
		var score: float = absf(rs - (pair_s + 14.0)) + absf(ns - (pair_s + 24.0))
		if score < best_score:
			best_score = score
			best = tick
	return best

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = "thames"
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	RaceLaunchConfig.quality_preset = QualitySettings.Preset.HIGH
	TouchControlsOverlay.set_user_enabled(false)
	var race: Node = load("res://scenes/thames_race.tscn").instantiate()
	root.add_child(race)
	for _i: int in range(4):
		await process_frame
	race.set_physics_process(false)
	race.set_process(false)

	var river: RiverFlowField = race.river
	var pair_s: float = 1120.0
	var tick: int = _find_tick(race, pair_s, 2, 11)
	race.sim_tick = tick
	race.race_elapsed = float(tick) * (1.0 / 60.0) + 0.21
	print("QA tick ", tick)

	var s_p1: float = pair_s - 24.0
	var p1_pos: Vector3 = river.point_at(s_p1, -0.05)
	var tan_p1: Vector3 = river.tangent_at_s(s_p1)
	var right_p1: Vector3 = Vector3.UP.cross(tan_p1).normalized()
	var st1: VesselState = race.states[1]
	st1.capsized = false
	st1.roll = 0.0
	st1.position = p1_pos
	st1.yaw = atan2(-tan_p1.x, -tan_p1.z)
	st1.speed = 13.0
	st1.velocity = tan_p1 * 13.0
	st1.progress_s = s_p1
	for pid: int in [2, 3]:
		if race.states.has(pid):
			var so: VesselState = race.states[pid]
			so.position = river.point_at(s_p1 - 30.0 - float(pid) * 6.0, 0.3)
			so.progress_s = s_p1 - 30.0

	# Incoming shark homing on the local player, within warning range.
	race.powerup_entities["sharks"] = [{
		"id": 201, "owner_peer": 3, "target_peer": 1,
		"pos": p1_pos + tan_p1 * 34.0 + right_p1 * 11.0, "dir": -tan_p1, "yaw": atan2(tan_p1.x, tan_p1.z),
		"speed": PowerUpResolver.SHARK_SPEED_MPS, "progress_s": s_p1 + 34.0,
		"age": 1.0, "dodged_peers": {}, "post_dodge_timer": -1.0,
	}]
	for pid2: int in race.visuals.keys():
		(race.visuals[pid2] as VesselVisual).apply_state(race.states[pid2], river)
	race._sync_powerup_entities()
	race._sync_traffic()
	race._update_minimap(race.states, 1)
	race._update_hud()
	race._update_threat_banners()
	if race.river_mesh != null and race.river_mesh.has_method(&"update_props"):
		race.river_mesh.call(&"update_props", race.race_elapsed, {}, {})

	var cam: Camera3D = race._cam_p1
	if cam != null:
		cam.fov = 55.0
		cam.global_position = p1_pos - tan_p1 * 5.0 + Vector3(0.0, 3.8, 0.0)
		cam.look_at(river.point_at(pair_s + 10.0, 0.10) + Vector3(0.0, 0.5, 0.0), Vector3.UP)
	for _k: int in range(6):
		await process_frame
	race._update_threat_banners()
	await process_frame
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("/workspace/v041-rower-and-buoys.png")
	print("Saved /workspace/v041-rower-and-buoys.png banner=", race._threat_banner_p1.visible, " ", race._threat_lbl_p1.text)
	for p: Dictionary in ThamesTraffic.poses_at_tick(river, tick):
		print("  traffic ", p["id"], " s=", snappedf(float(p["s"]), 0.1), " lat=", p["lat_m"], " vis=", snappedf(float(p["visibility"]), 0.01))

	# Close-up of a scull and a narrowboat for model QA
	var rp: Vector3 = Vector3.ZERO
	var np: Vector3 = Vector3.ZERO
	for p2: Dictionary in ThamesTraffic.poses_at_tick(river, tick):
		if int(p2["id"]) == 2:
			rp = p2["pos"]
		elif int(p2["id"]) == 11:
			np = p2["pos"]
	if cam != null:
		var fwd_up: Vector3 = -tan_p1
		cam.global_position = rp + fwd_up * 7.5 + right_p1 * 6.0 + Vector3(0.0, 3.6, 0.0)
		cam.look_at(rp + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	for _m: int in range(4):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v041/scull-closeup.png")
	if cam != null:
		cam.global_position = np - tan_p1 * 12.0 - right_p1 * 8.0 + Vector3(0.0, 5.5, 0.0)
		cam.look_at(np + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	for _n: int in range(4):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/workspace/v041/narrowboat-closeup.png")
	print("Saved closeups")
	quit(0)
