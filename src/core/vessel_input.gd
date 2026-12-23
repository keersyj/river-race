## One player's controls for one simulation tick. Tiny fixed-size UDP packet (8 bytes).
## Wire format (little-endian):
##   u32 tick | i8 throttle | i8 steer | i8 lean | u8 flags
##   flags: bit0 = boost, bit1 = drift, bit2 = hop, bit3 = use_item, bit4 = clear_held, bit5 = hop_held,
##   bit6 = backflip (v0.4.1: Backflip moved off Space/Jump onto its own key, B for P1)
## Axes are quantised to 1/127, so values round-trip to within ~0.008.
class_name VesselInput
extends RefCounted

const SERIALIZED_SIZE: int = 8
const _AXIS_SCALE: float = 127.0
const _FLAG_BOOST: int = 1
const _FLAG_DRIFT: int = 2
const _FLAG_HOP: int = 4
const _FLAG_USE_ITEM: int = 8
const _FLAG_CLEAR: int = 16
const _FLAG_HOP_HELD: int = 32
const _FLAG_BACKFLIP: int = 64

var tick: int = 0
## -1 = full brake/back-paddle, +1 = full paddle.
var throttle: float = 0.0
## -1 = left, +1 = right.
var steer: float = 0.0
## -1 = lean left, +1 = lean right (also counter-lean to save a capsize, or Barrel Roll mid-air).
var lean: float = 0.0
var boost_pressed: bool = false
## Carve / drift held (Shift). Also triggers 360 Spin when airborne.
var drift_held: bool = false
## Hop / Dive just pressed (Space). v0.4.1: never triggers a Backflip — Space is hop & dive only.
var hop_pressed: bool = false
## Use held power-up (Tab / X for P1, RShift / Slash for P2).
var use_item_pressed: bool = false
## Hold to remove attached Hook / Anchor while not paddling (R for P1, Backspace for P2).
var clear_held: bool = false
## Hold Jump on landing from a hop/ramp/waterfall to plunge underwater (v0.3.0).
var hop_held: bool = false
## v0.4.1: dedicated Backflip press (B for P1, ; for P2, touch FLIP button). Only acts mid-air.
var backflip_pressed: bool = false

static func create(p_tick: int, p_throttle: float, p_steer: float, p_lean: float, p_boost: bool, p_drift: bool = false, p_hop: bool = false, p_use_item: bool = false, p_clear: bool = false, p_hop_held: bool = false, p_backflip: bool = false) -> VesselInput:
	var i: VesselInput = VesselInput.new()
	i.tick = p_tick
	i.throttle = clampf(p_throttle, -1.0, 1.0)
	i.steer = clampf(p_steer, -1.0, 1.0)
	i.lean = clampf(p_lean, -1.0, 1.0)
	i.boost_pressed = p_boost
	i.drift_held = p_drift
	i.hop_pressed = p_hop
	i.use_item_pressed = p_use_item
	i.clear_held = p_clear
	i.hop_held = p_hop_held
	i.backflip_pressed = p_backflip
	return i

## Builds an input for the given tick from the project input map. Local client only.
static func from_input_map(p_tick: int) -> VesselInput:
	var i: VesselInput = VesselInput.new()
	i.tick = p_tick
	i.throttle = Input.get_axis(&"brake", &"throttle")
	i.steer = Input.get_axis(&"steer_left", &"steer_right")
	i.lean = Input.get_axis(&"lean_left", &"lean_right")
	i.boost_pressed = Input.is_action_pressed(&"boost")
	i.drift_held = Input.is_action_pressed(&"drift")
	i.hop_pressed = Input.is_action_just_pressed(&"hop")
	i.use_item_pressed = Input.is_action_just_pressed(&"use_item")
	i.clear_held = Input.is_action_pressed(&"clear_hazard") if InputMap.has_action(&"clear_hazard") else false
	i.hop_held = Input.is_action_pressed(&"hop")
	i.backflip_pressed = InputMap.has_action(&"backflip") and Input.is_action_just_pressed(&"backflip")
	return i

func duplicate_input() -> VesselInput:
	return VesselInput.create(tick, throttle, steer, lean, boost_pressed, drift_held, hop_pressed, use_item_pressed, clear_held, hop_held, backflip_pressed)

static func _encode_axis(v: float) -> int:
	return clampi(int(round(clampf(v, -1.0, 1.0) * _AXIS_SCALE)), -127, 127)

static func _decode_axis(b: int) -> float:
	var s: int = b if b < 128 else b - 256
	return float(s) / _AXIS_SCALE

func serialize() -> PackedByteArray:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u32(tick & 0xFFFFFFFF)
	buf.put_8(_encode_axis(throttle))
	buf.put_8(_encode_axis(steer))
	buf.put_8(_encode_axis(lean))
	var flags: int = 0
	if boost_pressed:
		flags |= _FLAG_BOOST
	if drift_held:
		flags |= _FLAG_DRIFT
	if hop_pressed:
		flags |= _FLAG_HOP
	if use_item_pressed:
		flags |= _FLAG_USE_ITEM
	if clear_held:
		flags |= _FLAG_CLEAR
	if hop_held:
		flags |= _FLAG_HOP_HELD
	if backflip_pressed:
		flags |= _FLAG_BACKFLIP
	buf.put_u8(flags)
	return buf.data_array

static func deserialize(bytes: PackedByteArray) -> VesselInput:
	var i: VesselInput = VesselInput.new()
	if bytes.size() < SERIALIZED_SIZE:
		push_error("VesselInput.deserialize: expected %d bytes, got %d" % [SERIALIZED_SIZE, bytes.size()])
		return i
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = bytes
	i.tick = buf.get_u32()
	i.throttle = _decode_axis(buf.get_8())
	i.steer = _decode_axis(buf.get_8())
	i.lean = _decode_axis(buf.get_8())
	var flags: int = buf.get_u8()
	i.boost_pressed = (flags & _FLAG_BOOST) != 0
	i.drift_held = (flags & _FLAG_DRIFT) != 0
	i.hop_pressed = (flags & _FLAG_HOP) != 0
	i.use_item_pressed = (flags & _FLAG_USE_ITEM) != 0
	i.clear_held = (flags & _FLAG_CLEAR) != 0
	i.hop_held = (flags & _FLAG_HOP_HELD) != 0
	i.backflip_pressed = (flags & _FLAG_BACKFLIP) != 0
	return i

func equals_approx(other: VesselInput, tol: float = 0.01) -> bool:
	return tick == other.tick \
		and absf(throttle - other.throttle) <= tol \
		and absf(steer - other.steer) <= tol \
		and absf(lean - other.lean) <= tol \
		and boost_pressed == other.boost_pressed \
		and drift_held == other.drift_held \
		and hop_pressed == other.hop_pressed \
		and use_item_pressed == other.use_item_pressed \
		and clear_held == other.clear_held \
		and hop_held == other.hop_held \
		and backflip_pressed == other.backflip_pressed
