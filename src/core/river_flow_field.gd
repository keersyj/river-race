## Shared interface for the deterministic river flow field (DEV_PLAN §2.0).
## Workstream 1 implements it in src/river/ (e.g. SplineRiverFlowField extends RiverFlowField).
## Everyone else (vessels, obstacles, items, netcode, courses) only calls these methods.
## Contract: sample_at() is a pure function of position and course data; sample_at_tick()
## may additionally depend on the simulation tick for scheduled events (tides, dam releases).
## Neither may read frame time or unseeded randomness.
## Wakes are gameplay (Greg, 22 Dec 2026): vessel wakes are NOT part of the flow field;
## they come from WakeField (src/core/wake_field.gd), which is also deterministic.
class_name RiverFlowField
extends RefCounted

## Samples the river at a world position for the current state.
func sample_at(_pos: Vector3) -> RiverSample:
	# Base implementation: calm, flat water. Subclasses in src/river/ override this.
	var r: RiverSample = RiverSample.new()
	r.in_river = true
	return r

## Samples the river at a world position on a specific simulation tick.
## Default ignores the tick; override for time-varying rivers.
func sample_at_tick(pos: Vector3, _tick: int) -> RiverSample:
	return sample_at(pos)

## Fast local sample near a known centreline arc-length hint s_hint (v0.4.3).
## Must return the exact same RiverSample as sample_at_tick(pos, tick) (or sample_at when tick < 0).
func sample_at_near_s(pos: Vector3, _s_hint: float, tick: int = -1) -> RiverSample:
	return sample_at_tick(pos, tick) if tick >= 0 else sample_at(pos)

## Total centreline length in metres (start to finish for point-to-point; one lap for loops).
func get_length() -> float:
	return 0.0

## True if the course centreline is a closed loop (lakes / log flume with a lift).
func is_loop() -> bool:
	return false

## Stable hash of the course data, mixed with GameConfig.COURSE_HASH_SEED,
## exchanged when joining so mismatched course versions are rejected.
func course_hash() -> int:
	return GameConfig.COURSE_HASH_SEED
