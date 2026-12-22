## Captures 1280x720 screenshots of Main Menu and Live 3D Thames Race.
## Run with xvfb-run and --rendering-driver opengl3.
extends SceneTree

var _stage: int = 0
var _frames: int = 0
var _menu: Control = null
var _race: ThamesRace = null

func _process(_delta: float) -> bool:
	_frames += 1
	match _stage:
		0:
			var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
			_menu = menu_scene.instantiate()
			root.add_child(_menu)
			_stage = 1
			_frames = 0
		1:
			if _frames >= 8:
				var img: Image = root.get_texture().get_image()
				var err: Error = img.save_png("/workspace/sprint0-menu.png")
				print("Saved menu screenshot: err=%d size=%dx%d" % [err, img.get_width(), img.get_height()])
				root.remove_child(_menu)
				_menu.queue_free()
				_menu = null
				_stage = 2
				_frames = 0
		2:
			RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
			RaceLaunchConfig.p1_vessel_id = VesselRoster.LOG_FLUME
			RaceLaunchConfig.quality_preset = QualitySettings.Preset.HIGH
			var race_scene: PackedScene = load("res://scenes/thames_race.tscn")
			_race = race_scene.instantiate()
			_race.autopilot_p1 = true
			root.add_child(_race)

			# Place the 3 boats approaching the scenic London stone bridge at s = 963 m!
			var base_s: float = 890.0
			var offsets: Dictionary = {
				1: [base_s, 0.0],
				2: [base_s + 5.5, -0.28],
				3: [base_s + 8.5, 0.26],
			}
			for pid: int in offsets.keys():
				var pair: Array = offsets[pid]
				var s_pos: float = float(pair[0])
				var lat: float = float(pair[1])
				var pos: Vector3 = _race.river.point_at(s_pos, lat)
				var t: Vector3 = _race.river.tangent_at_s(s_pos)
				var yaw: float = atan2(-t.x, -t.z)
				var st: VesselState = VesselSimulation.make_initial_state(pid, pos, yaw, _race.river)
				st.velocity = VesselSimulation.forward_of(yaw) * 11.0
				st.speed = 11.0
				_race.states[pid] = st
			_race.sim_tick = 60 * 52  # ~52 seconds into the race
			_race.race_elapsed = 52.4
			_race.section_splits[1] = {1: 35.8}

			# Step 75 ticks so boats are actively racing with wakes, spray, and tilt!
			for _i: int in range(75):
				_race.step_simulation_tick()

			_stage = 3
			_frames = 0
		3:
			if _frames >= 10:
				var img2: Image = root.get_texture().get_image()
				var err2: Error = img2.save_png("/workspace/sprint0-thames-race.png")
				print("Saved race screenshot: err=%d size=%dx%d" % [err2, img2.get_width(), img2.get_height()])
				quit(0)
				return true
	return false
