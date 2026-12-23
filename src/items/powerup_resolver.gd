## Deterministic multi-vessel power-up resolver for Keersy River Race v0.4.0 (src/items/).
## Handles:
##   - 2-slot strict FIFO power-up queue (Slot 1 primary -> used first; Slot 2 shifts into Slot 1).
##   - Position-weighted Mario Kart-style loot odds on buoy pickup:
##       * 1st place (Leader): NEVER gets Outboard Motor, Humpback Whale, Cannon, or Shark Attack!
##         75% Energy Drink, 25% Anchor.
##       * Last place: rarely Energy Drink (5%), often Outboard Motor (40%), plus strong Shark/Whale/Cannon.
##       * Middle positions: smoothly interpolated rubber-banding.
##   - All 6 v0.4.0 Power-Ups:
##       1. Anchor: drags the closest rival (minimum horizontal distance), dive-dodgeable.
##       2. Cannon: fires 5 iron cannonballs straight ahead, 1.0 s apart; capsizes rivals on hit.
##       3. Humpback Whale: spawns beside user, charges at 80 km/h (22.22 m/s) at rival directly ahead;
##          shown on minimap; capsizes on hit; cleanly dodged if target dives underwater.
##       4. Shark Attack: spawns beside user, charges at 105 km/h (29.17 m/s) at the 1st-place leader;
##          shown on minimap; cleanly dodged if leader dives underwater; on hit capsizes for longer
##          than normal capsize time (1.4x recovery duration).
##       5. Outboard Motor: mounts stern motor & strongly boosts speed for 6.0 seconds.
##       6. Energy Drink: quick speed burst for 1.5 seconds (Outboard Motor, but shorter & smaller).
class_name PowerUpResolver
extends RefCounted

const BUOY_RESPAWN_SEC: float = 3.8
const MINE_RESPAWN_SEC: float = 4.0

# --- Anchor & Legacy Hook ---
const HOOK_RANGE_M: float = 48.0
const HOOK_DURATION_SEC: float = 15.0
const HOOK_PULL_ACCEL: float = 9.5
const HOOK_TARGET_DRAG_ACCEL: float = 2.4
const ANCHOR_DURATION_SEC: float = 15.0

# --- Legacy Boosts & Water Cannon ---
const SPEED_BOOST_SEC: float = 5.0
const MANOEUVRE_BOOST_SEC: float = 6.0
const MASS_BOOST_SEC: float = 6.0
const WATER_CANNON_RANGE_M: float = 36.0
const WATER_CANNON_FIRE_SEC: float = 0.85
const WATER_BLIND_SEC: float = 3.5

# --- v0.4.0 Power-Up Constants ---
const OUTBOARD_MOTOR_SEC: float = 6.0
const ENERGY_DRINK_SEC: float = 1.5

const CANNON_TOTAL_SHOTS: int = 5
const CANNON_SHOT_GAP_SEC: float = 1.0
const CANNONBALL_SPEED_MPS: float = 44.0
const CANNONBALL_HIT_RADIUS_M: float = 1.05
const CANNONBALL_MAX_AGE_SEC: float = 2.4

const WHALE_SPEED_KMH: float = 80.0
const WHALE_SPEED_MPS: float = WHALE_SPEED_KMH / 3.6    # 22.2222... m/s
const WHALE_HIT_RADIUS_M: float = 2.6
const WHALE_MAX_AGE_SEC: float = 20.0

const SHARK_SPEED_KMH: float = 105.0
const SHARK_SPEED_MPS: float = SHARK_SPEED_KMH / 3.6    # 29.1667... m/s
const SHARK_HIT_RADIUS_M: float = 2.2
const SHARK_MAX_AGE_SEC: float = 22.0
const SHARK_CAPSIZE_MULT: float = 1.40

# --- Underwater Dive Dodge constants ---
const DIVE_DODGE_BASE_CHANCE: float = 0.85
const DIVE_DODGE_DEEP_HEIGHT_M: float = 4.0
const DIVE_DODGE_DEEP_TIMER_SEC: float = 1.7
const DIVE_DODGE_REACTIVE_WINDOW_SEC: float = 0.25
const DODGE_POPUP_DURATION_SEC: float = 2.4

## Creates an empty deterministic world-entities dictionary for active cannonballs, whales, sharks & events.
static func create_entities_state() -> Dictionary:
	return {
		"cannonballs": [],
		"whales": [],
		"sharks": [],
		"next_id": 1,
		"events": [],
	}

static func _ensure_entities(ent: Dictionary) -> void:
	if not ent.has("cannonballs"):
		ent["cannonballs"] = []
	if not ent.has("whales"):
		ent["whales"] = []
	if not ent.has("sharks"):
		ent["sharks"] = []
	if not ent.has("next_id"):
		ent["next_id"] = 1
	if not ent.has("events"):
		ent["events"] = []

static func _alloc_id(ent: Dictionary) -> int:
	var nid: int = int(ent.get("next_id", 1))
	ent["next_id"] = nid + 1
	return nid

static func _push_event(ent: Dictionary, kind: String, peer_id: int, target_peer: int = 0, pos: Vector3 = Vector3.ZERO) -> void:
	if ent.is_empty():
		return
	var evs: Array = ent["events"]
	evs.append({ "kind": kind, "peer_id": peer_id, "target_peer": target_peer, "pos": pos })

## Returns 1-based race rank for peer_id among states (1 = leader / highest progress_s).
static func race_rank_of(peer_id: int, states: Dictionary) -> int:
	if not states.has(peer_id):
		return 1
	var me: VesselState = states[peer_id]
	var rank: int = 1
	for id: Variant in states.keys():
		var oid: int = int(id)
		if oid == peer_id:
			continue
		var other: VesselState = states[oid]
		if other.progress_s > me.progress_s + 0.001 or (absf(other.progress_s - me.progress_s) <= 0.001 and oid < peer_id):
			rank += 1
	return rank

## Deterministic position-weighted loot table (v0.4.0):
##   - 1st place (rank == 1): 75% Energy Drink, 25% Anchor; 0% Motor/Whale/Cannon/Shark.
##   - Last place (rank >= total_racers, total >= 2): 5% Energy Drink, 40% Outboard Motor,
##     22% Shark Attack, 15% Humpback Whale, 12% Cannon, 6% Anchor.
##   - Middle positions: smoothly interpolated from 2nd place toward last place.
static func weights_for_rank(rank: int, total_racers: int) -> Dictionary:
	if rank <= 1:
		return {
			VesselState.ITEM_ENERGY_DRINK: 0.75,
			VesselState.ITEM_ANCHOR: 0.25,
			VesselState.ITEM_CANNON: 0.0,
			VesselState.ITEM_HUMPBACK_WHALE: 0.0,
			VesselState.ITEM_SHARK_ATTACK: 0.0,
			VesselState.ITEM_OUTBOARD_MOTOR: 0.0,
		}
	var w_last: Dictionary = {
		VesselState.ITEM_ENERGY_DRINK: 0.05,
		VesselState.ITEM_ANCHOR: 0.06,
		VesselState.ITEM_CANNON: 0.12,
		VesselState.ITEM_HUMPBACK_WHALE: 0.15,
		VesselState.ITEM_SHARK_ATTACK: 0.22,
		VesselState.ITEM_OUTBOARD_MOTOR: 0.40,
	}
	if total_racers <= 2 or rank >= total_racers:
		return w_last
	var w_second: Dictionary = {
		VesselState.ITEM_ENERGY_DRINK: 0.28,
		VesselState.ITEM_ANCHOR: 0.20,
		VesselState.ITEM_CANNON: 0.16,
		VesselState.ITEM_HUMPBACK_WHALE: 0.20,
		VesselState.ITEM_SHARK_ATTACK: 0.06,
		VesselState.ITEM_OUTBOARD_MOTOR: 0.10,
	}
	var t: float = clampf(float(rank - 2) / maxf(float(total_racers - 2), 1.0), 0.0, 1.0)
	var out: Dictionary = {}
	for item_id: int in VesselState.V040_ITEMS:
		out[item_id] = lerpf(float(w_second[item_id]), float(w_last[item_id]), t)
	return out

## Deterministic item roll from race rank, total racers, and an integer seed.
static func roll_item_for_rank(rank: int, total_racers: int, seed_val: int) -> int:
	var w: Dictionary = weights_for_rank(rank, total_racers)
	# Deterministic hash mix (SplitMix-style 31-bit positive integer)
	var x: int = (seed_val * 1103515245 + 12345) & 0x7FFFFFFF
	x = ((x >> 13) ^ x) & 0x7FFFFFFF
	x = (x * 1664525 + 1013904223) & 0x7FFFFFFF
	var u: float = float(x % 10000) / 10000.0
	var acc: float = 0.0
	var fallback: int = VesselState.ITEM_ENERGY_DRINK
	for item_id: int in VesselState.V040_ITEMS:
		var wi: float = float(w.get(item_id, 0.0))
		if wi <= 0.0:
			continue
		fallback = item_id
		acc += wi
		if u < acc:
			return item_id
	return fallback

## Deterministic dive-dodge probability check (100% on deep waterfall dives, 85% on standard dives).
static func dive_dodge_probability(target: VesselState) -> float:
	if target == null or not target.submerged:
		return 0.0
	if target.peak_air_height >= DIVE_DODGE_DEEP_HEIGHT_M or target.submerge_timer >= DIVE_DODGE_DEEP_TIMER_SEC:
		return 1.0
	return DIVE_DODGE_BASE_CHANCE

static func _roll_dive_dodge(attacker_tick: int, attacker_peer: int, target: VesselState, item_id: int) -> bool:
	var prob: float = dive_dodge_probability(target)
	if prob <= 0.0:
		return false
	if prob >= 0.999:
		return true
	var seed_val: int = abs((attacker_tick * 1103515245 + attacker_peer * 12345 + target.peer_id * 67891 + item_id * 9973) & 0x7FFFFFFF)
	var roll: float = float(seed_val % 1000) / 1000.0
	return roll < prob

## Applies a capsize to target, respecting normal vs Shark-extended capsize duration.
static func _apply_capsize(target: VesselState, target_stats: VesselStats, duration_mult: float, impact_dir: Vector3) -> void:
	if target == null or target.finished or target.capsized:
		return
	var base_sec: float = target_stats.capsize_recovery_sec if target_stats != null else 2.5
	target.capsized = true
	target.capsize_timer = base_sec * duration_mult
	var right_v: Vector3 = VesselSimulation.right_of(target.yaw)
	var side: float = 1.0 if impact_dir.dot(right_v) >= 0.0 else -1.0
	target.roll = side * PI * 0.55
	target.roll_rate = 0.0
	target.velocity *= 0.45
	target.velocity.y = 0.0
	target.air_height = 0.0
	target.air_time = 0.0
	target.submerged = false
	target.submerge_timer = 0.0

static func _water_y_at(river: RiverFlowField, pos: Vector3, tick: int) -> float:
	if river == null:
		return pos.y
	var rs: RiverSample = river.sample_at_tick(pos, tick)
	return rs.water_height if rs != null else pos.y

## Steps buoy pickups, 2-slot activations, 5-shot Cannon salvos, Whale & Shark homing,
## reactive dive-dodges, legacy Hook physics, and respawn timers deterministically.
static func step_world(
	states: Dictionary,
	inputs: Dictionary,
	stats_map: Dictionary,
	river: RiverFlowField,
	buoy_cooldowns: Dictionary,
	mine_cooldowns: Dictionary,
	dt: float,
	active_entities: Dictionary = {}
) -> void:
	var has_ent: bool = not active_entities.is_empty()
	if has_ent:
		_ensure_entities(active_entities)
		(active_entities["events"] as Array).clear()

	# 1. Tick down buoy & mine visual respawn cooldowns
	for k: Variant in buoy_cooldowns.keys():
		var v: float = float(buoy_cooldowns[k]) - dt
		if v <= 0.0:
			buoy_cooldowns.erase(k)
		else:
			buoy_cooldowns[k] = v
	for mk: Variant in mine_cooldowns.keys():
		var mv: float = float(mine_cooldowns[mk]) - dt
		if mv <= 0.0:
			mine_cooldowns.erase(mk)
		else:
			mine_cooldowns[mk] = mv

	var ids: Array = states.keys()
	ids.sort()
	var total_racers: int = ids.size()

	# 2. Buoy pickups (fills Slot 1 if empty, else Slot 2; rolls position-weighted v0.4.0 power-up!)
	if river != null and river.has_method(&"get_powerup_buoys"):
		var buoys: Array = river.call(&"get_powerup_buoys")
		# v0.4.1 side-by-side pairs: each racer collects at most ONE buoy per tick — the closest one in
		# reach — so driving between a pair never double-triggers both buoys.
		for id: int in ids:
			var st: VesselState = states[id]
			if st.capsized or st.finished or not st.has_free_item_slot():
				continue
			var v_stats: VesselStats = stats_map.get(id, VesselStats.log_flume())
			var best: Dictionary = {}
			var best_d: float = INF
			for buoy: Dictionary in buoys:
				var b_idx: int = int(buoy["index"])
				if buoy_cooldowns.has(b_idx):
					continue
				var b_pos: Vector3 = buoy["pos"]
				var dd: Vector3 = st.position - b_pos
				dd.y = 0.0
				var dl: float = dd.length()
				if dl <= float(buoy["radius"]) + v_stats.collision_radius and dl < best_d:
					best_d = dl
					best = buoy
			if best.is_empty():
				continue
			var idx: int = int(best["index"])
			var bp: Vector3 = best["pos"]
			var rank: int = race_rank_of(id, states)
			var seed_val: int = st.tick * 7919 + id * 3571 + idx * 1009 + (1 if st.held_item != VesselState.ITEM_NONE else 0) * 541
			var rolled: int = roll_item_for_rank(rank, total_racers, seed_val)
			if st.enqueue_item(rolled):
				buoy_cooldowns[idx] = BUOY_RESPAWN_SEC
				if has_ent:
					_push_event(active_entities, "pickup", id, rolled, bp)

	if river != null and river.has_method(&"get_river_mines"):
		var mines: Array = river.call(&"get_river_mines")
		for mine: Dictionary in mines:
			var midx: int = int(mine["index"])
			if mine_cooldowns.has(midx):
				continue
			var mp: Vector3 = mine["pos"]
			var mr: float = float(mine["radius"])
			for id: int in ids:
				var st: VesselState = states[id]
				if st.mine_hit_timer > VesselSimulation.MINE_COOLDOWN_SEC - 0.15:
					var d2: Vector3 = st.position - mp
					d2.y = 0.0
					if d2.length() <= mr + 3.5:
						mine_cooldowns[midx] = MINE_RESPAWN_SEC
						break

	# 3. Item activations (ALWAYS fires Slot 1; Slot 2 shifts into Slot 1!)
	for id: int in ids:
		var st: VesselState = states[id]
		var inp: VesselInput = inputs.get(id, null)
		if inp == null or not inp.use_item_pressed or st.capsized or st.finished:
			continue
		if st.held_item == VesselState.ITEM_NONE:
			continue
		activate_item(st, states, active_entities, river)

	# 3a. Ongoing 5-shot Cannon salvo firing (1.0 s gap between shots)
	for id: int in ids:
		var st: VesselState = states[id]
		if st.cannon_shots_left <= 0:
			if st.cannon_shot_cooldown > 0.0:
				st.cannon_shot_cooldown = maxf(st.cannon_shot_cooldown - dt, 0.0)
			continue
		if st.finished:
			st.cannon_shots_left = 0
			st.cannon_shot_cooldown = 0.0
			continue
		st.cannon_shot_cooldown -= dt
		if st.cannon_shot_cooldown <= 0.0001:
			if not st.capsized:
				_spawn_cannonball(st, active_entities, river)
			st.cannon_shots_left -= 1
			st.cannon_shot_cooldown = CANNON_SHOT_GAP_SEC if st.cannon_shots_left > 0 else 0.0

	# 3b. Reactive Dive Dodge window (~0.25 s after a Hook or Anchor latches on)
	for id: int in ids:
		var target: VesselState = states[id]
		if not target.submerged or target.finished:
			continue
		if target.hooked_by_peer > 0 and target.hook_timer >= HOOK_DURATION_SEC - DIVE_DODGE_REACTIVE_WINDOW_SEC:
			var atk_id: int = target.hooked_by_peer
			if _roll_dive_dodge(target.tick, atk_id, target, VesselState.ITEM_HOOK):
				target.hooked_by_peer = 0
				target.hook_timer = 0.0
				target.clear_progress = 0.0
				target.dodge_popup_item = VesselState.ITEM_HOOK
				target.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
				if states.has(atk_id):
					var atk: VesselState = states[atk_id]
					if atk.hook_target_peer == id:
						atk.hook_target_peer = 0
						atk.hook_timer = 0.0
		if target.anchored and target.anchor_timer >= ANCHOR_DURATION_SEC - DIVE_DODGE_REACTIVE_WINDOW_SEC:
			if _roll_dive_dodge(target.tick, 0, target, VesselState.ITEM_ANCHOR):
				target.anchored = false
				target.anchor_timer = 0.0
				target.clear_progress = 0.0
				target.dodge_popup_item = VesselState.ITEM_ANCHOR
				target.dodge_popup_timer = DODGE_POPUP_DURATION_SEC

	# 4. Step active Cannonballs, Humpback Whales, and Sharks
	if has_ent:
		_step_cannonballs(active_entities, states, stats_map, river, ids, dt)
		_step_creatures(active_entities, "whales", WHALE_SPEED_MPS, WHALE_HIT_RADIUS_M, WHALE_MAX_AGE_SEC, VesselState.ITEM_HUMPBACK_WHALE, 1.0, states, stats_map, river, ids, dt)
		_step_creatures(active_entities, "sharks", SHARK_SPEED_MPS, SHARK_HIT_RADIUS_M, SHARK_MAX_AGE_SEC, VesselState.ITEM_SHARK_ATTACK, SHARK_CAPSIZE_MULT, states, stats_map, river, ids, dt)

	# 5. Ongoing legacy Hook tow-rope pull physics & detachment sync
	for id: int in ids:
		var hooker: VesselState = states[id]
		if hooker.hook_target_peer <= 0:
			continue
		var tid: int = hooker.hook_target_peer
		if not states.has(tid):
			hooker.hook_target_peer = 0
			hooker.hook_timer = 0.0
			continue
		var target: VesselState = states[tid]
		if target.hooked_by_peer != id or hooker.hook_timer <= 0.0 or target.finished:
			hooker.hook_target_peer = 0
			hooker.hook_timer = 0.0
			if target.hooked_by_peer == id:
				target.hooked_by_peer = 0
			continue
		var to_target: Vector3 = target.position - hooker.position
		to_target.y = 0.0
		var dist: float = to_target.length()
		if dist > 2.2:
			var dir: Vector3 = to_target / dist
			hooker.velocity.x += dir.x * HOOK_PULL_ACCEL * dt
			hooker.velocity.z += dir.z * HOOK_PULL_ACCEL * dt
			hooker.speed = Vector3(hooker.velocity.x, 0.0, hooker.velocity.z).length()
			target.velocity.x -= dir.x * HOOK_TARGET_DRAG_ACCEL * dt
			target.velocity.z -= dir.z * HOOK_TARGET_DRAG_ACCEL * dt
			target.speed = Vector3(target.velocity.x, 0.0, target.velocity.z).length()

static func _spawn_cannonball(st: VesselState, active_entities: Dictionary, river: RiverFlowField) -> void:
	if active_entities.is_empty():
		return
	_ensure_entities(active_entities)
	var fwd: Vector3 = VesselSimulation.forward_of(st.yaw)
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(0.0, 0.0, -1.0)
	fwd = fwd.normalized()
	var spawn_pos: Vector3 = st.position + fwd * 2.5
	spawn_pos.y = _water_y_at(river, spawn_pos, st.tick) + 0.58
	var balls: Array = active_entities["cannonballs"]
	balls.append({
		"id": _alloc_id(active_entities),
		"owner_peer": st.peer_id,
		"pos": spawn_pos,
		"dir": fwd,
		"speed": CANNONBALL_SPEED_MPS,
		"age": 0.0,
		"max_age": CANNONBALL_MAX_AGE_SEC,
	})
	_push_event(active_entities, "cannon_fire", st.peer_id, 0, spawn_pos)

static func _spawn_whale(st: VesselState, states: Dictionary, active_entities: Dictionary, river: RiverFlowField) -> void:
	if active_entities.is_empty():
		return
	_ensure_entities(active_entities)
	var target: VesselState = _find_rival_ahead(st, states)
	var target_peer: int = target.peer_id if target != null else 0
	var right_v: Vector3 = VesselSimulation.right_of(st.yaw)
	var fwd_v: Vector3 = VesselSimulation.forward_of(st.yaw)
	var spawn_pos: Vector3 = st.position + right_v * 4.0 + fwd_v * 1.5
	spawn_pos.y = _water_y_at(river, spawn_pos, st.tick)
	var progress_s: float = st.progress_s
	if river != null:
		var rs: RiverSample = river.sample_at_tick(spawn_pos, st.tick)
		if rs != null:
			progress_s = rs.progress_s
	var whales: Array = active_entities["whales"]
	whales.append({
		"id": _alloc_id(active_entities),
		"owner_peer": st.peer_id,
		"target_peer": target_peer,
		"pos": spawn_pos,
		"dir": fwd_v,
		"yaw": st.yaw,
		"speed": WHALE_SPEED_MPS,
		"progress_s": progress_s,
		"age": 0.0,
		"dodged_peers": {},
		"post_dodge_timer": -1.0,
	})
	_push_event(active_entities, "whale_spawn", st.peer_id, target_peer, spawn_pos)

static func _spawn_shark(st: VesselState, states: Dictionary, active_entities: Dictionary, river: RiverFlowField) -> void:
	if active_entities.is_empty():
		return
	_ensure_entities(active_entities)
	var leader: VesselState = _find_leader_rival(st, states)
	var target_peer: int = leader.peer_id if leader != null else 0
	var right_v: Vector3 = VesselSimulation.right_of(st.yaw)
	var fwd_v: Vector3 = VesselSimulation.forward_of(st.yaw)
	var spawn_pos: Vector3 = st.position - right_v * 3.6 + fwd_v * 1.8
	spawn_pos.y = _water_y_at(river, spawn_pos, st.tick)
	var progress_s: float = st.progress_s
	if river != null:
		var rs: RiverSample = river.sample_at_tick(spawn_pos, st.tick)
		if rs != null:
			progress_s = rs.progress_s
	var sharks: Array = active_entities["sharks"]
	sharks.append({
		"id": _alloc_id(active_entities),
		"owner_peer": st.peer_id,
		"target_peer": target_peer,
		"pos": spawn_pos,
		"dir": fwd_v,
		"yaw": st.yaw,
		"speed": SHARK_SPEED_MPS,
		"progress_s": progress_s,
		"age": 0.0,
		"dodged_peers": {},
		"post_dodge_timer": -1.0,
	})
	_push_event(active_entities, "shark_spawn", st.peer_id, target_peer, spawn_pos)

static func _step_cannonballs(
	active_entities: Dictionary,
	states: Dictionary,
	stats_map: Dictionary,
	river: RiverFlowField,
	ids: Array,
	dt: float
) -> void:
	var balls: Array = active_entities["cannonballs"]
	var kept: Array = []
	for b_var: Variant in balls:
		var b: Dictionary = b_var
		var age: float = float(b["age"]) + dt
		if age >= float(b["max_age"]):
			continue
		var dir: Vector3 = b["dir"]
		var spd: float = float(b["speed"])
		var pos: Vector3 = b["pos"] + dir * (spd * dt)
		pos.y = _water_y_at(river, pos, 0) + 0.58
		b["pos"] = pos
		b["age"] = age
		var owner_peer: int = int(b["owner_peer"])
		var consumed: bool = false
		for id: int in ids:
			if id == owner_peer:
				continue
			var rival: VesselState = states[id]
			if rival.finished or rival.capsized or rival.invuln_timer > 0.0:
				continue
			var r_stats: VesselStats = stats_map.get(id, VesselStats.log_flume())
			var d: Vector3 = rival.position - pos
			d.y = 0.0
			if d.length() <= CANNONBALL_HIT_RADIUS_M + r_stats.collision_radius:
				if rival.submerged:
					rival.dodge_popup_item = VesselState.ITEM_CANNON
					rival.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
					_push_event(active_entities, "cannon_dodge", owner_peer, id, pos)
				else:
					_apply_capsize(rival, r_stats, 1.0, dir)
					_push_event(active_entities, "cannon_hit", owner_peer, id, pos)
					consumed = true
					break
		if not consumed:
			kept.append(b)
	active_entities["cannonballs"] = kept

static func _step_creatures(
	active_entities: Dictionary,
	key: String,
	speed_mps: float,
	hit_radius: float,
	max_age: float,
	item_id: int,
	capsize_mult: float,
	states: Dictionary,
	stats_map: Dictionary,
	river: RiverFlowField,
	ids: Array,
	dt: float
) -> void:
	var list: Array = active_entities[key]
	var kept: Array = []
	var is_shark: bool = (item_id == VesselState.ITEM_SHARK_ATTACK)
	for c_var: Variant in list:
		var c: Dictionary = c_var
		var age: float = float(c["age"]) + dt
		if age >= max_age:
			continue
		var post_dodge: float = float(c.get("post_dodge_timer", -1.0))
		if post_dodge >= 0.0:
			post_dodge -= dt
			c["post_dodge_timer"] = post_dodge
			if post_dodge <= 0.0:
				continue
		var pos: Vector3 = c["pos"]
		var dir: Vector3 = c["dir"]
		var owner_peer: int = int(c["owner_peer"])
		var target_peer: int = int(c["target_peer"])
		var dodged: Dictionary = c["dodged_peers"]

		# For Shark Attack, dynamically track whoever is currently 1st place if current target finished
		var target: VesselState = states.get(target_peer, null) if target_peer > 0 else null
		if is_shark and (target == null or target.finished):
			var new_leader: VesselState = _find_leader_rival(states.get(owner_peer, null), states)
			if new_leader != null:
				target = new_leader
				target_peer = new_leader.peer_id
				c["target_peer"] = target_peer

		var desired_dir: Vector3 = dir
		if post_dodge < 0.0 and target != null and not target.finished and not dodged.has(target.peer_id):
			var to_t: Vector3 = target.position - pos
			to_t.y = 0.0
			var dist_t: float = to_t.length()
			if dist_t > 0.01:
				if river != null and river.has_method(&"point_at") and dist_t > 38.0:
					# Follow the river bends smoothly toward the target so creatures stay in the water!
					var cur_rs: RiverSample = river.sample_at_tick(pos, 0)
					var cur_s: float = cur_rs.progress_s if cur_rs != null else float(c.get("progress_s", 0.0))
					var step_s: float = 28.0 if target.progress_s >= cur_s else -28.0
					var look_s: float = clampf(cur_s + step_s, 0.0, river.get_length())
					var t_rs: RiverSample = river.sample_at_tick(target.position, 0)
					var t_lat: float = clampf(t_rs.signed_lateral, -0.65, 0.65) if t_rs != null else 0.0
					var wp: Vector3 = river.call(&"point_at", look_s, t_lat * 0.6)
					var to_wp: Vector3 = wp - pos
					to_wp.y = 0.0
					if to_wp.length_squared() > 0.01:
						desired_dir = to_wp.normalized()
					else:
						desired_dir = to_t / dist_t
				else:
					desired_dir = to_t / dist_t
		elif river != null and river.has_method(&"tangent_at_s"):
			var cur_rs2: RiverSample = river.sample_at_tick(pos, 0)
			if cur_rs2 != null and cur_rs2.tangent.length_squared() > 0.01:
				var tan_h: Vector3 = Vector3(cur_rs2.tangent.x, 0.0, cur_rs2.tangent.z).normalized()
				desired_dir = tan_h

		desired_dir.y = 0.0
		if desired_dir.length_squared() > 0.0001:
			desired_dir = desired_dir.normalized()
		else:
			desired_dir = dir
		# Smooth responsive turn while preserving exact travel speed (80 km/h Whale / 105 km/h Shark)
		var new_dir: Vector3 = dir.lerp(desired_dir, clampf(dt * 12.0, 0.0, 1.0))
		new_dir.y = 0.0
		if new_dir.length_squared() > 0.0001:
			new_dir = new_dir.normalized()
		else:
			new_dir = desired_dir
		pos += new_dir * (speed_mps * dt)
		pos.y = _water_y_at(river, pos, 0)
		c["pos"] = pos
		c["dir"] = new_dir
		c["yaw"] = atan2(-new_dir.x, -new_dir.z)
		c["age"] = age
		if river != null:
			var rs_p: RiverSample = river.sample_at_tick(pos, 0)
			if rs_p != null:
				c["progress_s"] = rs_p.progress_s

		# Check collision with target (or any rival in path if untargeted)
		var consumed: bool = false
		if post_dodge < 0.0:
			var check_ids: Array = [target_peer] if (target_peer > 0 and states.has(target_peer)) else ids
			for cid: int in check_ids:
				if cid == owner_peer or dodged.has(cid):
					continue
				var rival: VesselState = states[cid]
				if rival.finished:
					continue
				var r_stats: VesselStats = stats_map.get(cid, VesselStats.log_flume())
				var d_vec: Vector3 = rival.position - pos
				d_vec.y = 0.0
				if d_vec.length() <= hit_radius + r_stats.collision_radius:
					if rival.submerged:
						# Player timed their underwater dive! Cleanly dodged!
						dodged[cid] = true
						rival.dodge_popup_item = item_id
						rival.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
						c["post_dodge_timer"] = 1.6
						_push_event(active_entities, "shark_dodge" if is_shark else "whale_dodge", owner_peer, cid, pos)
					elif not rival.capsized:
						_apply_capsize(rival, r_stats, capsize_mult, new_dir)
						_push_event(active_entities, "shark_hit" if is_shark else "whale_hit", owner_peer, cid, pos)
						consumed = true
					break
		if not consumed:
			kept.append(c)
	active_entities[key] = kept

## Activates st.held_item (Slot 1) immediately against states and shifts Slot 2 -> Slot 1.
## Returns true if consumed.
static func activate_item(
	st: VesselState,
	states: Dictionary,
	active_entities: Dictionary = {},
	river: RiverFlowField = null
) -> bool:
	match st.held_item:
		VesselState.ITEM_OUTBOARD_MOTOR:
			st.active_boost_type = VesselState.ITEM_OUTBOARD_MOTOR
			st.active_boost_timer = OUTBOARD_MOTOR_SEC
			st.consume_primary_item()
			if not active_entities.is_empty():
				_ensure_entities(active_entities)
				_push_event(active_entities, "motor_start", st.peer_id, 0, st.position)
			return true
		VesselState.ITEM_ENERGY_DRINK:
			st.active_boost_type = VesselState.ITEM_ENERGY_DRINK
			st.active_boost_timer = ENERGY_DRINK_SEC
			st.consume_primary_item()
			if not active_entities.is_empty():
				_ensure_entities(active_entities)
				_push_event(active_entities, "drink_start", st.peer_id, 0, st.position)
			return true
		VesselState.ITEM_CANNON:
			st.consume_primary_item()
			# Fire shot 1 immediately; queue 4 more shots with 1.0 s gap (total 5 cannonballs)
			_spawn_cannonball(st, active_entities, river)
			st.cannon_shots_left = CANNON_TOTAL_SHOTS - 1
			st.cannon_shot_cooldown = CANNON_SHOT_GAP_SEC
			return true
		VesselState.ITEM_HUMPBACK_WHALE:
			st.consume_primary_item()
			_spawn_whale(st, states, active_entities, river)
			return true
		VesselState.ITEM_SHARK_ATTACK:
			st.consume_primary_item()
			_spawn_shark(st, states, active_entities, river)
			return true
		VesselState.ITEM_ANCHOR:
			var a_target: VesselState = _find_closest_rival(st, states)
			if a_target == null:
				return false
			st.consume_primary_item()
			if _roll_dive_dodge(st.tick, st.peer_id, a_target, VesselState.ITEM_ANCHOR):
				a_target.dodge_popup_item = VesselState.ITEM_ANCHOR
				a_target.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
				return true
			a_target.anchored = true
			a_target.anchor_timer = ANCHOR_DURATION_SEC
			a_target.clear_progress = 0.0
			if not active_entities.is_empty():
				_ensure_entities(active_entities)
				_push_event(active_entities, "anchor_hit", st.peer_id, a_target.peer_id, a_target.position)
			return true
		# --- Legacy items preserved for older test suites ---
		VesselState.ITEM_BOOST_SPEED:
			st.active_boost_type = VesselState.ITEM_BOOST_SPEED
			st.active_boost_timer = SPEED_BOOST_SEC
			st.consume_primary_item()
			return true
		VesselState.ITEM_BOOST_MANOEUVRE:
			st.active_boost_type = VesselState.ITEM_BOOST_MANOEUVRE
			st.active_boost_timer = MANOEUVRE_BOOST_SEC
			st.consume_primary_item()
			return true
		VesselState.ITEM_BOOST_MASS:
			st.active_boost_type = VesselState.ITEM_BOOST_MASS
			st.active_boost_timer = MASS_BOOST_SEC
			st.consume_primary_item()
			return true
		VesselState.ITEM_HOOK:
			var target: VesselState = _find_hook_target(st, states)
			if target == null:
				return false
			st.consume_primary_item()
			if _roll_dive_dodge(st.tick, st.peer_id, target, VesselState.ITEM_HOOK):
				target.dodge_popup_item = VesselState.ITEM_HOOK
				target.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
				return true
			st.hook_target_peer = target.peer_id
			st.hook_timer = HOOK_DURATION_SEC
			target.hooked_by_peer = st.peer_id
			target.hook_timer = HOOK_DURATION_SEC
			target.clear_progress = 0.0
			return true
		VesselState.ITEM_WATER_CANNON:
			st.consume_primary_item()
			st.water_cannon_timer = WATER_CANNON_FIRE_SEC
			var fwd_wc: Vector3 = VesselSimulation.forward_of(st.yaw)
			var wc_ids: Array = states.keys()
			wc_ids.sort()
			for wid: int in wc_ids:
				if wid == st.peer_id:
					continue
				var wt: VesselState = states[wid]
				if wt.finished or wt.capsized:
					continue
				var to_t: Vector3 = wt.position - st.position
				to_t.y = 0.0
				var dist_t: float = to_t.length()
				if dist_t > WATER_CANNON_RANGE_M or dist_t < 0.01:
					continue
				if fwd_wc.dot(to_t / dist_t) < 0.55:
					continue
				if wt.submerged:
					wt.dodge_popup_item = VesselState.ITEM_WATER_CANNON
					wt.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
				else:
					wt.water_blind_timer = WATER_BLIND_SEC
					wt.velocity *= 0.88
					wt.roll_rate += 2.2 * (1.0 if (st.tick % 2 == 0) else -1.0)
			return true
	return false

## Finds the rival with the minimum horizontal distance to user (v0.4.0 Anchor targeting!).
static func _find_closest_rival(user: VesselState, states: Dictionary) -> VesselState:
	var best: VesselState = null
	var best_d: float = INF
	var ids: Array = states.keys()
	ids.sort()
	for id: int in ids:
		if id == user.peer_id:
			continue
		var other: VesselState = states[id]
		if other.finished:
			continue
		var d: float = Vector2(other.position.x - user.position.x, other.position.z - user.position.z).length()
		if d < best_d:
			best_d = d
			best = other
	return best

## Finds the rival directly in front of user (smallest positive progress_s delta — v0.4.0 Humpback Whale!).
static func _find_rival_ahead(user: VesselState, states: Dictionary) -> VesselState:
	var best: VesselState = null
	var best_ds: float = INF
	var ids: Array = states.keys()
	ids.sort()
	for id: int in ids:
		if id == user.peer_id:
			continue
		var other: VesselState = states[id]
		if other.finished:
			continue
		var ds: float = other.progress_s - user.progress_s
		if ds > 0.0 and ds < best_ds:
			best_ds = ds
			best = other
	return best

## Finds the person in 1st place (highest progress_s rival — v0.4.0 Shark Attack!).
static func _find_leader_rival(user: VesselState, states: Dictionary) -> VesselState:
	var best: VesselState = null
	var best_s: float = -INF
	var ids: Array = states.keys()
	ids.sort()
	for id: int in ids:
		if user != null and id == user.peer_id:
			continue
		var other: VesselState = states[id]
		if other.finished:
			continue
		if other.progress_s > best_s:
			best_s = other.progress_s
			best = other
	# Only target if that rival is ahead of or tied with the user (or if user is not 1st)
	if user != null and best != null and user.progress_s > best.progress_s + 0.5:
		return null
	return best

static func _find_hook_target(user: VesselState, states: Dictionary) -> VesselState:
	var best_ahead: VesselState = null
	var best_ahead_d: float = HOOK_RANGE_M + 1.0
	var best_any: VesselState = null
	var best_any_d: float = HOOK_RANGE_M + 1.0
	var ids: Array = states.keys()
	ids.sort()
	for id: int in ids:
		if id == user.peer_id:
			continue
		var other: VesselState = states[id]
		if other.finished:
			continue
		var d: float = Vector2(other.position.x - user.position.x, other.position.z - user.position.z).length()
		if d > HOOK_RANGE_M:
			continue
		if other.progress_s >= user.progress_s and d < best_ahead_d:
			best_ahead_d = d
			best_ahead = other
		if d < best_any_d:
			best_any_d = d
			best_any = other
	return best_ahead if best_ahead != null else best_any
