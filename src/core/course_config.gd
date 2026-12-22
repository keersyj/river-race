## Course layout and race structure (Greg, 22 Dec 2026).
## Default: point-to-point descent divided into 3 timed sections (Section 1 / 2 / 3),
## because rivers flow one way and have waterfalls. Loops (is_loop = true) are saved for
## lakes or a log flume with a lift; on a loop, "sections" are the timed splits of each lap.
## Owned as data by Workstream 4 (src/courses/); read by netcode, vessels and HUD.
class_name CourseConfig
extends Resource

@export var course_id: String = "thames"
@export var display_name: String = "The Thames"
## False = point-to-point (default for rivers). True = closed loop.
@export var is_loop: bool = false
## Number of timed sections (point-to-point) or laps (loop).
@export var section_count: int = GameConfig.DEFAULT_SECTION_COUNT
## Centreline distances (m) where Section 2 and Section 3 start (size = section_count - 1).
## Empty = split the course into equal-length sections.
@export var section_boundaries_s: PackedFloat32Array = PackedFloat32Array()
## Centreline length in metres.
@export var course_length_m: float = 0.0

static func thames_greybox() -> CourseConfig:
	var c: CourseConfig = CourseConfig.new()
	c.course_id = "thames"
	c.display_name = "The Thames"
	c.is_loop = false
	c.section_count = GameConfig.DEFAULT_SECTION_COUNT
	return c

## Returns the 1-based section (1..section_count) for a centreline distance.
func section_for_progress(progress_s: float) -> int:
	var n: int = maxi(section_count, 1)
	if section_boundaries_s.size() == n - 1:
		var sec: int = 1
		for b: float in section_boundaries_s:
			if progress_s >= b:
				sec += 1
		return clampi(sec, 1, n)
	if course_length_m <= 0.0:
		return 1
	return clampi(int(floor(progress_s / course_length_m * float(n))) + 1, 1, n)

## True when progress has reached the finish line of a point-to-point course.
func is_past_finish(progress_s: float) -> bool:
	return (not is_loop) and course_length_m > 0.0 and progress_s >= course_length_m
