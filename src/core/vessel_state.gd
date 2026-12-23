## Authoritative simulation state of one vessel at one tick. Used for prediction,
## reconciliation, snapshots and remote interpolation.
## Wire format (little-endian, fixed 91 bytes):
##   71-byte Sprint 0 core + 15 compact u8 fields for v0.2.0 + 3 compact u8 fields for v0.3.0
##   + 2 compact u8 fields for v0.4.0 (2-slot FIFO power-up queue, 4-bit item IDs, cannon salvo state).
class_name VesselState
extends RefCounted

const SERIALIZED_SIZE: int = 91

const _FLAG_CAPSIZED: int = 1

const _FLAG2_FINISHED: int = 1
const _FLAG2_PADDLING: int = 2
const _FLAG2_EXHAUSTED: int = 4
const _FLAG2_ANCHORED: int = 8
const _FLAG2_SUBMERGED: int = 16

## Mid-air trick types.
const TRICK_NONE: int = 0
const TRICK_SPIN_360: int = 1
const TRICK_BARREL_ROLL: int = 2
const TRICK_BACKFLIP: int = 3

## Landing outcome popups.
const LANDING_NONE: int = 0
const LANDING_CLEAN: int = 1
const LANDING_SKEW: int = 2

## Power-up item types (4-bit IDs 0..15).
## v0.4.0 active 6-item set:
##   ITEM_ANCHOR, ITEM_CANNON, ITEM_HUMPBACK_WHALE, ITEM_SHARK_ATTACK,
##   ITEM_OUTBOARD_MOTOR, ITEM_ENERGY_DRINK.
## Legacy IDs (ITEM_HOOK, ITEM_BOOST_*, ITEM_WATER_CANNON) are preserved for older test compatibility.
const ITEM_NONE: int = 0
const ITEM_HOOK: int = 1
const ITEM_ANCHOR: int = 2
const ITEM_BOOST_SPEED: int = 3
const ITEM_BOOST_MANOEUVRE: int = 4
const ITEM_BOOST_MASS: int = 5
const ITEM_WATER_CANNON: int = 6
const ITEM_CANNON: int = 7
const ITEM_HUMPBACK_WHALE: int = 8
const ITEM_SHARK_ATTACK: int = 9
const ITEM_OUTBOARD_MOTOR: int = 10
const ITEM_ENERGY_DRINK: int = 11

const V040_ITEMS: Array[int] = [
	ITEM_ANCHOR,
	ITEM_CANNON,
	ITEM_HUMPBACK_WHALE,
	ITEM_SHARK_ATTACK,
	ITEM_OUTBOARD_MOTOR,
	ITEM_ENERGY_DRINK,
]

var tick: int = 0
var peer_id: int = 0
var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
## Heading in radians around +Y.
var yaw: float = 0.0
var yaw_rate: float = 0.0
## Balance / tilt angle in radians (capsizing uses this, SPEC §3.5).
var roll: float = 0.0
var roll_rate: float = 0.0
## True while capsized and climbing back on board; controls are locked until capsize_timer reaches 0.
var capsized: bool = false
## Seconds of climb-back recovery remaining.
var capsize_timer: float = 0.0
## Seconds of post-recovery invulnerability remaining.
var invuln_timer: float = 0.0
## Distance (m) along the river centreline.
var progress_s: float = 0.0
## Current timed section, 1..3 on point-to-point rivers (on loop courses: current lap).
var section: int = 1
## True once the vessel has crossed the finish line.
var finished: bool = false
## Race time in seconds when the vessel finished (0 until finished). Server-authoritative.
var finish_time: float = 0.0
## Scalar speed (m/s), cached for HUD / audio.
var speed: float = 0.0

# --- v0.2.0: Paddling & Exhaustion / Boost Bar ---
## True when actively paddling forward (drives visual paddle animation & splash).
var is_paddling: bool = false
## Exhaustion / boost bar (0..100, starts full).
var stamina: float = 100.0
## True when depleted to 0; stays locked out until stamina refills to >= 25.
var exhausted: bool = false

# --- v0.2.0: Jump Ramps & Mid-Air Tricks ---
## Height above water surface (m).
var air_height: float = 0.0
## Vertical velocity (m/s), mirrored from velocity.y.
var air_vel_y: float = 0.0
## Total seconds spent airborne in the current jump.
var air_time: float = 0.0
## Active mid-air trick (TRICK_NONE..TRICK_BACKFLIP).
var trick_type: int = TRICK_NONE
## Progress through current trick (0..1).
var trick_progress: float = 0.0
## Number of tricks completed during the current jump.
var trick_count: int = 0
## Seconds of clean-landing speed boost remaining.
var landing_boost_timer: float = 0.0
## Last landing result for HUD popup (LANDING_NONE / LANDING_CLEAN / LANDING_SKEW).
var last_landing_result: int = LANDING_NONE
## Seconds remaining to show the landing result popup.
var landing_popup_timer: float = 0.0

# --- v0.2.0 / v0.4.0: 2-Slot FIFO Power-Ups, Cannon Salvo, Outboard Motor, Energy Drink, Anchor & Mines ---
## Primary power-up slot (Slot 1 — BIGGER on HUD, ALWAYS used first).
var held_item: int = ITEM_NONE
## Secondary queued power-up slot (Slot 2 — SMALLER on HUD, promotes to Slot 1 when Slot 1 is fired).
var held_item_slot2: int = ITEM_NONE
## Active self stat-boost type (ITEM_OUTBOARD_MOTOR / ITEM_ENERGY_DRINK / legacy ITEM_BOOST_*, or ITEM_NONE).
var active_boost_type: int = ITEM_NONE
## Seconds remaining on active stat boost.
var active_boost_timer: float = 0.0
## Remaining cannonballs to fire in the active 5-shot Cannon salvo (0..4 after initial shot).
var cannon_shots_left: int = 0
## Seconds until next cannonball fires in the active salvo (1.0 s gap between shots).
var cannon_shot_cooldown: float = 0.0
## Peer ID this vessel has hooked onto (pulling toward them); 0 = none.
var hook_target_peer: int = 0
## Peer ID that currently has a hook attached to THIS vessel; 0 = none.
var hooked_by_peer: int = 0
## Safety timer (seconds) for active hook attachment.
var hook_timer: float = 0.0
## True while an opponent's anchor is dragging this vessel down.
var anchored: bool = false
## Safety timer (seconds) for active anchor attachment.
var anchor_timer: float = 0.0
## 0..1 progress of holding Clear while not paddling to remove Hook/Anchor (2.5 s full).
var clear_progress: float = 0.0
## Cooldown / feedback timer (seconds) after hitting a floating river mine.
var mine_hit_timer: float = 0.0

# --- v0.3.0: Hold-Jump Underwater Dive & Timed Dive Dodge ---
## True while gliding underwater after holding Jump on landing.
var submerged: bool = false
## Seconds remaining underwater.
var submerge_timer: float = 0.0
## Peak height above water reached in the current jump or waterfall drop (metres).
var peak_air_height: float = 0.0
## Item just dodged underwater (ITEM_HUMPBACK_WHALE, ITEM_SHARK_ATTACK, ITEM_ANCHOR, ITEM_CANNON, etc.).
var dodge_popup_item: int = ITEM_NONE
## Seconds remaining to show the DIVE DODGE HUD banner.
var dodge_popup_timer: float = 0.0

# --- v0.3.1: Post-bump skid / water deceleration capsize tracking ---
## Seconds remaining in post-bump knockback skid window (drives deceleration-based capsize).
var bump_skid_timer: float = 0.0
## Signed roll torque intensity applied as the knocked boat violently decelerates against water.
var bump_decel_torque: float = 0.0

# --- v0.3.3: Bow Water Cannon (legacy) ---
var water_cannon_timer: float = 0.0
var water_blind_timer: float = 0.0

## Returns true if at least one of the two FIFO power-up slots is empty.
func has_free_item_slot() -> bool:
	return held_item == ITEM_NONE or held_item_slot2 == ITEM_NONE

## Adds a picked-up power-up to the first available FIFO slot (Slot 1, then Slot 2).
## Returns true if stored, false if both slots are already full.
func enqueue_item(item_id: int) -> bool:
	if item_id == ITEM_NONE:
		return false
	if held_item == ITEM_NONE:
		held_item = item_id
		return true
	if held_item_slot2 == ITEM_NONE:
		held_item_slot2 = item_id
		return true
	return false

## Consumes Slot 1 and immediately shifts Slot 2 into Slot 1 (strict FIFO — player cannot choose Slot 2).
func consume_primary_item() -> int:
	var used: int = held_item
	held_item = held_item_slot2
	held_item_slot2 = ITEM_NONE
	return used

static func item_display_name(item_id: int) -> String:
	match item_id:
		ITEM_HOOK: return "HOOK"
		ITEM_ANCHOR: return "ANCHOR"
		ITEM_BOOST_SPEED: return "SPEED SURGE"
		ITEM_BOOST_MANOEUVRE: return "TURBO CARVE"
		ITEM_BOOST_MASS: return "HEAVY RAM"
		ITEM_WATER_CANNON: return "WATER CANNON"
		ITEM_CANNON: return "CANNON"
		ITEM_HUMPBACK_WHALE: return "HUMPBACK WHALE"
		ITEM_SHARK_ATTACK: return "SHARK ATTACK"
		ITEM_OUTBOARD_MOTOR: return "OUTBOARD MOTOR"
		ITEM_ENERGY_DRINK: return "ENERGY DRINK"
		_: return "NONE"

static func item_short_name(item_id: int) -> String:
	match item_id:
		ITEM_ANCHOR: return "ANCHOR"
		ITEM_CANNON: return "CANNON"
		ITEM_HUMPBACK_WHALE: return "WHALE"
		ITEM_SHARK_ATTACK: return "SHARK"
		ITEM_OUTBOARD_MOTOR: return "MOTOR"
		ITEM_ENERGY_DRINK: return "DRINK"
		ITEM_HOOK: return "HOOK"
		ITEM_WATER_CANNON: return "W.CANNON"
		ITEM_BOOST_SPEED: return "SPEED"
		ITEM_BOOST_MANOEUVRE: return "CARVE"
		ITEM_BOOST_MASS: return "RAM"
		_: return "EMPTY"

static func item_color(item_id: int) -> Color:
	match item_id:
		ITEM_ANCHOR: return Color(1.0, 0.56, 0.18)
		ITEM_CANNON: return Color(0.96, 0.78, 0.24)
		ITEM_HUMPBACK_WHALE: return Color(0.32, 0.80, 1.0)
		ITEM_SHARK_ATTACK: return Color(1.0, 0.28, 0.28)
		ITEM_OUTBOARD_MOTOR: return Color(0.24, 0.98, 0.50)
		ITEM_ENERGY_DRINK: return Color(0.66, 0.98, 0.28)
		ITEM_BOOST_SPEED: return Color(0.22, 0.98, 0.38)
		ITEM_BOOST_MANOEUVRE: return Color(0.84, 0.32, 1.0)
		ITEM_BOOST_MASS: return Color(1.0, 0.82, 0.12)
		_: return Color(0.65, 0.78, 0.84)

static func trick_display_name(t_type: int) -> String:
	match t_type:
		TRICK_SPIN_360: return "360 SPIN"
		TRICK_BARREL_ROLL: return "BARREL ROLL"
		TRICK_BACKFLIP: return "BACKFLIP"
		_: return ""

func duplicate_state() -> VesselState:
	var s: VesselState = VesselState.new()
	s.tick = tick
	s.peer_id = peer_id
	s.position = position
	s.velocity = velocity
	s.yaw = yaw
	s.yaw_rate = yaw_rate
	s.roll = roll
	s.roll_rate = roll_rate
	s.capsized = capsized
	s.capsize_timer = capsize_timer
	s.invuln_timer = invuln_timer
	s.progress_s = progress_s
	s.section = section
	s.finished = finished
	s.finish_time = finish_time
	s.speed = speed
	s.is_paddling = is_paddling
	s.stamina = stamina
	s.exhausted = exhausted
	s.air_height = air_height
	s.air_vel_y = air_vel_y
	s.air_time = air_time
	s.trick_type = trick_type
	s.trick_progress = trick_progress
	s.trick_count = trick_count
	s.landing_boost_timer = landing_boost_timer
	s.last_landing_result = last_landing_result
	s.landing_popup_timer = landing_popup_timer
	s.held_item = held_item
	s.held_item_slot2 = held_item_slot2
	s.active_boost_type = active_boost_type
	s.active_boost_timer = active_boost_timer
	s.cannon_shots_left = cannon_shots_left
	s.cannon_shot_cooldown = cannon_shot_cooldown
	s.hook_target_peer = hook_target_peer
	s.hooked_by_peer = hooked_by_peer
	s.hook_timer = hook_timer
	s.anchored = anchored
	s.anchor_timer = anchor_timer
	s.clear_progress = clear_progress
	s.mine_hit_timer = mine_hit_timer
	s.submerged = submerged
	s.submerge_timer = submerge_timer
	s.peak_air_height = peak_air_height
	s.dodge_popup_item = dodge_popup_item
	s.dodge_popup_timer = dodge_popup_timer
	s.bump_skid_timer = bump_skid_timer
	s.bump_decel_torque = bump_decel_torque
	s.water_cannon_timer = water_cannon_timer
	s.water_blind_timer = water_blind_timer
	return s

static func lerp_state(a: VesselState, b: VesselState, t: float) -> VesselState:
	var s: VesselState = VesselState.new()
	var pick_b: bool = t >= 0.5
	s.tick = b.tick if pick_b else a.tick
	s.peer_id = b.peer_id
	s.position = a.position.lerp(b.position, t)
	s.velocity = a.velocity.lerp(b.velocity, t)
	s.yaw = lerp_angle(a.yaw, b.yaw, t)
	s.yaw_rate = lerpf(a.yaw_rate, b.yaw_rate, t)
	s.roll = lerpf(a.roll, b.roll, t)
	s.roll_rate = lerpf(a.roll_rate, b.roll_rate, t)
	s.capsized = b.capsized if pick_b else a.capsized
	s.capsize_timer = lerpf(a.capsize_timer, b.capsize_timer, t)
	s.invuln_timer = lerpf(a.invuln_timer, b.invuln_timer, t)
	s.progress_s = lerpf(a.progress_s, b.progress_s, t)
	s.section = b.section if pick_b else a.section
	s.finished = b.finished if pick_b else a.finished
	s.finish_time = b.finish_time if b.finished else a.finish_time
	s.speed = lerpf(a.speed, b.speed, t)
	s.is_paddling = b.is_paddling if pick_b else a.is_paddling
	s.stamina = lerpf(a.stamina, b.stamina, t)
	s.exhausted = b.exhausted if pick_b else a.exhausted
	s.air_height = lerpf(a.air_height, b.air_height, t)
	s.air_vel_y = lerpf(a.air_vel_y, b.air_vel_y, t)
	s.air_time = lerpf(a.air_time, b.air_time, t)
	s.trick_type = b.trick_type if pick_b else a.trick_type
	s.trick_progress = lerpf(a.trick_progress, b.trick_progress, t) if a.trick_type == b.trick_type else (b.trick_progress if pick_b else a.trick_progress)
	s.trick_count = b.trick_count if pick_b else a.trick_count
	s.landing_boost_timer = lerpf(a.landing_boost_timer, b.landing_boost_timer, t)
	s.last_landing_result = b.last_landing_result if pick_b else a.last_landing_result
	s.landing_popup_timer = lerpf(a.landing_popup_timer, b.landing_popup_timer, t)
	s.held_item = b.held_item if pick_b else a.held_item
	s.held_item_slot2 = b.held_item_slot2 if pick_b else a.held_item_slot2
	s.active_boost_type = b.active_boost_type if pick_b else a.active_boost_type
	s.active_boost_timer = lerpf(a.active_boost_timer, b.active_boost_timer, t)
	s.cannon_shots_left = b.cannon_shots_left if pick_b else a.cannon_shots_left
	s.cannon_shot_cooldown = lerpf(a.cannon_shot_cooldown, b.cannon_shot_cooldown, t)
	s.hook_target_peer = b.hook_target_peer if pick_b else a.hook_target_peer
	s.hooked_by_peer = b.hooked_by_peer if pick_b else a.hooked_by_peer
	s.hook_timer = lerpf(a.hook_timer, b.hook_timer, t)
	s.anchored = b.anchored if pick_b else a.anchored
	s.anchor_timer = lerpf(a.anchor_timer, b.anchor_timer, t)
	s.clear_progress = lerpf(a.clear_progress, b.clear_progress, t)
	s.mine_hit_timer = lerpf(a.mine_hit_timer, b.mine_hit_timer, t)
	s.submerged = b.submerged if pick_b else a.submerged
	s.submerge_timer = lerpf(a.submerge_timer, b.submerge_timer, t)
	s.peak_air_height = lerpf(a.peak_air_height, b.peak_air_height, t)
	s.dodge_popup_item = b.dodge_popup_item if pick_b else a.dodge_popup_item
	s.dodge_popup_timer = lerpf(a.dodge_popup_timer, b.dodge_popup_timer, t)
	return s

static func _enc_u8(val: float, max_val: float) -> int:
	return clampi(int(round(clampf(val / max_val, 0.0, 1.0) * 255.0)), 0, 255)

static func _dec_u8(byte_val: int, max_val: float) -> float:
	return (float(byte_val) / 255.0) * max_val

func serialize() -> PackedByteArray:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u32(tick & 0xFFFFFFFF)
	buf.put_u32(peer_id & 0xFFFFFFFF)
	for v: float in [position.x, position.y, position.z, velocity.x, velocity.y, velocity.z]:
		buf.put_float(v)
	buf.put_float(yaw)
	buf.put_float(yaw_rate)
	buf.put_float(roll)
	buf.put_float(roll_rate)
	buf.put_u8(_FLAG_CAPSIZED if capsized else 0)
	buf.put_float(capsize_timer)
	buf.put_float(invuln_timer)
	buf.put_float(progress_s)
	buf.put_u8(clampi(section, 0, 255))
	var f2: int = 0
	if finished:
		f2 |= _FLAG2_FINISHED
	if is_paddling:
		f2 |= _FLAG2_PADDLING
	if exhausted:
		f2 |= _FLAG2_EXHAUSTED
	if anchored:
		f2 |= _FLAG2_ANCHORED
	if submerged:
		f2 |= _FLAG2_SUBMERGED
	buf.put_u8(f2)
	buf.put_float(finish_time)
	buf.put_float(speed)
	# 15 compact v0.2.0 bytes
	buf.put_u8(_enc_u8(stamina, 100.0))
	buf.put_u8(_enc_u8(air_height, 25.0))
	buf.put_u8(_enc_u8(air_time, 5.0))
	var trick_packed: int = (clampi(trick_type, 0, 3) & 0x03) \
		| ((clampi(trick_count, 0, 7) & 0x07) << 2) \
		| ((clampi(last_landing_result, 0, 3) & 0x03) << 5)
	buf.put_u8(trick_packed)
	buf.put_u8(_enc_u8(trick_progress, 1.0))
	buf.put_u8(_enc_u8(landing_boost_timer, 5.0))
	buf.put_u8(_enc_u8(landing_popup_timer, 3.0))
	var slots_packed: int = (clampi(held_item, 0, 15) & 0x0F) \
		| ((clampi(held_item_slot2, 0, 15) & 0x0F) << 4)
	buf.put_u8(slots_packed)
	buf.put_u8(_enc_u8(active_boost_timer, 12.0))
	buf.put_u8(clampi(hook_target_peer, 0, 255))
	buf.put_u8(clampi(hooked_by_peer, 0, 255))
	buf.put_u8(_enc_u8(hook_timer, 20.0))
	buf.put_u8(_enc_u8(anchor_timer, 20.0))
	buf.put_u8(_enc_u8(clear_progress, 1.0))
	buf.put_u8(_enc_u8(mine_hit_timer, 3.0))
	# 3 compact v0.3.0 bytes
	buf.put_u8(_enc_u8(submerge_timer, 4.0))
	buf.put_u8(_enc_u8(peak_air_height, 25.0))
	buf.put_u8(_enc_u8(dodge_popup_timer, 3.0))
	# 2 compact v0.4.0 bytes (active_boost_type + dodge_popup_item; cannon salvo state)
	var boost_dodge_packed: int = (clampi(active_boost_type, 0, 15) & 0x0F) \
		| ((clampi(dodge_popup_item, 0, 15) & 0x0F) << 4)
	buf.put_u8(boost_dodge_packed)
	var cd_q: int = clampi(int(round(clampf(cannon_shot_cooldown / 1.5, 0.0, 1.0) * 31.0)), 0, 31)
	var cannon_packed: int = (clampi(cannon_shots_left, 0, 7) & 0x07) | ((cd_q & 0x1F) << 3)
	buf.put_u8(cannon_packed)
	return buf.data_array

static func deserialize(bytes: PackedByteArray) -> VesselState:
	var s: VesselState = VesselState.new()
	if bytes.size() < SERIALIZED_SIZE:
		push_error("VesselState.deserialize: expected %d bytes, got %d" % [SERIALIZED_SIZE, bytes.size()])
		return s
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = bytes
	s.tick = buf.get_u32()
	s.peer_id = buf.get_u32()
	s.position = Vector3(buf.get_float(), buf.get_float(), buf.get_float())
	s.velocity = Vector3(buf.get_float(), buf.get_float(), buf.get_float())
	s.yaw = buf.get_float()
	s.yaw_rate = buf.get_float()
	s.roll = buf.get_float()
	s.roll_rate = buf.get_float()
	s.capsized = (buf.get_u8() & _FLAG_CAPSIZED) != 0
	s.capsize_timer = buf.get_float()
	s.invuln_timer = buf.get_float()
	s.progress_s = buf.get_float()
	s.section = buf.get_u8()
	var f2: int = buf.get_u8()
	s.finished = (f2 & _FLAG2_FINISHED) != 0
	s.is_paddling = (f2 & _FLAG2_PADDLING) != 0
	s.exhausted = (f2 & _FLAG2_EXHAUSTED) != 0
	s.anchored = (f2 & _FLAG2_ANCHORED) != 0
	s.submerged = (f2 & _FLAG2_SUBMERGED) != 0
	s.finish_time = buf.get_float()
	s.speed = buf.get_float()
	s.stamina = _dec_u8(buf.get_u8(), 100.0)
	s.air_height = _dec_u8(buf.get_u8(), 25.0)
	s.air_vel_y = s.velocity.y
	s.air_time = _dec_u8(buf.get_u8(), 5.0)
	var tp: int = buf.get_u8()
	s.trick_type = tp & 0x03
	s.trick_count = (tp >> 2) & 0x07
	s.last_landing_result = (tp >> 5) & 0x03
	s.trick_progress = _dec_u8(buf.get_u8(), 1.0)
	s.landing_boost_timer = _dec_u8(buf.get_u8(), 5.0)
	s.landing_popup_timer = _dec_u8(buf.get_u8(), 3.0)
	var sp: int = buf.get_u8()
	s.held_item = sp & 0x0F
	s.held_item_slot2 = (sp >> 4) & 0x0F
	s.active_boost_timer = _dec_u8(buf.get_u8(), 12.0)
	s.hook_target_peer = buf.get_u8()
	s.hooked_by_peer = buf.get_u8()
	s.hook_timer = _dec_u8(buf.get_u8(), 20.0)
	s.anchor_timer = _dec_u8(buf.get_u8(), 20.0)
	s.clear_progress = _dec_u8(buf.get_u8(), 1.0)
	s.mine_hit_timer = _dec_u8(buf.get_u8(), 3.0)
	s.submerge_timer = _dec_u8(buf.get_u8(), 4.0)
	s.peak_air_height = _dec_u8(buf.get_u8(), 25.0)
	s.dodge_popup_timer = _dec_u8(buf.get_u8(), 3.0)
	var bd: int = buf.get_u8()
	s.active_boost_type = bd & 0x0F
	s.dodge_popup_item = (bd >> 4) & 0x0F
	var cp: int = buf.get_u8()
	s.cannon_shots_left = cp & 0x07
	s.cannon_shot_cooldown = (float((cp >> 3) & 0x1F) / 31.0) * 1.5
	return s

func equals_approx(other: VesselState, tol: float = 0.001) -> bool:
	return tick == other.tick \
		and peer_id == other.peer_id \
		and position.distance_to(other.position) <= tol \
		and velocity.distance_to(other.velocity) <= tol \
		and absf(yaw - other.yaw) <= tol \
		and absf(yaw_rate - other.yaw_rate) <= tol \
		and absf(roll - other.roll) <= tol \
		and absf(roll_rate - other.roll_rate) <= tol \
		and capsized == other.capsized \
		and absf(capsize_timer - other.capsize_timer) <= tol \
		and absf(invuln_timer - other.invuln_timer) <= tol \
		and absf(progress_s - other.progress_s) <= tol \
		and section == other.section \
		and finished == other.finished \
		and absf(finish_time - other.finish_time) <= tol \
		and absf(speed - other.speed) <= tol
