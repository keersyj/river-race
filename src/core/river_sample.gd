## Result of RiverFlowField.sample_at(pos). Pure data: depends only on position (+ course data),
## never on frame time, so every client and the server compute identical values.
## Produced by Workstream 1 (src/river/); consumed by vessels, obstacles, items, netcode and courses.
class_name RiverSample
extends RefCounted

## True when the sampled position lies between the river banks.
var in_river: bool = false
## World-space water surface height (metres) at the sample.
var water_height: float = 0.0
## Water current velocity (m/s, world space, mostly horizontal).
var flow_velocity: Vector3 = Vector3.ZERO
## 0 = calm, 1 = violent rapids.
var turbulence: float = 0.0
## Horizontal distance (m) to the nearest bank; negative if outside the river.
var bank_distance: float = 0.0
## Lateral position across the channel: -1 = left bank, 0 = centreline, +1 = right bank.
var signed_lateral: float = 0.0
## Distance (m) along the river centreline spline from the start (race progress).
var progress_s: float = 0.0
## Signed bend curvature (1/m). Positive = centreline turning left, negative = turning right.
## Outer bend = fast flow, inner bend = slack water / eddy (key for The Thames).
var curvature: float = 0.0
## Nearest point on the centreline (world space).
var nearest_center: Vector3 = Vector3.ZERO
## Unit downstream direction of the centreline at nearest_center.
var tangent: Vector3 = Vector3.FORWARD
## 0 = deep channel, 1 = shallow side shoal/sandbar (slow current + hull bottom drag).
var shallow_factor: float = 0.0

## Returns a field-by-field copy.
func duplicate_sample() -> RiverSample:
	var s: RiverSample = RiverSample.new()
	s.in_river = in_river
	s.water_height = water_height
	s.flow_velocity = flow_velocity
	s.turbulence = turbulence
	s.bank_distance = bank_distance
	s.signed_lateral = signed_lateral
	s.progress_s = progress_s
	s.curvature = curvature
	s.nearest_center = nearest_center
	s.tangent = tangent
	s.shallow_factor = shallow_factor
	return s

## Signed lateral offset of a world position relative to the centreline, in metres
## (negative = left of centre when looking downstream).
func lateral_offset_m(pos: Vector3) -> float:
	var right: Vector3 = Vector3.UP.cross(tangent).normalized()
	var d: Vector3 = pos - nearest_center
	return Vector3(d.x, 0.0, d.z).dot(right)
