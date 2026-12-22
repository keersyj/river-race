## Placeholder main menu so the project boots cleanly (Sprint 0 foundation).
## Workstream 4 replaces this with the full title / lobby / vessel select / HUD.
extends Control

@onready var _title: Label = $Center/Box/Title
@onready var _version: Label = $Center/Box/Version
@onready var _info: Label = $Center/Box/Info

func _ready() -> void:
	_title.text = GameConfig.APP_NAME
	_version.text = GameConfig.APP_VERSION
	_info.text = "Sprint 0 foundation ready  |  %d Hz tick  |  point-to-point, %d sections  |  pass mark: %d ms RTT + %.0f%% loss" % [
		GameConfig.TICK_RATE, GameConfig.DEFAULT_SECTION_COUNT,
		GameConfig.PASS_MARK_RTT_MS, GameConfig.PASS_MARK_PACKET_LOSS * 100.0]

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		get_tree().quit()
