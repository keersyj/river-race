## Deterministic multi-vessel power-up resolver for Keersy River Race v0.3.0 (src/items/).
## Handles:
##   - Floating Power-Up Buoy pickups (respawning deterministically after BUOY_RESPAWN_SEC).
##   - Item activation (Hook, Anchor, Speed Surge, Turbo Carve, Heavy Ram).
##   - Timed underwater Dive Dodge against incoming Hook & Anchor attacks (v0.3.0).
##   - Ongoing Hook tow-rope pull toward hooked rival & slight drag on target.
##   - Syncing visual mine respawn cooldowns when a vessel triggers a floating river mine.
class_name PowerUpResolver
extends RefCounted

const BUOY_RESPAWN_SEC: float = 4.5
const MINE_RESPAWN_SEC: float = 4.0
const HOOK_RANGE_M: float = 48.0
const HOOK_DURATION_SEC: float = 15.0
const HOOK_PULL_ACCEL: float = 9.5
const HOOK_TARGET_DRAG_ACCEL: float = 2.4
const ANCHOR_DURATION_SEC: float = 15.0
const SPEED_BOOST_SEC: float = 5.0
const MANOEUVRE_BOOST_SEC: float = 6.0
const MASS_BOOST_SEC: float = 6.0
const WATER_CANNON_RANGE_M: float = 36.0
const WATER_CANNON_FIRE_SEC: float = 0.85
const WATER_BLIND_SEC: float = 3.5

## v0.3.0 Underwater Dive Dodge constants.
const DIVE_DODGE_BASE_CHANCE: float = 0.85
const DIVE_DODGE_DEEP_HEIGHT_M: float = 4.0
const DIVE_DODGE_DEEP_TIMER_SEC: float = 1.7
const DIVE_DODGE_REACTIVE_WINDOW_SEC: float = 0.25
const DODGE_POPUP_DURATION_SEC: float = 2.4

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

## Steps buoy pickups, item activations, reactive dive-dodges, Hook pull physics, and respawn timers deterministically.
static func step_world(
	states: Dictionary,
	inputs: Dictionary,
	stats_map: Dictionary,
	river: RiverFlowField,
	buoy_cooldowns: Dictionary,
	mine_cooldowns: Dictionary,
	dt: float
) -> void:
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

	# 2. Buoy pickups & mine visual cooldown triggers
	if river != null and river.has_method(&"get_powerup_buoys"):
		var buoys: Array = river.call(&"get_powerup_buoys")
		for buoy: Dictionary in buoys:
			var idx: int = int(buoy["index"])
			if buoy_cooldowns.has(idx):
				continue
			var bp: Vector3 = buoy["pos"]
			var br: float = float(buoy["radius"])
			for id: int in ids:
				var st: VesselState = states[id]
				if st.capsized or st.finished or st.held_item != VesselState.ITEM_NONE:
					continue
				var v_stats: VesselStats = stats_map.get(id, VesselStats.log_flume())
				var d: Vector3 = st.position - bp
				d.y = 0.0
				if d.length() <= br + v_stats.collision_radius:
					st.held_item = int(buoy["item_id"])
					buoy_cooldowns[idx] = BUOY_RESPAWN_SEC
					break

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

	# 3. Item activations
	for id: int in ids:
		var st: VesselState = states[id]
		var inp: VesselInput = inputs.get(id, null)
		if inp == null or not inp.use_item_pressed or st.capsized or st.finished:
			continue
		if st.held_item == VesselState.ITEM_NONE:
			continue
		activate_item(st, states)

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

	# 4. Ongoing Hook tow-rope pull physics & detachment sync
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
		# If target cleared the hook (or disconnected/finished), detach hooker too!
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
			# Slight drag on the hooked rival
			target.velocity.x -= dir.x * HOOK_TARGET_DRAG_ACCEL * dt
			target.velocity.z -= dir.z * HOOK_TARGET_DRAG_ACCEL * dt
			target.speed = Vector3(target.velocity.x, 0.0, target.velocity.z).length()

## Activates st.held_item immediately against states. Returns true if consumed.
static func activate_item(st: VesselState, states: Dictionary) -> bool:
	match st.held_item:
		VesselState.ITEM_BOOST_SPEED:
			st.active_boost_type = VesselState.ITEM_BOOST_SPEED
			st.active_boost_timer = SPEED_BOOST_SEC
			st.held_item = VesselState.ITEM_NONE
			return true
		VesselState.ITEM_BOOST_MANOEUVRE:
			st.active_boost_type = VesselState.ITEM_BOOST_MANOEUVRE
			st.active_boost_timer = MANOEUVRE_BOOST_SEC
			st.held_item = VesselState.ITEM_NONE
			return true
		VesselState.ITEM_BOOST_MASS:
			st.active_boost_type = VesselState.ITEM_BOOST_MASS
			st.active_boost_timer = MASS_BOOST_SEC
			st.held_item = VesselState.ITEM_NONE
			return true
		VesselState.ITEM_HOOK:
			var target: VesselState = _find_hook_target(st, states)
			if target == null:
				return false
			st.held_item = VesselState.ITEM_NONE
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
			st.held_item = VesselState.ITEM_NONE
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
		VesselState.ITEM_ANCHOR:
			var a_target: VesselState = _find_anchor_target(st, states)
			if a_target == null:
				return false
			st.held_item = VesselState.ITEM_NONE
			if _roll_dive_dodge(st.tick, st.peer_id, a_target, VesselState.ITEM_ANCHOR):
				a_target.dodge_popup_item = VesselState.ITEM_ANCHOR
				a_target.dodge_popup_timer = DODGE_POPUP_DURATION_SEC
				return true
			a_target.anchored = true
			a_target.anchor_timer = ANCHOR_DURATION_SEC
			a_target.clear_progress = 0.0
			return true
	return false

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

static func _find_anchor_target(user: VesselState, states: Dictionary) -> VesselState:
	var best_ahead: VesselState = null
	var best_ahead_ds: float = INF
	var best_behind: VesselState = null
	var best_behind_ds: float = INF
	var ids: Array = states.keys()
	ids.sort()
	for id: int in ids:
		if id == user.peer_id:
			continue
		var other: VesselState = states[id]
		if other.finished:
			continue
		var ds: float = other.progress_s - user.progress_s
		if ds >= 0.0 and ds < best_ahead_ds:
			best_ahead_ds = ds
			best_ahead = other
		elif ds < 0.0 and absf(ds) < best_behind_ds:
			best_behind_ds = absf(ds)
			best_behind = other
	return best_ahead if best_ahead != null else best_behind
