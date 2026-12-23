## v0.3.8: keeps the launch / loading overlay alive after the Main Menu scene is freed by the
## scene change. The Main Menu hands its LaunchOverlay to the SceneTree root (see
## MainMenu._launch_mode) and attaches this script.
## v0.3.9: the progress bar is now a real DETERMINATE staged bar. The race scene calls
## set_progress(pct, text) before each real build step (and yields frames so the browser paints),
## so the bar fills 15% -> 35% -> 60% -> 80% -> 95% -> 100%.
## Root cause of the v0.3.8 stuck bar: find_child("LaunchProgressBar") used the default owned=true,
## but the overlay's children are built in code and have no owner, so the lookup returned null and
## neither the bar nor the status label was ever updated after the hand-off.
## Second cause: attaching this script with set_script() to the overlay that is already inside the
## tree leaves _process disabled (is_processing() == false), so even correct lookups never ran.
## _ready()/set_progress() now force set_process(true), and stage text is applied immediately.
extends CanvasLayer

var launch_time: float = 0.0
var stage_text: String = ""
var target_progress: float = 15.0
var shown_progress: float = 15.0
var progress_history: Array[float] = []

var _bar: ProgressBar = null
var _status: Label = null
var _dots: Node = null

func _ready() -> void:
	# v0.3.9: a script attached with set_script() to a node already inside the tree does not get
	# _process enabled automatically, so the overlay never updated. Force processing on.
	set_process(true)
	_resolve_nodes()
	if _bar != null:
		shown_progress = maxf(_bar.value, 0.0)
		target_progress = maxf(target_progress, shown_progress)

func _resolve_nodes() -> void:
	# owned=false: children created with add_child() in code are not owned by the overlay.
	if _bar == null:
		_bar = find_child("LaunchProgressBar", true, false) as ProgressBar
	if _status == null:
		_status = find_child("LaunchStatusLabel", true, false) as Label
	if _dots == null:
		_dots = find_child("LaunchDots", true, false)

func _process(delta: float) -> void:
	if not visible:
		return
	_resolve_nodes()
	launch_time += delta
	if _bar != null:
		# Smoothly ease towards the current stage value (never jumps backwards).
		var k: float = 1.0 - exp(-delta * 9.0)
		shown_progress = lerpf(shown_progress, target_progress, k)
		if target_progress - shown_progress < 0.4 or target_progress >= 100.0:
			shown_progress = target_progress
		_bar.value = shown_progress
		_bar.modulate.a = 1.0
	if _dots != null:
		var i: int = 0
		for d: Node in _dots.get_children():
			if d is Label:
				var w: float = 0.5 + 0.5 * sin(launch_time * 5.0 - float(i) * 0.9)
				(d as Label).modulate.a = 0.30 + 0.70 * w
				(d as Label).position.y = -5.0 * w
			i += 1
	if not stage_text.is_empty() and _status != null and _status.text != stage_text:
		_status.text = stage_text

func set_stage(text: String) -> void:
	stage_text = text
	_apply_now()

## v0.3.9: set the staged progress (0..100) and the status text.
func set_progress(pct: float, text: String = "") -> void:
	target_progress = clampf(maxf(pct, target_progress), 0.0, 100.0)
	if progress_history.is_empty() or not is_equal_approx(progress_history[-1], target_progress):
		progress_history.append(target_progress)
	if not text.is_empty():
		stage_text = text
	set_process(true)
	_apply_now()

## Apply the status text immediately (the bar value eases in _process, but snap it if not processing).
func _apply_now() -> void:
	_resolve_nodes()
	if not stage_text.is_empty() and _status != null:
		_status.text = stage_text
	if _bar != null and not is_processing():
		shown_progress = target_progress
		_bar.value = shown_progress

func get_progress() -> float:
	return shown_progress

func get_target_progress() -> float:
	return target_progress

func get_progress_history() -> Array[float]:
	return progress_history.duplicate()
