extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = "thames"
	RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
	RaceLaunchConfig.quality_preset = QualitySettings.Preset.HIGH
	TouchControlsOverlay.set_user_enabled(false)

	var race_scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node = race_scene.instantiate()
	root.add_child(race)

	for _i: int in range(4):
		await process_frame

	# Freeze simulation so our showcase staging stays exact and P1 isn't capsized!
	race.set_physics_process(false)
	race.set_process(false)

	var river: ThamesRiverFlowField = race.river
	var s_p1: float = 240.0
	var p1_pos: Vector3 = river.point_at(s_p1, 0.0)
	var tan_p1: Vector3 = river.tangent_at_s(s_p1)
	var right_p1: Vector3 = Vector3.UP.cross(tan_p1).normalized()
	var yaw_p1: float = atan2(-tan_p1.x, -tan_p1.z)

	var st1: VesselState = race.states[1]
	st1.capsized = false
	st1.capsize_timer = 0.0
	st1.roll = 0.0
	st1.position = p1_pos
	st1.yaw = yaw_p1
	st1.speed = 15.8
	st1.velocity = tan_p1 * 15.8
	st1.progress_s = s_p1
	st1.held_item = VesselState.ITEM_HUMPBACK_WHALE
	st1.held_item_slot2 = VesselState.ITEM_SHARK_ATTACK
	st1.active_boost_type = VesselState.ITEM_OUTBOARD_MOTOR
	st1.active_boost_timer = 5.4
	st1.cannon_shots_left = 3
	st1.cannon_shot_cooldown = 0.6

	var whale_pos: Vector3 = p1_pos + right_p1 * 6.2 + tan_p1 * 9.5
	var shark_pos: Vector3 = p1_pos - right_p1 * 5.2 + tan_p1 * 8.5
	var ball_pos: Vector3 = p1_pos + tan_p1 * 5.8 + Vector3(0.0, 0.62, 0.0)

	race.powerup_entities["whales"] = [{
		"id": 101, "owner_peer": 1, "target_peer": 2,
		"pos": whale_pos, "dir": tan_p1, "yaw": yaw_p1 - 0.10,
		"speed": PowerUpResolver.WHALE_SPEED_MPS, "progress_s": s_p1 + 9.5,
		"age": 1.2, "dodged_peers": {}, "post_dodge_timer": -1.0,
	}]
	race.powerup_entities["sharks"] = [{
		"id": 102, "owner_peer": 2, "target_peer": 3,
		"pos": shark_pos, "dir": tan_p1, "yaw": yaw_p1 + 0.12,
		"speed": PowerUpResolver.SHARK_SPEED_MPS, "progress_s": s_p1 + 8.5,
		"age": 0.9, "dodged_peers": {}, "post_dodge_timer": -1.0,
	}]
	race.powerup_entities["cannonballs"] = [{
		"id": 103, "owner_peer": 1,
		"pos": ball_pos, "dir": tan_p1,
		"speed": PowerUpResolver.CANNONBALL_SPEED_MPS, "age": 0.2, "max_age": 2.4,
	}]

	race._sync_powerup_entities()
	race._update_minimap(race.states, 1)
	if race.visuals.has(1):
		var vv: VesselVisual = race.visuals[1] as VesselVisual
		vv.apply_state(st1, river)
		vv.trigger_cannon_flash()
	race._update_hud()

	var cam: Camera3D = race._cam_p1
	if cam != null:
		cam.global_position = p1_pos - tan_p1 * 8.2 + right_p1 * 1.4 + Vector3(0.0, 4.6, 0.0)
		cam.look_at(p1_pos + tan_p1 * 6.5 + Vector3(0.0, 0.7, 0.0), Vector3.UP)

	for _k: int in range(4):
		await process_frame
	var img1: Image = root.get_viewport().get_texture().get_image()
	img1.save_png("/workspace/v040-powerups.png")
	print("Saved /workspace/v040-powerups.png")

	# Shot 2: Close-up 3/4 side inspection of the sculpted Humpback Whale & Great White Shark!
	if cam != null:
		var mid_c: Vector3 = (whale_pos + shark_pos) * 0.5
		cam.global_position = mid_c + tan_p1 * 10.5 + right_p1 * 4.5 + Vector3(0.0, 4.2, 0.0)
		cam.look_at(mid_c + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	for _m: int in range(4):
		await process_frame
	var img2: Image = root.get_viewport().get_texture().get_image()
	img2.save_png("/workspace/v040-closeup.png")
	print("Saved /workspace/v040-closeup.png")
	quit(0)
