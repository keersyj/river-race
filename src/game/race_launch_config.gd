## Shared launch options passed from Main Menu to Thames Race scene.
class_name RaceLaunchConfig
extends RefCounted

enum PlayMode { SOLO, SPLIT_SCREEN, LAN_HOST, LAN_JOIN }

static var play_mode: PlayMode = PlayMode.SOLO
static var p1_vessel_id: String = VesselRoster.LOG_FLUME
static var p2_vessel_id: String = VesselRoster.RUBBER_DUCK
static var lan_ip: String = "127.0.0.1"
static var lan_port: int = GameConfig.DEFAULT_PORT
static var quality_preset: QualitySettings.Preset = QualitySettings.Preset.MEDIUM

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
