## Shared launch options passed from Main Menu to Race scene.
class_name RaceLaunchConfig
extends RefCounted

enum PlayMode { SOLO, SPLIT_SCREEN, LAN_HOST, LAN_JOIN }

## v0.2.1 camera views.
enum CameraMode { CHASE = 0, PILOT_POV = 1, WIDE = 2 }

## v0.3.0 selectable courses.
const COURSE_THAMES: String = "thames"
const COURSE_ZAMBEZI: String = "zambezi"
const COURSE_MOUNTAIN: String = "mountain"

static func camera_mode_name(mode: int) -> String:
	match mode:
		CameraMode.PILOT_POV: return "PILOT POV"
		CameraMode.WIDE: return "WIDE"
		_: return "CHASE"

static func course_display_name(cid: String) -> String:
	match cid:
		COURSE_ZAMBEZI: return "Zambezi Gorge"
		COURSE_MOUNTAIN: return "Mountain Torrent"
		_: return "The Thames"

static var play_mode: PlayMode = PlayMode.SOLO
static var course_id: String = COURSE_THAMES
static var p1_vessel_id: String = VesselRoster.LOG_FLUME
static var p2_vessel_id: String = VesselRoster.RUBBER_DUCK
static var lan_ip: String = "127.0.0.1"
static var lan_port: int = GameConfig.DEFAULT_PORT
static var quality_preset: QualitySettings.Preset = QualitySettings.Preset.MEDIUM
static var quality_user_selected: bool = false

static func ensure_default_quality() -> QualitySettings.Preset:
	if not quality_user_selected:
		quality_preset = QualitySettings.default_preset()
	return quality_preset
## Default camera view chosen on the Main Menu (applied to P1 and P2 at race start).
static var camera_mode: CameraMode = CameraMode.CHASE

static func get_local_lan_ips() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for addr: String in IP.get_local_addresses():
		if addr.contains(":"):
			continue
		if addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		out.append(addr)
	if out.is_empty():
		out.append("127.0.0.1")
	return out
