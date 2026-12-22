## Deterministic multi-vessel power-up resolver for Keersy River Race v0.2.0 (src/items/).
## Handles:
##   - Floating Power-Up Buoy pickups (respawning deterministically after BUOY_RESPAWN_SEC).
##   - Item activation (Hook, Anchor, Speed Surge, Turbo Carve, Heavy Ram).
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

## Steps buoy pickups, item activations, Hook pull physics, and respawn timers deterministically.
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
			st.hook_target_peer = target.peer_id
			st.hook_timer = HOOK_DURATION_SEC
			target.hooked_by_peer = st.peer_id
			target.hook_timer = HOOK_DURATION_SEC
			target.clear_progress = 0.0
			st.held_item = VesselState.ITEM_NONE
			return true
		VesselState.ITEM_ANCHOR:
			var a_target: VesselState = _find_anchor_target(st, states)
			if a_target == null:
				return false
			a_target.anchored = true
			a_target.anchor_timer = ANCHOR_DURATION_SEC
			a_target.clear_progress = 0.0
			st.held_item = VesselState.ITEM_NONE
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
