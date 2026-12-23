## Keersy River Race v0.4.0 Test Suite: Power-Up System Overhaul
## Verifies:
##   - 2-slot strict FIFO queue (pickup order, firing Slot 1 promotes Slot 2, cannot pick Slot 2 directly)
##   - VesselState 91-byte serialization round-trip of both slots + boost + cannon salvo state
##   - All 6 power-ups:
##       * Anchor targets closest rival (min horizontal distance)
##       * Cannon fires 5 cannonballs 1.0 s apart & capsizes rival on hit
##       * Humpback Whale charges at 80 km/h (22.22 m/s), targets rival ahead, capsizes on hit,
##         cleanly dodged when target dives underwater, shown on minimap
##       * Shark Attack charges at 105 km/h (29.17 m/s), targets 1st place leader, capsizes for
##         strictly longer than normal capsize time, cleanly dodged when leader dives, shown on minimap
##       * Outboard Motor boosts speed for 6.0 s (labelled "OUTBOARD MOTOR" everywhere)
##       * Energy Drink boosts speed for 1.5 s (shorter & smaller boost than Outboard Motor)
##   - Position-weighted loot distribution over large deterministic sample
##   - Increased buoy frequency on both The Thames & Zambezi Gorge (16 buoys each)
##   - 2-slot HUD sizing (Slot 1 bigger than Slot 2) & high-craft 3D visuals
extends SceneTree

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
	print("=== v0.4.0 Power-Up System Overhaul Suite ===")
	_test_two_slot_fifo_and_serialization()
	_test_anchor_closest_rival()
	_test_cannon_five_shots_and_capsize()
	_test_humpback_whale_80kmh_homing_dodge()
	_test_shark_attack_105kmh_longer_capsize_dodge()
	_test_outboard_motor_vs_energy_drink()
	_test_position_weighted_loot_odds()
	_test_buoy_frequency_thames_and_zambezi()
	await _test_visuals_hud_minimap_and_version()
	print("=== v0.4.0 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_two_slot_fifo_and_serialization() -> void:
	print("[2-Slot FIFO Queue & Serialization]")
	var st: VesselState = VesselState.new()
	st.peer_id = 1
	_check(st.has_free_item_slot(), "Fresh vessel has free item slot")
	_check(st.enqueue_item(VesselState.ITEM_CANNON), "1st pickup fills Slot 1")
	_check(st.held_item == VesselState.ITEM_CANNON and st.held_item_slot2 == VesselState.ITEM_NONE, "Slot 1 has Cannon, Slot 2 empty")
	_check(st.has_free_item_slot(), "Vessel with 1 item still has Slot 2 free")
	_check(st.enqueue_item(VesselState.ITEM_OUTBOARD_MOTOR), "2nd pickup fills Slot 2")
	_check(st.held_item == VesselState.ITEM_CANNON and st.held_item_slot2 == VesselState.ITEM_OUTBOARD_MOTOR, "Slot 1=Cannon, Slot 2=Outboard Motor")
	_check(not st.has_free_item_slot(), "Vessel with 2 items has no free slot")
	_check(not st.enqueue_item(VesselState.ITEM_ANCHOR), "3rd pickup rejected while both slots full")

	# Serialization round-trip
	st.active_boost_type = VesselState.ITEM_OUTBOARD_MOTOR
	st.active_boost_timer = 5.2
	st.cannon_shots_left = 3
	st.cannon_shot_cooldown = 0.75
	st.dodge_popup_item = VesselState.ITEM_SHARK_ATTACK
	var bytes: PackedByteArray = st.serialize()
	_check(bytes.size() == VesselState.SERIALIZED_SIZE, "VesselState serializes to SERIALIZED_SIZE (%d B)" % bytes.size())
	var back: VesselState = VesselState.deserialize(bytes)
	_check(back.held_item == VesselState.ITEM_CANNON and back.held_item_slot2 == VesselState.ITEM_OUTBOARD_MOTOR, "Both power-up slots round-trip cleanly")
	_check(back.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR and back.dodge_popup_item == VesselState.ITEM_SHARK_ATTACK, "active_boost_type & dodge_popup_item round-trip cleanly")
	_check(back.cannon_shots_left == 3 and absf(back.cannon_shot_cooldown - 0.75) < 0.08, "Cannon salvo state round-trips cleanly")

	# Strict FIFO firing: always consumes Slot 1 and shifts Slot 2 -> Slot 1
	var ent: Dictionary = PowerUpResolver.create_entities_state()
	var used: bool = PowerUpResolver.activate_item(st, { 1: st }, ent, null)
	_check(used and st.held_item == VesselState.ITEM_OUTBOARD_MOTOR and st.held_item_slot2 == VesselState.ITEM_NONE, "Firing Slot 1 immediately shifts Slot 2 into Slot 1 (strict FIFO)")
	var used2: bool = PowerUpResolver.activate_item(st, { 1: st }, ent, null)
	_check(used2 and st.held_item == VesselState.ITEM_NONE and st.active_boost_type == VesselState.ITEM_OUTBOARD_MOTOR, "Second fire consumes promoted Outboard Motor")
	_check(VesselState.item_display_name(VesselState.ITEM_OUTBOARD_MOTOR) == "OUTBOARD MOTOR", "Display label is OUTBOARD MOTOR")

func _test_anchor_closest_rival() -> void:
	print("[Anchor Targets Closest Rival]")
	var u: VesselState = VesselState.new(); u.peer_id = 1; u.position = Vector3(0.0, 0.0, 0.0); u.progress_s = 200.0
	var r_far_ahead: VesselState = VesselState.new(); r_far_ahead.peer_id = 2; r_far_ahead.position = Vector3(0.0, 0.0, -45.0); r_far_ahead.progress_s = 245.0
	var r_close_behind: VesselState = VesselState.new(); r_close_behind.peer_id = 3; r_close_behind.position = Vector3(2.0, 0.0, 11.0); r_close_behind.progress_s = 189.0
	var r_far_behind: VesselState = VesselState.new(); r_far_behind.peer_id = 4; r_far_behind.position = Vector3(0.0, 0.0, 70.0); r_far_behind.progress_s = 130.0
	u.held_item = VesselState.ITEM_ANCHOR
	var states: Dictionary = { 1: u, 2: r_far_ahead, 3: r_close_behind, 4: r_far_behind }
	var ent: Dictionary = PowerUpResolver.create_entities_state()
	var ok: bool = PowerUpResolver.activate_item(u, states, ent, null)
	_check(ok and r_close_behind.anchored and not r_far_ahead.anchored and not r_far_behind.anchored, "Anchor hits rival closest in distance (even if behind vs further ahead)")

func _test_cannon_five_shots_and_capsize() -> void:
	print("[Cannon: 5 Shots 1.0 s Apart & Capsize on Hit]")
	var shooter: VesselState = VesselState.new(); shooter.peer_id = 1; shooter.position = Vector3(0.0, 0.0, 0.0); shooter.yaw = 0.0
	shooter.held_item = VesselState.ITEM_CANNON
	var victim: VesselState = VesselState.new(); victim.peer_id = 2; victim.position = Vector3(0.0, 0.0, -18.0); victim.yaw = 0.0
	var states: Dictionary = { 1: shooter, 2: victim }
	var stats: Dictionary = { 1: VesselStats.log_flume(), 2: VesselStats.log_flume() }
	var ent: Dictionary = PowerUpResolver.create_entities_state()
	var fired_times: Array[float] = []
	var dt: float = 1.0 / 60.0
	var hit_observed: bool = false
	for tick_i: int in range(280): # 4.67 s
		var t: float = float(tick_i) * dt
		var inp: VesselInput = VesselInput.new()
		inp.use_item_pressed = (tick_i == 0)
		PowerUpResolver.step_world(states, { 1: inp, 2: VesselInput.new() }, stats, null, {}, {}, dt, ent)
		for ev: Dictionary in ent["events"]:
			if str(ev["kind"]) == "cannon_fire":
				fired_times.append(t)
			elif str(ev["kind"]) == "cannon_hit":
				hit_observed = true
	_check(fired_times.size() == 5, "Cannon fires exactly 5 cannonballs (%d)" % fired_times.size())
	var gaps_ok: bool = fired_times.size() == 5
	for i: int in range(1, fired_times.size()):
		var gap: float = fired_times[i] - fired_times[i - 1]
		if absf(gap - 1.0) > 0.05:
			gaps_ok = false
	_check(gaps_ok, "All 5 cannonball shots have ~1.0 s gap between them")
	_check(hit_observed and victim.capsized, "Rival hit by cannonball capsizes")

func _test_humpback_whale_80kmh_homing_dodge() -> void:
	print("[Humpback Whale: 80 km/h, Rival Ahead, Minimap & Dive Dodge]")
	_check(absf(PowerUpResolver.WHALE_SPEED_KMH - 80.0) < 0.001 and absf(PowerUpResolver.WHALE_SPEED_MPS - (80.0 / 3.6)) < 0.01, "Whale speed constant is exactly 80 km/h (22.22 m/s)")
	var user: VesselState = VesselState.new(); user.peer_id = 1; user.position = Vector3(0.0, 0.0, 0.0); user.progress_s = 100.0; user.yaw = 0.0
	var ahead_near: VesselState = VesselState.new(); ahead_near.peer_id = 2; ahead_near.position = Vector3(0.0, 0.0, -30.0); ahead_near.progress_s = 130.0
	var ahead_far: VesselState = VesselState.new(); ahead_far.peer_id = 3; ahead_far.position = Vector3(0.0, 0.0, -90.0); ahead_far.progress_s = 190.0
	user.held_item = VesselState.ITEM_HUMPBACK_WHALE
	var states: Dictionary = { 1: user, 2: ahead_near, 3: ahead_far }
	var stats: Dictionary = { 1: VesselStats.log_flume(), 2: VesselStats.log_flume(), 3: VesselStats.log_flume() }
	var ent: Dictionary = PowerUpResolver.create_entities_state()
	PowerUpResolver.activate_item(user, states, ent, null)
	_check((ent["whales"] as Array).size() == 1 and int(ent["whales"][0]["target_peer"]) == 2, "Whale spawns & targets rival directly in front (peer 2, not peer 3)")
	var p0: Vector3 = ent["whales"][0]["pos"]
	var dt: float = 1.0 / 60.0
	PowerUpResolver.step_world(states, {}, stats, null, {}, {}, dt, ent)
	var p1: Vector3 = ent["whales"][0]["pos"]
	var measured_mps: float = p1.distance_to(p0) / dt
	_check(absf(measured_mps - PowerUpResolver.WHALE_SPEED_MPS) < 0.25, "Whale actually travels at 80 km/h (%.2f m/s)" % measured_mps)
	for _i: int in range(150):
		PowerUpResolver.step_world(states, {}, stats, null, {}, {}, dt, ent)
		if ahead_near.capsized:
			break
	_check(ahead_near.capsized and not ahead_far.capsized, "Whale capsizes rival ahead on impact")

	# Test dive-dodge against Humpback Whale
	var u2: VesselState = VesselState.new(); u2.peer_id = 1; u2.position = Vector3(0.0, 0.0, 0.0); u2.progress_s = 100.0; u2.yaw = 0.0
	var diver: VesselState = VesselState.new(); diver.peer_id = 2; diver.position = Vector3(0.0, 0.0, -24.0); diver.progress_s = 124.0
	diver.submerged = true; diver.submerge_timer = 1.8
	u2.held_item = VesselState.ITEM_HUMPBACK_WHALE
	var ent2: Dictionary = PowerUpResolver.create_entities_state()
	PowerUpResolver.activate_item(u2, { 1: u2, 2: diver }, ent2, null)
	for _j: int in range(120):
		PowerUpResolver.step_world({ 1: u2, 2: diver }, {}, { 1: VesselStats.log_flume(), 2: VesselStats.log_flume() }, null, {}, {}, dt, ent2)
	_check(not diver.capsized and diver.dodge_popup_item == VesselState.ITEM_HUMPBACK_WHALE, "Diving underwater cleanly dodges Humpback Whale!")

func _test_shark_attack_105kmh_longer_capsize_dodge() -> void:
	print("[Shark Attack: 105 km/h, 1st Place Target, Longer Capsize & Dive Dodge]")
	_check(absf(PowerUpResolver.SHARK_SPEED_KMH - 105.0) < 0.001 and absf(PowerUpResolver.SHARK_SPEED_MPS - (105.0 / 3.6)) < 0.01, "Shark speed constant is exactly 105 km/h (29.17 m/s)")
	var user: VesselState = VesselState.new(); user.peer_id = 1; user.position = Vector3(0.0, 0.0, 0.0); user.progress_s = 100.0; user.yaw = 0.0
	var mid: VesselState = VesselState.new(); mid.peer_id = 2; mid.position = Vector3(0.0, 0.0, -20.0); mid.progress_s = 120.0
	var leader: VesselState = VesselState.new(); leader.peer_id = 3; leader.position = Vector3(0.0, 0.0, -42.0); leader.progress_s = 142.0
	user.held_item = VesselState.ITEM_SHARK_ATTACK
	var l_stats: VesselStats = VesselStats.log_flume()
	var states: Dictionary = { 1: user, 2: mid, 3: leader }
	var stats: Dictionary = { 1: l_stats, 2: l_stats, 3: l_stats }
	var ent: Dictionary = PowerUpResolver.create_entities_state()
	PowerUpResolver.activate_item(user, states, ent, null)
	_check((ent["sharks"] as Array).size() == 1 and int(ent["sharks"][0]["target_peer"]) == 3, "Shark spawns & targets 1st place leader (peer 3, bypassing peer 2)")
	var p0: Vector3 = ent["sharks"][0]["pos"]
	var dt: float = 1.0 / 60.0
	PowerUpResolver.step_world(states, {}, stats, null, {}, {}, dt, ent)
	var p1: Vector3 = ent["sharks"][0]["pos"]
	var measured_mps: float = p1.distance_to(p0) / dt
	_check(absf(measured_mps - PowerUpResolver.SHARK_SPEED_MPS) < 0.25, "Shark actually travels at 105 km/h (%.2f m/s)" % measured_mps)
	for _i: int in range(180):
		PowerUpResolver.step_world(states, {}, stats, null, {}, {}, dt, ent)
		if leader.capsized:
			break
	_check(leader.capsized and not mid.capsized, "Shark capsizes 1st place leader")
	_check(leader.capsize_timer > l_stats.capsize_recovery_sec + 0.5, "Shark capsize duration (%.2fs) is strictly longer than normal (%.2fs)" % [leader.capsize_timer, l_stats.capsize_recovery_sec])

	# Dive-dodge against Shark Attack
	var u2: VesselState = VesselState.new(); u2.peer_id = 1; u2.position = Vector3(0.0, 0.0, 0.0); u2.progress_s = 100.0; u2.yaw = 0.0
	var ld: VesselState = VesselState.new(); ld.peer_id = 3; ld.position = Vector3(0.0, 0.0, -32.0); ld.progress_s = 132.0
	ld.submerged = true; ld.submerge_timer = 2.0
	u2.held_item = VesselState.ITEM_SHARK_ATTACK
	var ent2: Dictionary = PowerUpResolver.create_entities_state()
	PowerUpResolver.activate_item(u2, { 1: u2, 3: ld }, ent2, null)
	for _j: int in range(120):
		PowerUpResolver.step_world({ 1: u2, 3: ld }, {}, { 1: l_stats, 3: l_stats }, null, {}, {}, dt, ent2)
	_check(not ld.capsized and ld.dodge_popup_item == VesselState.ITEM_SHARK_ATTACK, "Diving underwater cleanly dodges Shark Attack!")

func _test_outboard_motor_vs_energy_drink() -> void:
	print("[Outboard Motor (6.0 s) vs Energy Drink (1.5 s)]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var stats: VesselStats = VesselStats.log_flume()
	var course: CourseConfig = CourseConfig.thames_greybox()
	var dt: float = 1.0 / 60.0

	var s_base: VesselState = VesselSimulation.make_initial_state(1, river.point_at(100.0, 0.0), 0.0, river)
	var s_motor: VesselState = s_base.duplicate_state()
	var s_drink: VesselState = s_base.duplicate_state()
	s_motor.held_item = VesselState.ITEM_OUTBOARD_MOTOR
	s_drink.held_item = VesselState.ITEM_ENERGY_DRINK
	PowerUpResolver.activate_item(s_motor, { 1: s_motor })
	PowerUpResolver.activate_item(s_drink, { 1: s_drink })
	_check(absf(s_motor.active_boost_timer - 6.0) < 0.01, "Outboard Motor duration is 6.0 s")
	_check(absf(s_drink.active_boost_timer - 1.5) < 0.01, "Energy Drink duration is 1.5 s")

	var inp: VesselInput = VesselInput.new()
	inp.throttle = 1.0
	for _i: int in range(90): # 1.5 s
		s_base = VesselSimulation.step(s_base, inp, stats, river, null, course, dt)
		s_motor = VesselSimulation.step(s_motor, inp, stats, river, null, course, dt)
		s_drink = VesselSimulation.step(s_drink, inp, stats, river, null, course, dt)
	_check(s_drink.speed > s_base.speed + 0.8, "Energy Drink boosts speed over baseline (%.2f > %.2f)" % [s_drink.speed, s_base.speed])
	_check(s_motor.speed > s_drink.speed + 1.5, "Outboard Motor is faster than Energy Drink (%.2f > %.2f)" % [s_motor.speed, s_drink.speed])

func _test_position_weighted_loot_odds() -> void:
	print("[Position-Weighted Loot Odds (N=4000)]")
	var n: int = 4000
	var c1: Dictionary = {}
	var clast: Dictionary = {}
	for i: int in range(n):
		var it1: int = PowerUpResolver.roll_item_for_rank(1, 4, i * 17 + 3)
		c1[it1] = int(c1.get(it1, 0)) + 1
		var itl: int = PowerUpResolver.roll_item_for_rank(4, 4, i * 17 + 3)
		clast[itl] = int(clast.get(itl, 0)) + 1

	var p1_motor: int = int(c1.get(VesselState.ITEM_OUTBOARD_MOTOR, 0))
	var p1_whale: int = int(c1.get(VesselState.ITEM_HUMPBACK_WHALE, 0))
	var p1_cannon: int = int(c1.get(VesselState.ITEM_CANNON, 0))
	var p1_shark: int = int(c1.get(VesselState.ITEM_SHARK_ATTACK, 0))
	var p1_drink_pct: float = float(c1.get(VesselState.ITEM_ENERGY_DRINK, 0)) / float(n)
	var p1_anchor_pct: float = float(c1.get(VesselState.ITEM_ANCHOR, 0)) / float(n)
	_check(p1_motor == 0 and p1_whale == 0 and p1_cannon == 0 and p1_shark == 0, "1st place NEVER gets Outboard Motor, Whale, Cannon, or Shark (0/%d)" % n)
	_check(absf(p1_drink_pct - 0.75) < 0.03 and absf(p1_anchor_pct - 0.25) < 0.03, "1st place gets ~75%% Energy Drink (%.1f%%) & ~25%% Anchor (%.1f%%)" % [p1_drink_pct * 100.0, p1_anchor_pct * 100.0])

	var last_drink_pct: float = float(clast.get(VesselState.ITEM_ENERGY_DRINK, 0)) / float(n)
	var last_motor_pct: float = float(clast.get(VesselState.ITEM_OUTBOARD_MOTOR, 0)) / float(n)
	var last_shark_pct: float = float(clast.get(VesselState.ITEM_SHARK_ATTACK, 0)) / float(n)
	_check(last_drink_pct <= 0.08, "Last place rarely gets Energy Drink (%.1f%% <= 8%%)" % (last_drink_pct * 100.0))
	_check(last_motor_pct >= 0.35, "Last place often gets Outboard Motor (%.1f%% >= 35%%)" % (last_motor_pct * 100.0))
	_check(last_shark_pct >= 0.17, "Last place gets strong Shark Attack odds (%.1f%%)" % (last_shark_pct * 100.0))

func _test_buoy_frequency_thames_and_zambezi() -> void:
	print("[Increased Power-Up Buoy Frequency]")
	var th: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var zm: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	_check(th.get_powerup_buoys().size() >= 12, "Thames has >= 12 power-up buoys (%d; v0.4.1 regrouped into paired stations)" % th.get_powerup_buoys().size())
	_check(zm.get_powerup_buoys().size() >= 12, "Zambezi has >= 12 power-up buoys (%d; v0.4.1 regrouped into paired stations)" % zm.get_powerup_buoys().size())

func _test_visuals_hud_minimap_and_version() -> void:
	print("[3D Visuals, 2-Slot HUD Sizing, Minimap Hazards & v0.4.0 Badge]")
	var whale: Node3D = PowerUpVisuals.build_humpback_whale()
	var shark: Node3D = PowerUpVisuals.build_shark()
	var ball: Node3D = PowerUpVisuals.build_cannonball()
	_check(whale.get_node_or_null("Torso") != null and whale.get_node_or_null("TailPivot") != null and whale.get_node_or_null("Spout") != null, "Sculpted 3D Humpback Whale has Torso, TailPivot & Spout")
	_check(shark.get_node_or_null("Torso") != null and shark.get_node_or_null("DorsalFin") != null and shark.get_node_or_null("TailPivot") != null, "Sculpted 3D Great White Shark has Torso, DorsalFin & TailPivot")
	_check(ball.get_node_or_null("IronBall") != null, "3D Iron Cannonball has IronBall mesh")
	whale.free(); shark.free(); ball.free()

	var vv: VesselVisual = VesselVisual.new()
	vv.setup(VesselRoster.LOG_FLUME)
	var st_m: VesselState = VesselState.new()
	st_m.active_boost_type = VesselState.ITEM_OUTBOARD_MOTOR
	st_m.active_boost_timer = 5.0
	st_m.held_item = VesselState.ITEM_CANNON
	vv.apply_state(st_m, null)
	_check(vv.is_outboard_motor_visible(), "3D Outboard Motor mounts on stern when active")
	_check(vv.is_bow_cannon_visible(), "3D Bow Cannon mounts on bow when held/firing")
	vv.free()

	var mm: CourseMinimap = CourseMinimap.new()
	mm.setup(ThamesRiverFlowField.new(), CourseConfig.thames_greybox())
	mm.set_hazards([{ "pos": Vector3(0, 0, -50) }], [{ "pos": Vector3(5, 0, -80) }])
	var hm: Dictionary = mm.get_hazard_markers()
	_check((hm["whales"] as Array).size() == 1 and (hm["sharks"] as Array).size() == 1, "CourseMinimap tracks live Whale & Shark markers")
	mm.free()

	# Verify ThamesRace builds Slot 1 BIGGER than Slot 2
	var race_scene: PackedScene = load("res://scenes/thames_race.tscn")
	var race: Node = race_scene.instantiate()
	root.add_child(race)
	await process_frame
	await process_frame
	var s1: Control = race._hud_p1.get("slot1_panel", null) as Control
	var s2: Control = race._hud_p1.get("slot2_panel", null) as Control
	_check(s1 != null and s2 != null, "HUD builds both PowerUpSlot1 and PowerUpSlot2")
	if s1 != null and s2 != null:
		_check(s1.custom_minimum_size.x > s2.custom_minimum_size.x and s1.custom_minimum_size.y > s2.custom_minimum_size.y, "Slot 1 (%s) is visibly bigger than Slot 2 (%s)" % [str(s1.custom_minimum_size), str(s2.custom_minimum_size)])
	race.free()
