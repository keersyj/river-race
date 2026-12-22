## v0.3.8: keeps the launch / loading overlay animating after the Main Menu scene is freed by the
## scene change. The Main Menu hands its LaunchOverlay to the SceneTree root (see
## MainMenu._launch_mode) and attaches this script, so the progress sweep, bobbing dots and the
## stage status text keep updating while the race scene builds itself across several frames.
extends CanvasLayer

var launch_time: float = 0.0
var stage_text: String = ""

func _process(delta: float) -> void:
	if not visible:
		return
	launch_time += delta
	var bar: ProgressBar = find_child("LaunchProgressBar", true, false) as ProgressBar
	if bar != null:
		var t: float = fmod(launch_time * 0.55, 1.0)
		var tri: float = 1.0 - absf(t * 2.0 - 1.0)
		var eased: float = tri * tri * (3.0 - 2.0 * tri)
		bar.value = 6.0 + 94.0 * eased
		bar.modulate.a = 0.82 + 0.18 * sin(launch_time * 3.2)
	var dots: Node = find_child("LaunchDots", true, false)
	if dots != null:
		var i: int = 0
		for d: Node in dots.get_children():
			if d is Label:
				var w: float = 0.5 + 0.5 * sin(launch_time * 5.0 - float(i) * 0.9)
				(d as Label).modulate.a = 0.30 + 0.70 * w
				(d as Label).position.y = -5.0 * w
			i += 1
	if not stage_text.is_empty():
		var st: Label = find_child("LaunchStatusLabel", true, false) as Label
		if st != null and st.text != stage_text:
			st.text = stage_text

func set_stage(text: String) -> void:
	stage_text = text
