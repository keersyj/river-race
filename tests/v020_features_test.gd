## Headless test suite for Keersy River Race v0.2.0 features.
## Run with: godot --headless --path . -s tests/v020_features_test.gd
extends SceneTree

const DT: float = GameConfig.TICK_DT

var _passed: int = 0
var _failed: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		print("  FAIL  %s" % msg)

func _initialize() -> void:
	print("=== Keersy River Race v0.2.0 Features Test Suite ===")
	_test_paddling_and_visuals()
	_test_stamina_exhaustion_bar()
	_test_jump_ramps_and_tricks()
	_test_stronger_currents()
	_test_powerups_hook_anchor_and_stat_boosts()
	_test_river_mines()
	_test_stochastic_collisions_and_impact_angle()
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_paddling_and_visuals() -> void:
	print("[Feature 1: Paddling State & All 3 Vessel Visuals]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var pos: Vector3 = river.point_at(20.0, 0.0)
	var t: Vector3 = river.tangent_at_s(20.0)
	var yaw: float = atan2(-t.x, -t.z)
	var s: VesselState = VesselSimulation.make_initial_state(1, pos, yaw, river)

	# Coasting -> not paddling
	var s_coast: VesselState = VesselSimulation.step(s, VesselInput.create(1, 0.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(not s_coast.is_paddling, "coasting sets is_paddling = false")

	# Accelerating -> paddling
	var s_pad: VesselState = VesselSimulation.step(s, VesselInput.create(1, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(s_pad.is_paddling, "accelerating sets is_paddling = true")

	# Capsized -> not paddling
	var s_cap: VesselState = s_pad.duplicate_state()
	s_cap.capsized = true
	s_cap.capsize_timer = 2.0
	var s_cap2: VesselState = VesselSimulation.step(s_cap, VesselInput.create(2, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(not s_cap2.is_paddling, "capsized vessel does not paddle")

	# Clearing hook -> not paddling
	var s_clr: VesselState = s_pad.duplicate_state()
	s_clr.anchored = true
	s_clr.anchor_timer = 10.0
	var s_clr2: VesselState = VesselSimulation.step(s_clr, VesselInput.create(3, 0.0, 0.0, 0.0, false, false, false, false, true), stats, river, null, course, DT)
	_check(not s_clr2.is_paddling, "clearing anchor does not paddle")

	# All 3 visuals build cleanly with paddle/oar nodes
	for vid: String in VesselRoster.STARTER_IDS:
		var vis: VesselVisual = VesselVisual.new()
		vis.setup(vid)
		vis.apply_state(s_pad, river)
		var has_paddle: bool = vis.find_child("CanoePaddle", true, false) != null 			or vis.find_child("KayakPaddle", true, false) != null 			or vis.find_child("DuckOarL", true, false) != null
		_check(has_paddle, "%s visual has animated paddle/oar rig" % vid)
		vis.free()

func _test_stamina_exhaustion_bar() -> void:
	print("[Feature 2: Exhaustion / Stamina Boost Bar]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var s: VesselState = VesselSimulation.make_initial_state(1, river.point_at(20.0, 0.0), 0.0, river)
	_check(is_equal_approx(s.stamina, 100.0) and not s.exhausted, "starts at 100% stamina, not exhausted")

	# v0.5.0: Full effort (1.0) drains Energy to 0 in 4.0 s (240 ticks) and triggers exhausted 1/3 cap.
	for tick: int in range(241):
		s = VesselSimulation.step(s, VesselInput.create(tick, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(s.exhausted and s.stamina < 25.0, "full effort depletes energy in 4 s and triggers exhausted 1/3 cap")

	# While exhausted, effort is capped at 1/3 so energy recovers at +25/s (+12.5 in 0.5 s) while still capped < 25%
	var st_before: float = s.stamina
	for tick: int in range(30):
		s = VesselSimulation.step(s, VesselInput.create(241 + tick, 1.0, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(s.stamina > st_before + 10.0 and s.exhausted, "exhausted cap recovers energy while holding full effort")

	# v0.5.1: refilling past 25% does NOT clear the lockout; it lasts until energy is back to 100%.
	for tick: int in range(45):
		s = VesselSimulation.step(s, VesselInput.create(271 + tick, 0.33, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(s.exhausted and s.stamina >= 25.0 and s.stamina < 99.9, "exhausted stays capped past 25%% (%.1f)" % s.stamina)
	for tick: int in range(240):
		s = VesselSimulation.step(s, VesselInput.create(316 + tick, 0.33, 0.0, 0.0, false), stats, river, null, course, DT)
	_check(not s.exhausted and s.stamina >= 99.9, "exhausted clears once energy is back to 100%% (%.1f)" % s.stamina)

func _test_jump_ramps_and_tricks() -> void:
	print("[Feature 3: Jump Ramps, Mid-Air Tricks & Skew Landing Capsize]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var ramps: Array[Dictionary] = river.get_jump_ramps()
	_check(ramps.size() >= 6, "Thames has >= 6 deterministic jump ramps (%d)" % ramps.size())

	# Test A: Ramp launch + completed Barrel Roll + clean landing -> boost & stamina refill!
	var r0: Dictionary = ramps[0]
	var stats_duck: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var s: VesselState = VesselSimulation.make_initial_state(1, r0["pos"], float(r0["yaw"]), river)
	s.velocity = VesselSimulation.forward_of(s.yaw) * 12.0
	s.stamina = 40.0
	var max_air_time: float = 0.0
	var triggered_trick: bool = false
	var landed_clean: bool = false
	for tick: int in range(140):
		var lean_cmd: float = 1.0 if (s.air_height > 0.25 and s.trick_type == VesselState.TRICK_NONE and s.trick_count == 0) else 0.0
		var prev_air: float = s.air_time
		s = VesselSimulation.step(s, VesselInput.create(tick, 0.33, 0.0, lean_cmd, false), stats_duck, river, null, course, DT)
		max_air_time = maxf(max_air_time, s.air_time)
		if s.trick_type == VesselState.TRICK_BARREL_ROLL:
			triggered_trick = true
		if prev_air > 0.5 and s.air_height == 0.0:
			landed_clean = s.last_landing_result == VesselState.LANDING_CLEAN
			break
	_check(max_air_time >= 1.0, "jump ramp gives big airtime (%.2f s)" % max_air_time)
	_check(triggered_trick, "Q/E triggers Barrel Roll mid-air")
	_check(landed_clean and s.landing_boost_timer > 1.0 and s.stamina > 60.0, "clean trick landing awards boost (%.2fs) & stamina refill (%.1f)" % [s.landing_boost_timer, s.stamina])

	# Test B: Skew / incomplete trick landing on Kayak -> heavy roll / capsize!
	var stats_kayak: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var sk: VesselState = VesselSimulation.make_initial_state(2, r0["pos"], float(r0["yaw"]), river)
	sk.velocity = VesselSimulation.forward_of(sk.yaw) * 12.0
	# Launch off ramp, then trigger a late Backflip right before landing so it lands mid-trick!
	var skew_or_capsize: bool = false
	for tick: int in range(150):
		var hop_late: bool = (sk.air_time > 0.75 and sk.air_vel_y < -2.0 and sk.trick_type == VesselState.TRICK_NONE)
		sk = VesselSimulation.step(sk, VesselInput.create(tick, 1.0, 0.0, 0.0, false, false, false, false, false, false, hop_late), stats_kayak, river, null, course, DT)
		if sk.capsized or sk.last_landing_result == VesselState.LANDING_SKEW:
			skew_or_capsize = true
			if sk.capsized:
				break
	_check(skew_or_capsize, "incomplete mid-air trick triggers skew landing / capsize risk (capsized=%s)" % str(sk.capsized))

func _test_stronger_currents() -> void:
	print("[Feature 4: Stronger Thames Currents & Fast Chutes]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var base: float = ThamesRiverFlowField.BASE_FLOW
	var max_outer: float = 0.0
	var min_inner: float = INF
	for i: int in range(0, river.get_point_count(), 6):
		var s: float = river.get_point_s(i)
		var curv: float = river.get_point_curvature(i)
		if absf(curv) > 0.0055:
			var outer_lat: float = 0.85 * signf(curv)
			var so: float = river.sample_at(river.point_at(s, outer_lat)).flow_velocity.length()
			var si: float = river.sample_at(river.point_at(s, -outer_lat)).flow_velocity.length()
			max_outer = maxf(max_outer, so / base)
			min_inner = minf(min_inner, si / base)
	_check(max_outer >= 1.70, "outer bend reaches >= 1.70x base flow (%.2fx, %.1f m/s)" % [max_outer, max_outer * base])
	_check(min_inner <= 0.45, "inner eddy drops <= 0.45x base flow (%.2fx, %.1f m/s)" % [min_inner, min_inner * base])
	var chute_spd: float = river.sample_at(river.point_at(90.0, 0.0)).flow_velocity.length()
	_check(chute_spd > base * 1.35, "straightaway fast-current chute boosts flow (%.2fx base)" % (chute_spd / base))

func _test_powerups_hook_anchor_and_stat_boosts() -> void:
	print("[Feature 5: Power-Up Buoys, Hook, Anchor & Stat Boosts]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var duck: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var log_s: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)

	# 5A. Buoy pickup
	var buoys: Array[Dictionary] = river.get_powerup_buoys()
	_check(buoys.size() >= 10, "Thames has >= 10 floating power-up buoys (%d)" % buoys.size())
	var b0: Dictionary = buoys[0]
	var s1: VesselState = VesselSimulation.make_initial_state(1, b0["pos"], 0.0, river)
	var st_dict: Dictionary = {1: s1}
	var sm_dict: Dictionary = {1: duck}
	var b_cd: Dictionary = {}
	var m_cd: Dictionary = {}
	PowerUpResolver.step_world(st_dict, {1: VesselInput.new()}, sm_dict, river, b_cd, m_cd, DT)
	_check(s1.held_item != VesselState.ITEM_NONE and VesselState.V040_ITEMS.has(s1.held_item) and b_cd.has(0), "running through buoy grants power-up & starts respawn cooldown")

	# 5B. Hook attach, pull, paddling blocks clear, stopping + holding Clear for 2.5s removes it!
	var a: VesselState = VesselSimulation.make_initial_state(1, river.point_at(40.0, 0.0), 0.0, river)
	var b: VesselState = VesselSimulation.make_initial_state(2, river.point_at(62.0, 0.0), 0.0, river)
	a.held_item = VesselState.ITEM_HOOK
	var pair: Dictionary = {1: a, 2: b}
	var sm2: Dictionary = {1: duck, 2: duck}
	var used_hook: bool = PowerUpResolver.activate_item(a, pair)
	_check(used_hook and a.hook_target_peer == 2 and b.hooked_by_peer == 1, "Hook latches onto rival ahead")
	var v_before: float = a.velocity.length()
	PowerUpResolver.step_world(pair, {}, sm2, river, {}, {}, DT * 10.0)
	_check(a.velocity.length() > v_before + 0.5, "Hook pulls user toward hooked target")

	# Target keeps paddling while holding Clear -> must NOT clear!
	for tick: int in range(180): # 3.0 seconds
		b = VesselSimulation.step(b, VesselInput.create(tick, 1.0, 0.0, 0.0, false, false, false, false, true), duck, river, null, course, DT)
	_check(b.hooked_by_peer == 1, "Hook does NOT clear while target keeps paddling")

	# Target stops paddling (throttle = 0) and holds Clear for 2.6 s -> clears!
	for tick: int in range(156): # 2.6 seconds
		b = VesselSimulation.step(b, VesselInput.create(200 + tick, 0.0, 0.0, 0.0, false, false, false, false, true), duck, river, null, course, DT)
	_check(b.hooked_by_peer == 0, "Hook clears after stopping paddling & holding Clear for 2.5 s")

	# 5C. Anchor slows rival and clears ONLY when stopping paddling & holding Clear for 2.5 s
	var normal_b: VesselState = VesselSimulation.make_initial_state(3, river.point_at(30.0, 0.0), 0.0, river)
	var anch_b: VesselState = normal_b.duplicate_state()
	anch_b.peer_id = 4
	anch_b.anchored = true
	anch_b.anchor_timer = 15.0
	for tick: int in range(180):
		normal_b = VesselSimulation.step(normal_b, VesselInput.create(tick, 1.0, 0.0, 0.0, false), duck, river, null, course, DT)
		anch_b = VesselSimulation.step(anch_b, VesselInput.create(tick, 1.0, 0.0, 0.0, false, false, false, false, true), duck, river, null, course, DT)
	_check(anch_b.speed < normal_b.speed * 0.80, "Anchor heavily drags down vessel speed (%.1f vs %.1f m/s)" % [anch_b.speed, normal_b.speed])
	_check(anch_b.anchored, "Anchor does NOT clear while still paddling")
	for tick: int in range(156):
		anch_b = VesselSimulation.step(anch_b, VesselInput.create(120 + tick, 0.0, 0.0, 0.0, false, false, false, false, true), duck, river, null, course, DT)
	_check(not anch_b.anchored, "Anchor clears after stopping paddling & holding Clear for 2.5 s")

	# 5D. Speed, Manoeuvrability, and Mass stat boosts
	var spd_n: VesselState = VesselSimulation.make_initial_state(5, river.point_at(30.0, 0.0), 0.0, river)
	var spd_b: VesselState = spd_n.duplicate_state()
	spd_b.active_boost_type = VesselState.ITEM_BOOST_SPEED
	spd_b.active_boost_timer = 5.0
	for tick: int in range(90):
		spd_n = VesselSimulation.step(spd_n, VesselInput.create(tick, 1.0, 0.0, 0.0, false), duck, river, null, course, DT)
		spd_b = VesselSimulation.step(spd_b, VesselInput.create(tick, 1.0, 0.0, 0.0, false), duck, river, null, course, DT)
	_check(spd_b.speed > spd_n.speed + 2.0, "Speed Surge measurably increases speed (%.1f vs %.1f m/s)" % [spd_b.speed, spd_n.speed])

	var turn_n: VesselState = VesselSimulation.make_initial_state(6, river.point_at(30.0, 0.0), 0.0, river)
	var turn_b: VesselState = turn_n.duplicate_state()
	turn_b.active_boost_type = VesselState.ITEM_BOOST_MANOEUVRE
	turn_b.active_boost_timer = 6.0
	for tick: int in range(30):
		turn_n = VesselSimulation.step(turn_n, VesselInput.create(tick, 1.0, 1.0, 0.0, false), log_s, river, null, course, DT)
		turn_b = VesselSimulation.step(turn_b, VesselInput.create(tick, 1.0, 1.0, 0.0, false), log_s, river, null, course, DT)
	_check(absf(turn_b.yaw_rate) > absf(turn_n.yaw_rate) * 1.25, "Turbo Carve measurably increases turn rate (%.2f vs %.2f rad/s)" % [absf(turn_b.yaw_rate), absf(turn_n.yaw_rate)])

	var ram_a: VesselState = VesselSimulation.make_initial_state(7, Vector3.ZERO, 0.0, null)
	ram_a.velocity = Vector3(8.0, 0.0, 0.0)
	var ram_b: VesselState = VesselSimulation.make_initial_state(8, Vector3(2.2, 0.0, 0.0), 0.0, null)
	var ev_norm: Array[BumpEvent] = BumpResolver.resolve(ram_a, duck, ram_b, duck, 42)
	var ram_a_heavy: VesselState = ram_a.duplicate_state()
	ram_a_heavy.active_boost_type = VesselState.ITEM_BOOST_MASS
	ram_a_heavy.active_boost_timer = 6.0
	var ev_heavy: Array[BumpEvent] = BumpResolver.resolve(ram_a_heavy, duck, ram_b, duck, 42)
	_check(ev_heavy[1].impulse.length() > ev_norm[1].impulse.length() * 1.3, "Heavy Ram mass boost increases rival knockback (%.2f vs %.2f m/s)" % [ev_heavy[1].impulse.length(), ev_norm[1].impulse.length()])

func _test_river_mines() -> void:
	print("[Feature 6: Floating River Mines]")
	var river: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var course: CourseConfig = river.make_course_config()
	var mines: Array[Dictionary] = river.get_river_mines()
	_check(mines.size() >= 8, "Thames has >= 8 deterministic floating river mines (%d)" % mines.size())

	var m0: Dictionary = mines[0]
	var kayak: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var sk: VesselState = VesselSimulation.make_initial_state(1, m0["pos"] + Vector3(0.4, 0.0, 0.0), 0.0, river)
	sk.velocity = Vector3(0.0, 0.0, -10.0)
	var hit_mine: bool = false
	var capsized_from_mine: bool = false
	for tick: int in range(20):
		sk = VesselSimulation.step(sk, VesselInput.create(tick, 1.0, 0.0, 0.0, false), kayak, river, null, course, DT)
		if sk.mine_hit_timer > 0.0:
			hit_mine = true
		if sk.capsized:
			capsized_from_mine = true
			break
	_check(hit_mine and capsized_from_mine, "Kayak hitting floating river mine suffers blast & capsize")

	# Heavy Ram mass boost shrugs off the mine without capsizing!
	var log_s: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var sh: VesselState = VesselSimulation.make_initial_state(2, m0["pos"] + Vector3(0.4, 0.0, 0.0), 0.0, river)
	sh.velocity = Vector3(0.0, 0.0, -10.0)
	sh.active_boost_type = VesselState.ITEM_BOOST_MASS
	sh.active_boost_timer = 6.0
	for tick: int in range(20):
		sh = VesselSimulation.step(sh, VesselInput.create(tick, 1.0, 0.0, 0.0, false), log_s, river, null, course, DT)
	_check(sh.mine_hit_timer > 0.0 and not sh.capsized, "Heavy Ram mass-boosted Log Flume shrugs off mine without capsizing")

func _test_stochastic_collisions_and_impact_angle() -> void:
	print("[Feature 7: Stochastic Collisions & Impact Angle Probability]")
	var kayak: VesselStats = VesselRoster.get_stats(VesselRoster.KAYAK)
	var log_s: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)

	# 7A. 100 simulated Kayak vs Log Flume collisions across 100 ticks
	var log_wins: int = 0
	var kayak_upsets: int = 0
	var log_big_roll_from_kayak: int = 0
	for t: int in range(1, 101):
		var a: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, -PI * 0.5, null) # Kayak facing +X
		a.velocity = Vector3(9.5, 0.0, 0.0)
		var b: VesselState = VesselSimulation.make_initial_state(2, Vector3(2.2, 0.0, 0.0), 0.0, null) # Log Flume facing -Z (broadside!)
		b.velocity = Vector3(0.0, 0.0, -4.0)
		var evs: Array[BumpEvent] = BumpResolver.resolve(a, kayak, b, log_s, t)
		if evs[1].won_collision:
			log_wins += 1
		else:
			kayak_upsets += 1
			if absf(evs[1].roll_nudge) > 3.5:
				log_big_roll_from_kayak += 1
	_check(log_wins > kayak_upsets, "Log Flume wins majority of Kayak-vs-Log collisions (%d vs %d)" % [log_wins, kayak_upsets])
	_check(kayak_upsets >= 10 and log_big_roll_from_kayak >= 10, "Kayak STILL achieves real upsets with heavy roll on Log Flume (%d upsets, %d heavy roll)" % [kayak_upsets, log_big_roll_from_kayak])

	# 7B. 100 Broadside T-bone hits vs 100 Rear-end shunts with identical boats & closing speed!
	var duck: VesselStats = VesselRoster.get_stats(VesselRoster.RUBBER_DUCK)
	var broadside_capsizes: int = 0
	var rear_capsizes: int = 0
	for t: int in range(1, 101):
		# Broadside T-bone: A moves +X bow-first into B's side (B facing -Z)
		var ba: VesselState = VesselSimulation.make_initial_state(1, Vector3.ZERO, -PI * 0.5, null)
		ba.velocity = Vector3(11.0, 0.0, 0.0)
		var bb: VesselState = VesselSimulation.make_initial_state(2, Vector3(2.0, 0.0, 0.0), 0.0, null)
		bb.velocity = Vector3(0.0, 0.0, -3.0)
		var bev: Array[BumpEvent] = BumpResolver.resolve(ba, duck, bb, duck, t)
		BumpResolver.apply(bb, bev[1])
		# Step 10 ticks to see if roll crosses capsize threshold
		for k: int in range(30):
			bb = VesselSimulation.step(bb, VesselInput.create(k, 0.0, 0.0, 0.0, false), duck, null, null, null, DT)
			if bb.capsized:
				broadside_capsizes += 1
				break

		# Rear-end shunt: A moves -Z bow-first into B's stern (both facing -Z)
		var ra: VesselState = VesselSimulation.make_initial_state(1, Vector3(0.0, 0.0, 2.0), 0.0, null)
		ra.velocity = Vector3(0.0, 0.0, -14.0)
		var rb: VesselState = VesselSimulation.make_initial_state(2, Vector3.ZERO, 0.0, null)
		rb.velocity = Vector3(0.0, 0.0, -3.0)
		var rev: Array[BumpEvent] = BumpResolver.resolve(ra, duck, rb, duck, t)
		BumpResolver.apply(rb, rev[1])
		for k2: int in range(30):
			rb = VesselSimulation.step(rb, VesselInput.create(k2, 0.0, 0.0, 0.0, false), duck, null, null, null, DT)
			if rb.capsized:
				rear_capsizes += 1
				break

	_check(broadside_capsizes > rear_capsizes, "Broadside T-bone capsizes significantly more often than rear-end shunt (%d vs %d / 100)" % [broadside_capsizes, rear_capsizes])
