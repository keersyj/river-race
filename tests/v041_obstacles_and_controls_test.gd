## Keersy River Race v0.4.1 Test Suite: Thames obstacles, paired buoys & dive-safe controls
## Verifies:
##   - Paired power-up buoys on The Thames & Zambezi Gorge (pairs share exact s, distinct lateral
##     offsets ~3.5-4.5 m, fewer stations than 16, 13 buoys, all inside navigable water,
##     no double-trigger when driving between a pair)
##   - Input separation: Space / . / touch JUMP trigger Dive/Hop only, never Backflip; B / ; / touch FLIP
##     trigger Backflip
##   - Upriver Thames rowing sculls: deterministic, always decreasing s, collision bump, head-on capsize,
##     dive-under clearance
##   - Cruising Thames narrowboats: deterministic slow motion, side bump deflection, head-on knock-back,
##     never traps the player
##   - Incoming Whale / Shark dive warning within range of the local player
extends SceneTree

const DT: float = 1.0 / 60.0
var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  PASS: %s" % msg)
	else:
		_fail += 1
		printerr("  FAIL: %s" % msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("=== v0.4.1 Thames Obstacles & Controls Suite ===")
	_test_paired_buoys()
	_test_input_separation_sim()
	await _test_input_separation_keys()
	_test_traffic_motion()
	_test_rower_collision_and_dive()
	_test_narrowboat_collision()
	await _test_warning_banner()
	print("=== v0.4.1 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

# ------------------------------------------------------------------------------
func _check_course_buoys(river: RiverFlowField, cname: String) -> void:
	var buoys: Array = river.call(&"get_powerup_buoys")
	var stations: Dictionary = {}
	for b: Dictionary in buoys:
		stations[int(b["station"])] = true
	_check(stations.size() < 16 and stations.size() >= 8 and stations.size() <= 10,
		"%s: fewer buoy stations than 16 (%d stations)" % [cname, stations.size()])
	_check(buoys.size() >= 12 and buoys.size() <= 14, "%s: ~12-14 buoys total (%d)" % [cname, buoys.size()])
	var pair_stations: Dictionary = {}
	for st_id: Variant in stations.keys():
		var members: Array = []
		for b: Dictionary in buoys:
			if int(b["station"]) == int(st_id):
				members.append(b)
		if members.size() == 2:
			pair_stations[st_id] = true
			var a: Dictionary = members[0]
			var c: Dictionary = members[1]
			var la: float = float(a["lat_m"])
			var lc: float = float(c["lat_m"])
			_check(is_equal_approx(float(a["s"]), float(c["s"])), "%s pair station %d: both buoys share exact s=%.1f" % [cname, int(st_id), float(a["s"])])
			_check(la * lc < 0.0 and absf(la) >= 3.5 and absf(la) <= 4.5 and absf(lc) >= 3.5 and absf(lc) <= 4.5,
				"%s pair station %d: side-by-side offsets %.2f m / %.2f m" % [cname, int(st_id), la, lc])
			var sep: float = (a["pos"] as Vector3).distance_to(c["pos"] as Vector3)
			_check(sep >= 7.0 and sep <= 9.0, "%s pair station %d: buoys %.2f m apart across the channel" % [cname, int(st_id), sep])
		else:
			_check(members.size() == 1, "%s station %d is a solo or a pair (%d buoys)" % [cname, int(st_id), members.size()])
	_check(pair_stations.size() >= 4 and pair_stations.size() <= 5, "%s: 4-5 side-by-side pair stations (%d)" % [cname, pair_stations.size()])

	# Navigable water: inside the channel with bank clearance, not in shallows, clear of bridge piers,
	# ramps and mines.
	var all_ok: bool = true
	var worst: String = ""
	var piers: Array = river.call(&"get_bridge_piers") if river.has_method(&"get_bridge_piers") else []
	for b: Dictionary in buoys:
		var s_pos: float = float(b["s"])
		var lat_m: float = float(b["lat_m"])
		var hw: float = float(river.call(&"half_width_at_s", s_pos))
		var pos: Vector3 = b["pos"]
		var rs: RiverSample = river.sample_at(pos)
		var ok: bool = rs.in_river and absf(lat_m) + 1.5 < hw and rs.shallow_factor < 0.05
		for pier: Dictionary in piers:
			var dp: Vector3 = pos - (pier["pos"] as Vector3)
			dp.y = 0.0
			if dp.length() < float(pier["half_x"]) + 3.0:
				ok = false
		if river.has_method(&"get_jump_ramps"):
			for ramp: Dictionary in river.call(&"get_jump_ramps"):
				if absf(float(ramp["s"]) - s_pos) < 7.0 and pos.distance_to(ramp["pos"]) < 6.0:
					ok = false
		if river.has_method(&"get_river_mines"):
			for mine: Dictionary in river.call(&"get_river_mines"):
				var dm: Vector3 = pos - (mine["pos"] as Vector3)
				dm.y = 0.0
				if dm.length() < 4.0:
					ok = false
		if not ok:
			all_ok = false
			worst += " #%d(s=%.0f lat=%.1f)" % [int(b["index"]), s_pos, lat_m]
	_check(all_ok, "%s: all %d buoys sit cleanly inside navigable water%s" % [cname, buoys.size(), worst])

func _test_paired_buoys() -> void:
	print("[Paired Power-Up Buoys]")
	var thames: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var zam: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	_check_course_buoys(thames, "Thames")
	_check_course_buoys(zam, "Zambezi")

	# Driving exactly between a pair must collect only ONE buoy (no double trigger).
	for river: RiverFlowField in [thames, zam]:
		var buoys: Array = river.call(&"get_powerup_buoys")
		var pair: Array = []
		for b: Dictionary in buoys:
			if bool(b["pair"]):
				pair = []
				for c: Dictionary in buoys:
					if int(c["station"]) == int(b["station"]):
						pair.append(c)
				break
		var mid: Vector3 = ((pair[0]["pos"] as Vector3) + (pair[1]["pos"] as Vector3)) * 0.5
		var kayak: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
		var st: VesselState = VesselSimulation.make_initial_state(1, mid, 0.0, river)
		st.held_item = VesselState.ITEM_NONE
		st.held_item_slot2 = VesselState.ITEM_NONE
		var states: Dictionary = {1: st}
		var cd: Dictionary = {}
		PowerUpResolver.step_world(states, {1: VesselInput.new()}, {1: kayak}, river, cd, {}, DT)
		var filled: int = (1 if st.held_item != VesselState.ITEM_NONE else 0) + (1 if st.held_item_slot2 != VesselState.ITEM_NONE else 0)
		_check(cd.size() <= 1 and filled <= 1, "%s: boat between a pair collects at most one buoy (taken=%d, slots=%d)" % ["Thames" if river is ThamesRiverFlowField else "Zambezi", cd.size(), filled])
		_check(cd.size() == 1 and filled == 1, "boat between a pair does collect the one closest buoy")
		# Aim at the left buoy: collects it.
		var st2: VesselState = VesselSimulation.make_initial_state(1, pair[0]["pos"], 0.0, river)
		var cd2: Dictionary = {}
		PowerUpResolver.step_world({1: st2}, {1: VesselInput.new()}, {1: kayak}, river, cd2, {}, DT)
		_check(st2.held_item != VesselState.ITEM_NONE and cd2.has(int(pair[0]["index"])), "aiming at one buoy of a pair collects that buoy")

# ------------------------------------------------------------------------------
func _airborne_state(river: RiverFlowField) -> VesselState:
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var st: VesselState = VesselSimulation.make_initial_state(1, river.point_at(60.0, 0.0), 0.0, river)
	var t: Vector3 = river.tangent_at_s(60.0)
	st.yaw = atan2(-t.x, -t.z)
	st.velocity = t * 12.0
	st = VesselSimulation.step(st, VesselInput.create(0, 1.0, 0.0, 0.0, false, false, true), stats, river, null, null, DT)
	for i: int in range(14):
		st = VesselSimulation.step(st, VesselInput.create(i + 1, 1.0, 0.0, 0.0, false), stats, river, null, null, DT)
	return st

func _test_input_separation_sim() -> void:
	print("[Input Separation: Space = hop/dive only, Backflip on its own input]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var air: VesselState = _airborne_state(river)
	_check(air.air_height > 0.3, "hop launched the kayak into the air (h=%.2f)" % air.air_height)
	var sp: VesselState = VesselSimulation.step(air, VesselInput.create(air.tick, 1.0, 0.0, 0.0, false, false, true, false, false, true), stats, river, null, null, DT)
	_check(sp.trick_type != VesselState.TRICK_BACKFLIP, "pressing Space/Jump (hop_pressed) mid-air does NOT start a Backflip")
	var bf: VesselState = VesselSimulation.step(air, VesselInput.create(air.tick, 1.0, 0.0, 0.0, false, false, false, false, false, false, true), stats, river, null, null, DT)
	_check(bf.trick_type == VesselState.TRICK_BACKFLIP, "dedicated Backflip input (B) mid-air starts a Backflip")
	var ser: VesselInput = VesselInput.create(5, 1.0, 0.0, 0.0, false, false, false, false, false, false, true)
	var back: VesselInput = VesselInput.deserialize(ser.serialize())
	_check(back.backflip_pressed and not back.hop_pressed and ser.serialize().size() == 8, "backflip flag round-trips in the 8-byte input packet")
	var hop_keys: Array = []
	for ev: InputEvent in InputMap.action_get_events(&"hop"):
		if ev is InputEventKey:
			hop_keys.append((ev as InputEventKey).physical_keycode)
	var flip_keys: Array = []
	for ev2: InputEvent in InputMap.action_get_events(&"backflip"):
		if ev2 is InputEventKey:
			flip_keys.append((ev2 as InputEventKey).physical_keycode)
	_check(hop_keys == [KEY_SPACE], "hop/dive action is Space")
	_check(flip_keys == [KEY_B] and not flip_keys.has(KEY_SPACE), "backflip action is B (F is Boost, so B is used), never Space")

func _key(code: Key, pressed: bool) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _test_input_separation_keys() -> void:
	print("[Keyboard Sampling in Race]")
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node = scene.instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	for i: int in range(3):
		await process_frame
	_key(KEY_SPACE, true)
	var i1: VesselInput = race._sample_p1_input(10)
	_check(i1.hop_pressed and i1.hop_held and not i1.backflip_pressed, "Solo: Space press = hop/dive edge + held, no Backflip")
	_key(KEY_SPACE, false)
	await process_frame
	race._sample_p1_input(11)
	_key(KEY_B, true)
	var i2: VesselInput = race._sample_p1_input(12)
	_check(i2.backflip_pressed and not i2.hop_pressed, "Solo: B press = Backflip, no hop")
	_key(KEY_B, false)
	await process_frame
	race._sample_p1_input(13)
	race.queue_free()
	await process_frame

	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SPLIT_SCREEN
	var race2: Node = scene.instantiate()
	race2.set_physics_process(false)
	root.add_child(race2)
	for i: int in range(3):
		await process_frame
	_key(KEY_SPACE, true)
	var s1: VesselInput = race2._sample_p1_input(20)
	_check(s1.hop_pressed and not s1.backflip_pressed, "Split P1: Space = hop/dive only")
	_key(KEY_SPACE, false)
	await process_frame
	race2._sample_p1_input(21)
	_key(KEY_B, true)
	var s2: VesselInput = race2._sample_p1_input(22)
	_check(s2.backflip_pressed and not s2.hop_pressed, "Split P1: B = Backflip")
	_key(KEY_B, false)
	await process_frame
	race2._sample_p1_input(23)
	_key(KEY_PERIOD, true)
	var s3: VesselInput = race2._sample_p2_input(24)
	_check(s3.hop_pressed and not s3.backflip_pressed, "Split P2: '.' = hop/dive only")
	_key(KEY_PERIOD, false)
	await process_frame
	race2._sample_p2_input(25)
	_key(KEY_SEMICOLON, true)
	var s4: VesselInput = race2._sample_p2_input(26)
	_check(s4.backflip_pressed and not s4.hop_pressed, "Split P2: ';' = Backflip")
	_key(KEY_SEMICOLON, false)
	await process_frame
	race2.queue_free()
	await process_frame
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO

# ------------------------------------------------------------------------------
func _test_traffic_motion() -> void:
	print("[Upriver Rowers & Narrowboats: deterministic motion]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var p0: Array[Dictionary] = ThamesTraffic.poses_at_tick(river, 0)
	var rowers: int = 0
	var nbs: int = 0
	for p: Dictionary in p0:
		if int(p["kind"]) == ThamesTraffic.KIND_ROWER:
			rowers += 1
		else:
			nbs += 1
	_check(rowers >= 3 and rowers <= 4, "Thames has 3-4 upriver rowing sculls (%d)" % rowers)
	_check(nbs >= 2 and nbs <= 3, "Thames has 2-3 cruising narrowboats (%d)" % nbs)
	var zam: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	_check(ThamesTraffic.poses_at_tick(zam, 0).is_empty(), "Traffic is Thames-only (none on Zambezi)")

	var a: Array[Dictionary] = ThamesTraffic.poses_at_tick(river, 1234)
	var b: Array[Dictionary] = ThamesTraffic.poses_at_tick(river, 1234)
	var same: bool = true
	for i: int in range(a.size()):
		if (a[i]["pos"] as Vector3) != (b[i]["pos"] as Vector3):
			same = false
	_check(same, "poses are a pure deterministic function of the race tick")

	# Rowers: s decreases whenever visible and not looping; speed ~4.5-5.5 m/s.
	var dec_ok: bool = true
	var spd_ok: bool = true
	var lanes: Dictionary = {}
	for idx: int in range(rowers):
		var prev: Dictionary = ThamesTraffic.poses_at_tick(river, 0)[idx]
		lanes[snappedf(float(prev["lat_m"]), 0.5)] = true
		for tick: int in range(6, 60 * 150, 6):
			var cur: Dictionary = ThamesTraffic.poses_at_tick(river, tick)[idx]
			var ds: float = float(cur["s"]) - float(prev["s"])
			if ds < -0.01:
				var v: float = -ds / (6.0 * DT)
				if v < 4.5 or v > 5.5:
					spd_ok = false
			elif float(cur["visibility"]) > 0.01 or float(prev["visibility"]) > 0.01:
				dec_ok = false
			# bow points upriver
			var tan_v: Vector3 = river.tangent_at_s(float(cur["s"]))
			if (cur["forward"] as Vector3).dot(tan_v) > -0.99:
				dec_ok = false
			prev = cur
	_check(dec_ok, "every rowing scull always moves upriver (decreasing s) while visible, bow pointing upstream")
	_check(spd_ok, "rowing sculls move at ~4.5-5.5 m/s")
	_check(lanes.size() >= 2, "sculls patrol distinct lateral lanes (%d)" % lanes.size())

	var nb_ok: bool = true
	for idx: int in range(rowers, rowers + nbs):
		var prev2: Dictionary = ThamesTraffic.poses_at_tick(river, 0)[idx]
		for tick: int in range(6, 60 * 300, 6):
			var cur2: Dictionary = ThamesTraffic.poses_at_tick(river, tick)[idx]
			var ds2: float = absf(float(cur2["s"]) - float(prev2["s"]))
			if ds2 > 0.01 and float(cur2["visibility"]) > 0.99:
				var v2: float = ds2 / (6.0 * DT)
				if v2 < 1.9 or v2 > 2.6:
					nb_ok = false
			if absf(float(cur2["lat_m"])) < 12.0:
				nb_ok = false
			prev2 = cur2
	_check(nb_ok, "narrowboats cruise slowly (~2.0-2.5 m/s) along bank side lanes")

func _visible_pose(river: RiverFlowField, kind: int, tick_start: int = 0) -> Dictionary:
	for tick: int in range(tick_start, tick_start + 60 * 200, 3):
		for p: Dictionary in ThamesTraffic.poses_at_tick(river, tick):
			if int(p["kind"]) == kind and float(p["visibility"]) > 0.99:
				p["tick"] = tick
				return p
	return {}

func _boat_at(river: RiverFlowField, pos: Vector3, vel: Vector3) -> VesselState:
	var st: VesselState = VesselSimulation.make_initial_state(1, pos, 0.0, river)
	st.position = pos
	st.velocity = vel
	st.speed = vel.length()
	return st

func _test_rower_collision_and_dive() -> void:
	print("[Rowing Scull Collision & Dive-Under]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var pose: Dictionary = _visible_pose(river, ThamesTraffic.KIND_ROWER)
	var tick: int = int(pose["tick"])
	var c: Vector3 = pose["pos"]
	var fwd: Vector3 = pose["forward"]            # upriver
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var down: Vector3 = -fwd                       # player travels downstream

	# Side bump
	var traffic: ThamesTraffic = ThamesTraffic.new()
	var side_pos: Vector3 = c + right * (ThamesTraffic.ROWER_HALF_BEAM + stats.collision_radius - 0.3)
	var st: VesselState = _boat_at(river, side_pos, down * 12.0)
	traffic.step({1: st}, {1: stats}, river, tick, DT)
	var kinds: Array = []
	for e: Dictionary in traffic.events:
		kinds.append(e["kind"])
	_check(kinds.has("rower_bump") and not st.capsized, "side bump with a scull staggers the player without capsizing (%s)" % str(kinds))
	_check(st.velocity.dot(down) < 12.0 * 0.8, "scull bump costs speed (%.1f m/s downstream)" % st.velocity.dot(down))
	var after: Vector3 = st.position - c
	after.y = 0.0
	_check(absf(after.dot(right)) >= ThamesTraffic.ROWER_HALF_BEAM + stats.collision_radius - 0.01, "scull bump knocks the player laterally clear")

	# Hard head-on hit: player just upstream of the scull's bow, driving downstream into it.
	var traffic2: ThamesTraffic = ThamesTraffic.new()
	var bow_pos: Vector3 = c + fwd * (ThamesTraffic.ROWER_HALF_LEN + stats.collision_radius - 0.4)
	var st2: VesselState = _boat_at(river, bow_pos, down * 14.0)
	traffic2.step({1: st2}, {1: stats}, river, tick, DT)
	var kinds2: Array = []
	for e2: Dictionary in traffic2.events:
		kinds2.append(e2["kind"])
	_check(kinds2.has("rower_capsize") and st2.capsized, "hard head-on hit with an upriver scull capsizes (%s)" % str(kinds2))

	# Dive under: submerged player passes cleanly through the scull.
	var traffic3: ThamesTraffic = ThamesTraffic.new()
	var st3: VesselState = _boat_at(river, c + right * 0.2, down * 12.0)
	st3.submerged = true
	st3.submerge_timer = 1.0
	traffic3.step({1: st3}, {1: stats}, river, tick, DT)
	_check(traffic3.events.is_empty() and not st3.capsized and absf(st3.velocity.dot(down) - 12.0) < 0.01,
		"diving underwater passes cleanly underneath a scull (no bump, no speed loss)")

func _test_narrowboat_collision() -> void:
	print("[Narrowboat Collision]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var pose: Dictionary = _visible_pose(river, ThamesTraffic.KIND_NARROWBOAT)
	var tick: int = int(pose["tick"])
	var c: Vector3 = pose["pos"]
	var fwd: Vector3 = pose["forward"]
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var down: Vector3 = -fwd
	var inward: float = -signf(float(pose["lat_m"]))   # toward mid-river
	var side_n: Vector3 = right * (inward if absf(right.dot(river.point_at(float(pose["s"]), 0.0) - c)) > 0.0 else 1.0)
	var mid: Vector3 = river.point_at(float(pose["s"]), 0.0)
	var to_mid: Vector3 = mid - c
	to_mid.y = 0.0
	side_n = to_mid.normalized()

	var traffic: ThamesTraffic = ThamesTraffic.new()
	var st: VesselState = _boat_at(river, c + side_n * (ThamesTraffic.NARROW_HALF_BEAM + stats.collision_radius - 0.3), down * 12.0 - side_n * 2.0)
	traffic.step({1: st}, {1: stats}, river, tick, DT)
	var kinds: Array = []
	for e: Dictionary in traffic.events:
		kinds.append(e["kind"])
	_check(kinds.has("narrowboat_bump") and not st.capsized, "bumping the narrowboat side deflects without capsizing (%s)" % str(kinds))
	_check(st.velocity.dot(side_n) > 0.0, "side bump pushes the player away from the narrowboat hull")
	var rel: Vector3 = st.position - c
	rel.y = 0.0
	_check(absf(rel.dot(right)) >= ThamesTraffic.NARROW_HALF_BEAM + stats.collision_radius - 0.01, "player is separated out of the narrowboat hull")

	# Never trapped: keep pushing into the hull for 3 s; the player must stay outside it.
	var trapped: bool = false
	var st_t: VesselState = _boat_at(river, c + side_n * (ThamesTraffic.NARROW_HALF_BEAM + stats.collision_radius - 0.2), -side_n * 6.0)
	var tt: ThamesTraffic = ThamesTraffic.new()
	for k: int in range(180):
		var tk: int = tick + k
		var pk: Dictionary = {}
		for p: Dictionary in ThamesTraffic.poses_at_tick(river, tk):
			if int(p["id"]) == int(pose["id"]):
				pk = p
		st_t.velocity += -side_n * 0.1
		tt.step({1: st_t}, {1: stats}, river, tk, DT)
		var sd: Array = ThamesTraffic._segment_distance(st_t.position, pk, ThamesTraffic.NARROW_HALF_LEN - ThamesTraffic.NARROW_HALF_BEAM)
		if (sd[0] as Vector3).length() < ThamesTraffic.NARROW_HALF_BEAM + stats.collision_radius - 0.1:
			trapped = true
	_check(not trapped, "pressing against a narrowboat never leaves the player stuck inside its hull")

	# Head-on
	var traffic2: ThamesTraffic = ThamesTraffic.new()
	var bow: Vector3 = c + fwd * (ThamesTraffic.NARROW_HALF_LEN + stats.collision_radius - 0.5)
	var st2: VesselState = _boat_at(river, bow, down * 13.0)
	traffic2.step({1: st2}, {1: stats}, river, tick, DT)
	var kinds2: Array = []
	for e2: Dictionary in traffic2.events:
		kinds2.append(e2["kind"])
	_check(kinds2.has("narrowboat_headon"), "head-on hit with a narrowboat is detected (%s)" % str(kinds2))
	_check(st2.velocity.dot(down) < 13.0 * 0.5 and not st2.capsized, "head-on narrowboat hit knocks the player back / slows them (%.1f m/s)" % st2.velocity.dot(down))

	# Dive under a narrowboat also clears it.
	var traffic3: ThamesTraffic = ThamesTraffic.new()
	var st3: VesselState = _boat_at(river, c, down * 12.0)
	st3.submerged = true
	traffic3.step({1: st3}, {1: stats}, river, tick, DT)
	_check(traffic3.events.is_empty(), "diving underwater passes cleanly under a narrowboat")

# ------------------------------------------------------------------------------
func _test_warning_banner() -> void:
	print("[Incoming Whale / Shark Dive Warning]")
	RaceLaunchConfig.play_mode = RaceLaunchConfig.PlayMode.SOLO
	RaceLaunchConfig.course_id = RaceLaunchConfig.COURSE_THAMES
	TouchControlsOverlay.set_user_enabled(false)
	var scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node = scene.instantiate()
	race.set_physics_process(false)
	root.add_child(race)
	for i: int in range(3):
		await process_frame
	var river: RiverFlowField = race.river
	var st: VesselState = race.states[1]
	var tan_v: Vector3 = river.tangent_at_s(st.progress_s)
	_check(race._threat_banner_p1 != null, "warning banner exists in the race HUD")
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "no warning without an incoming creature")

	# Shark 40 m away heading toward the player
	var spos: Vector3 = st.position + tan_v * 40.0
	race.powerup_entities["sharks"] = [{"id": 1, "owner_peer": 2, "target_peer": 1, "pos": spos, "dir": -tan_v, "yaw": 0.0, "speed": 29.0, "dodged_peers": {}, "post_dodge_timer": -1.0}]
	race._update_threat_banners()
	var lbl: Label = race._threat_lbl_p1
	_check(race._threat_banner_p1.visible and lbl.text.begins_with("SHARK INCOMING") and lbl.text.contains("DIVE"), "Shark within range shows 'SHARK INCOMING — PRESS SPACE TO DIVE!' (%s)" % lbl.text)
	_check(int(race.sfx_manager.play_name_counts.get("threat_warning", 0)) >= 1, "warning audio cue played when the alert appears")

	# Out of range
	race.powerup_entities["sharks"][0]["pos"] = st.position + tan_v * 80.0
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "no warning while the Shark is beyond warning range (80 m)")

	# Passed the player (behind and heading away)
	race.powerup_entities["sharks"][0]["pos"] = st.position - tan_v * 20.0
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "warning hides once the Shark has passed")

	# Dodged
	race.powerup_entities["sharks"] = [{"id": 1, "owner_peer": 2, "target_peer": 1, "pos": spos, "dir": -tan_v, "yaw": 0.0, "speed": 29.0, "dodged_peers": {1: true}, "post_dodge_timer": 1.0}]
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "warning hides once the Shark is dive-dodged")

	# Whale targeting the player
	race.powerup_entities["sharks"] = []
	race.powerup_entities["whales"] = [{"id": 2, "owner_peer": 3, "target_peer": 1, "pos": st.position + tan_v * 45.0, "dir": -tan_v, "yaw": 0.0, "speed": 22.0, "dodged_peers": {}, "post_dodge_timer": -1.0}]
	race._update_threat_banners()
	_check(race._threat_banner_p1.visible and lbl.text.begins_with("WHALE INCOMING"), "Whale within range shows 'WHALE INCOMING — PRESS SPACE TO DIVE!' (%s)" % lbl.text)
	# Whale targeting someone else
	race.powerup_entities["whales"][0]["target_peer"] = 2
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "no warning for a Whale homing on another racer")
	race.powerup_entities["whales"] = []
	race._update_threat_banners()
	_check(not race._threat_banner_p1.visible, "warning hides once the creature is gone (hit / expired)")
	_check(race.traffic != null and race._traffic_nodes.size() == 7, "race builds 4 sculls + 3 narrowboats on The Thames (%d)" % race._traffic_nodes.size())
	race.queue_free()
	await process_frame
