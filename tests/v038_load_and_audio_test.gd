## Keersy River Race v0.3.8: Thames load speed (mesh built once) + Solo bump SFX guard
## + only the gentle Sample 4 brook loops during normal Thames cruising.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: " + msg)
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _count_water(n: Node) -> int:
	var c: int = 0
	for ch: Node in n.get_children():
		if str(ch.name).begins_with("Water"):
			c += 1
	c += _count_water_children(n)
	return c

func _count_water_children(n: Node) -> int:
	var c: int = 0
	for ch: Node in n.get_children():
		for g: Node in ch.get_children():
			if str(g.name).begins_with("Water"):
				c += 1
	return c

func _initialize() -> void:
	await process_frame
	print("=== v0.3.8 Load & Audio Suite ===")
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	var race: Node = (load("res://scenes/thames_race.tscn") as PackedScene).instantiate()
	var t0: int = Time.get_ticks_usec()
	root.add_child(race)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("  Thames Solo scene build: %.0f ms" % ms)
	_check(ms < 4000.0, "Thames Solo race scene builds in < 4 s headless (%.0f ms)" % ms)
	for _i: int in range(3):
		await process_frame
	_check(bool(race.get("race_built")), "Race finished building")

	var meshes: Array[Node] = []
	var stack: Array[Node] = [race]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if str(n.name) == "ThamesRiverMesh":
			meshes.append(n)
		for ch: Node in n.get_children():
			stack.append(ch)
	_check(meshes.size() == 1, "Exactly one ThamesRiverMesh node in the scene (%d)" % meshes.size())
	if meshes.size() == 1:
		var water: int = 0
		for ch: Node in meshes[0].get_children():
			if str(ch.name).begins_with("Water"):
				water += 1
		var names: Array[String] = []
		for ch: Node in meshes[0].get_children():
			names.append(str(ch.name))
		print("  ThamesRiverMesh children: ", names)
		_check(bool(meshes[0].get("_built")), "ThamesRiverMesh marked built")
		_check(water <= 1, "Water surface exists at most once, i.e. mesh not built twice (Water children=%d)" % water)

	var sfx: SfxManager = race.get("sfx_manager")
	var states: Dictionary = race.get("states")
	var stats_map: Dictionary = race.get("stats_map")
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	_check(sfx != null and states.size() == 3, "Solo race has SfxManager and 3 boats")
	var ids: Array = states.keys()
	ids.sort()
	var plays0: int = sfx.get_play_request_count()
	for _s: int in range(60):
		var k: int = 0
		for id: int in ids:
			var st: VesselState = states[id]
			st.position = tf.point_at(300.0 + 120.0 * float(k), -0.6 + 0.6 * float(k))
			st.velocity = Vector3.ZERO
			k += 1
		race.call("_step_local_tick")
	var touch: bool = false
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			if BumpResolver.are_touching(states[ids[i]], stats_map[ids[i]], states[ids[j]], stats_map[ids[j]]):
				touch = true
	var plays: int = sfx.get_play_request_count() - plays0
	_check(not touch, "Boats stayed separated over the 60 ticks")
	_check(plays == 0, "60 Solo ticks with boats separated trigger ZERO bump / splash SFX calls (%d)" % plays)

	print("[Ambience during normal Thames cruising]")
	for _i: int in range(120):
		await physics_frame
	var lv: Dictionary = sfx.get_ambience_levels()
	var playing: Array[String] = sfx.get_playing_loop_names()
	print("  levels=", lv, " playing=", playing)
	var rl: float = float(lv.get("river_ambience", 0.0))
	_check(rl >= 0.18 and rl <= 0.24, "river_ambience (Sample 4) at gentle gain 0.18-0.24 (%.3f)" % rl)
	var hazard_on: Array[String] = []
	for nm: String in ["rapids_roar", "waterfall_roar", "whirlpool_swirl", "underwater_loop"]:
		if float(lv.get(nm, 0.0)) > 0.005 or playing.has(nm):
			hazard_on.append(nm)
	_check(hazard_on.is_empty(), "No hazard / wake noise loops active on the Thames (%s)" % str(hazard_on))
	_check(not lv.has("water_wake"), "No synthesized water_wake loop exists")
	var extra: Array[String] = []
	for nm: String in playing:
		if nm != "river_ambience":
			extra.append(nm)
	_check(extra.is_empty(), "Only river_ambience is playing among continuous loops (%s)" % str(playing))

	print("=== v0.3.8 Load & Audio Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
