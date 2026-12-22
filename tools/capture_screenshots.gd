## Captures 1280x720 v0.2.0 screenshots of The Thames Race & Power-Up/Trick Action.
extends SceneTree

var _stage: int = 0
var _frames: int = 0
var _race: ThamesRace = null

func _process(_delta: float) -> bool:
	_frames += 1
	match _stage:
		0:
			RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
			RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
			RaceLaunchConfig.quality_preset = QualitySettings.Preset.HIGH
			var race_scene: PackedScene = load("res://scenes/thames_race.tscn")
			_race = race_scene.instantiate()
			_race.autopilot_p1 = true
			root.add_child(_race)
			# Freeze physics so software-GL render frames don't advance past the framed props!
			_race.set_physics_process(false)

			# Shot 1: Framing Power-Up Buoy (s=906), Spiked River Mine (s=908), Jump Ramp (s=916), London Bridge & rushing currents!
			var base_s: float = 891.0
			var offsets: Dictionary = {
				1: [base_s, 0.0],
				2: [base_s + 8.0, -0.18],
				3: [base_s + 11.5, 0.16],
			}
			for pid: int in offsets.keys():
				var pair: Array = offsets[pid]
				var s_pos: float = float(pair[0])
				var lat: float = float(pair[1])
				var pos: Vector3 = _race.river.point_at(s_pos, lat)
				var t: Vector3 = _race.river.tangent_at_s(s_pos)
				var yaw: float = atan2(-t.x, -t.z)
				var st: VesselState = VesselSimulation.make_initial_state(pid, pos, yaw, _race.river)
				st.velocity = VesselSimulation.forward_of(yaw) * 12.5
				st.speed = 12.5
				st.is_paddling = true
				if pid == 1:
					st.stamina = 78.0
					st.held_item = VesselState.ITEM_HOOK
				_race.states[pid] = st
			_race.sim_tick = 60 * 48
			_race.race_elapsed = 48.2
			_race.section_splits[1] = {1: 31.4}
			_race._sync_visuals_and_cameras(1.0)
			_race._update_hud()
			_stage = 1
			_frames = 0
		1:
			if _frames >= 8:
				var img: Image = root.get_texture().get_image()
				var err: Error = img.save_png("/workspace/v020-thames-race.png")
				print("Saved v020-thames-race.png: err=%d size=%dx%d" % [err, img.get_width(), img.get_height()])
				_stage = 2
				_frames = 0
		2:
			# Shot 2: Action shot! P1 with Heavy Ram gold aura + glowing Hook tow-rope pulling toward Kayak (anchored!) + Rubber Duck mid-air Barrel Roll off the ramp!
			var base_s2: float = 900.0
			for pid: int in [1, 2, 3]:
				var s_p: float = base_s2 if pid == 1 else (base_s2 + 12.5 if pid == 2 else base_s2 + 19.5)
				var lat: float = -0.02 if pid == 1 else (0.12 if pid == 2 else -0.18)
				var pos: Vector3 = _race.river.point_at(s_p, lat)
				var t: Vector3 = _race.river.tangent_at_s(s_p)
				var yaw: float = atan2(-t.x, -t.z)
				var st: VesselState = VesselSimulation.make_initial_state(pid, pos, yaw, _race.river)
				st.velocity = VesselSimulation.forward_of(yaw) * 14.5
				st.speed = 14.5
				st.is_paddling = true
				if pid == 1:
					st.stamina = 64.0
					st.hook_target_peer = 2
					st.hook_timer = 12.0
					st.active_boost_type = VesselState.ITEM_BOOST_MASS
					st.active_boost_timer = 4.8
					st.held_item = VesselState.ITEM_ANCHOR
				elif pid == 2:
					st.hooked_by_peer = 1
					st.hook_timer = 12.0
					st.anchored = true
					st.anchor_timer = 11.0
				elif pid == 3:
					st.position.y += 3.0
					st.air_height = 3.0
					st.air_time = 0.65
					st.trick_type = VesselState.TRICK_BARREL_ROLL
					st.trick_progress = 0.35
					st.is_paddling = false
				_race.states[pid] = st
			_race._sync_visuals_and_cameras(1.0)
			_race._update_hud()
			_stage = 3
			_frames = 0
		3:
			if _frames >= 8:
				var img2: Image = root.get_texture().get_image()
				var err2: Error = img2.save_png("/workspace/v020-action.png")
				print("Saved v020-action.png: err=%d size=%dx%d" % [err2, img2.get_width(), img2.get_height()])
				quit(0)
				return true
	return false
