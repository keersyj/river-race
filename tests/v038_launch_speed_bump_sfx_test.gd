## Keersy River Race v0.3.8 Test Suite: fast PLAY SOLO launch (no 30 s launch-screen freeze)
## + bump / splash SFX only when boats actually touch (no loud continuous BOING noise).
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

func _initialize() -> void:
	await process_frame
	print("=== v0.3.8 Launch Speed & Bump SFX Suite ===")

	print("[Fast hinted sampling matches exact sample_at for Thames water vertices]")
	var tf: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var probe: ThamesRiverMesh = ThamesRiverMesh.new()
	probe.set("flow_field", tf)
	var rows: PackedFloat32Array = probe.call("_rows")
	var mism: int = 0
	var n: int = 0
	var t0: int = Time.get_ticks_usec()
	for r: int in rows.size():
		var s: float = rows[r]
		var c: Vector3 = tf.point_at(s, 0.0)
		var t: Vector3 = tf.tangent_at_s(s)
		var right: Vector3 = Vector3.UP.cross(t).normalized()
		var hw: float = tf.half_width_at_s(s)
		for j: int in 17:
			var lat: float = lerpf(-1.0, 1.0, float(j) / 16.0)
			var pos: Vector3 = c + right * (lat * hw)
			var a: RiverSample = tf.sample_at(pos)
			var b: RiverSample = tf.sample_at_near_s(pos, s)
			n += 1
			if (a.flow_velocity - b.flow_velocity).length() > 1e-6 or absf(a.turbulence - b.turbulence) > 1e-6 \
					or absf(a.shallow_factor - b.shallow_factor) > 1e-6 or absf(a.water_height - b.water_height) > 1e-6 \
					or absf(a.progress_s - b.progress_s) > 1e-6 or a.in_river != b.in_river:
				mism += 1
	var t_both: float = (Time.get_ticks_usec() - t0) / 1000.0
	_check(n > 15000, "Checked %d Thames water vertices" % n)
	_check(mism == 0, "sample_at_near_s() == sample_at() for every water vertex (%d mismatches)" % mism)
	probe.free()

	print("[Thames river mesh built only once]")
	var mesh_src: String = FileAccess.get_file_as_string("res://src/river/thames_river_mesh.gd")
	var race_src: String = FileAccess.get_file_as_string("res://src/game/thames_race.gd")
	_check(mesh_src.contains("not _built"), "ThamesRiverMesh._ready skips rebuilding a mesh already built before add_child")
	var i_build: int = race_src.find("tm.build(tf)")
	var i_add: int = race_src.find("add_child(tm)")
	_check(i_build >= 0 and i_add > i_build, "thames_race builds the Thames mesh before add_child (single build)")
	var tm: ThamesRiverMesh = ThamesRiverMesh.new()
	tm.build(tf)
	var before: int = tm.get_child_count()
	root.add_child(tm)
	var waters: int = 0
	for ch: Node in tm.get_children():
		if str(ch.name).begins_with("Water"):
			waters += 1
	_check(tm.get_child_count() == before and waters == 1, "Pre-built mesh keeps its %d children after entering the tree (Water nodes=%d)" % [before, waters])
	tm.queue_free()
	var tm2: ThamesRiverMesh = ThamesRiverMesh.new()
	root.add_child(tm2)
	_check(tm2.get_node_or_null("Water") != null, "A mesh added without build() still auto-builds in _ready")
	tm2.queue_free()

	print("[Thames Solo race scene loads quickly]")
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	var packed: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node = packed.instantiate()
	t0 = Time.get_ticks_usec()
	root.add_child(race)
	var ready_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("  Thames race _ready: %.0f ms (v0.3.7 was ~30000 ms)" % ready_ms)
	_check(ready_ms < 8000.0, "Thames race scene builds in < 8 s headless (%.0f ms)" % ready_ms)
	await process_frame

	print("[Bump SFX only on real contact]")
	var step_body: String = race_src.substr(race_src.find("func _step_local_tick("))
	step_body = step_body.substr(0, step_body.find("\nfunc "))
	var i_touch: int = step_body.find("BumpResolver.are_touching(")
	var i_resolve: int = step_body.find("BumpResolver.resolve(")
	var i_sfx: int = step_body.find("sfx_manager.play(\"boat_ram\"")
	_check(i_touch >= 0 and i_resolve > i_touch and i_sfx > i_resolve, "_step_local_tick checks are_touching() before resolve() and bump SFX")

	var sfx: SfxManager = race.get("sfx_manager")
	var states: Dictionary = race.get("states")
	var stats_map: Dictionary = race.get("stats_map")
	_check(sfx != null and states.size() == 3, "Solo race has SfxManager and 3 boats")
	# Park the three boats far apart (no contact possible) and step the sim.
	var ids: Array = states.keys()
	ids.sort()
	var k: int = 0
	for id: int in ids:
		var st: VesselState = states[id]
		st.position = tf.point_at(200.0 + 150.0 * float(k), -0.6 + 0.6 * float(k))
		st.velocity = Vector3.ZERO
		k += 1
	var any_touch: bool = false
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			if BumpResolver.are_touching(states[ids[i]], stats_map[ids[i]], states[ids[j]], stats_map[ids[j]]):
				any_touch = true
	_check(not any_touch, "Test setup: boats are not touching")
	var plays0: int = sfx.get_play_request_count()
	for _s: int in range(30):
		race.call("_step_local_tick")
	var plays_apart: int = sfx.get_play_request_count() - plays0
	_check(plays_apart == 0, "No bump / splash SFX while boats are apart over 30 ticks (%d plays)" % plays_apart)

	# Put boat 2 right against boat 1: a real contact must still make the bump sound.
	var p1: VesselState = states[1]
	var p2: VesselState = states[2]
	p2.position = p1.position + Vector3(0.3, 0.0, 0.0)
	# v0.3.9: a bump sound needs a meaningful impact (impulse >= 0.75); give boat 2 a real closing speed.
	var to_p1: Vector3 = p1.position - p2.position
	to_p1.y = 0.0
	p2.velocity = to_p1.normalized() * 4.0
	_check(BumpResolver.are_touching(p1, stats_map[1], p2, stats_map[2]), "Test setup: boat 2 overlaps boat 1")
	plays0 = sfx.get_play_request_count()
	race.call("_step_local_tick")
	var plays_touch: int = sfx.get_play_request_count() - plays0
	_check(plays_touch >= 1, "Real boat contact still plays the bump SFX (%d plays)" % plays_touch)

	print("=== v0.3.8 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
