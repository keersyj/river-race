## Gameplay effect of vessel wakes at one position (Greg, 22 Dec 2026: wakes are REAL
## gameplay, not cosmetic). Returned by WakeField.sample_wake().
class_name WakeSample
extends RefCounted

## True if the position is inside any vessel's wake.
var in_wake: bool = false
## Peer that made the strongest wake here (-1 if none).
var source_peer_id: int = -1
## 0..1 strength of the wake at this point (fades with age and distance behind the source).
var strength: float = 0.0
## Surf boost (m/s added to target speed) when riding the wake roughly in line with it,
## already scaled by the surfing vessel's wave_bonus.
var surf_boost: float = 0.0
## Roll-rate nudge (rad/s) when crossing the wake sideways; scaled down by Stability.
var roll_nudge: float = 0.0
## Direction the wake crest runs (unit, horizontal), i.e. the source vessel's heading when made.
var wake_direction: Vector3 = Vector3.FORWARD
## Angle (rad, 0..PI/2) between the sampling vessel's heading and the wake direction.
var crossing_angle: float = 0.0
