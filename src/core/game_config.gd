## Shared game constants for Keersy River Race. Single source of truth for all workstreams.
## Change tick rate, network budgets or race structure here; never hardcode duplicate tick rates
## or pass-mark values elsewhere.
class_name GameConfig
extends RefCounted

const APP_NAME: String = "Keersy River Race"
const APP_VERSION: String = "v0.2.0"

## Fixed deterministic simulation rate. Gameplay only ever advances in whole ticks.
const TICK_RATE: int = 60
const TICK_DT: float = 1.0 / 60.0

## Networking (SPEC §11, DEV_PLAN §2.2).
const DEFAULT_PORT: int = 24567
const SNAPSHOT_RATE_HZ: int = 30
const SNAPSHOT_INTERVAL_TICKS: int = TICK_RATE / SNAPSHOT_RATE_HZ
const MAX_LAG_COMP_MS: int = 200
## Snapshots carry the last few inputs so a lost packet is covered by the next one.
const INPUT_REDUNDANCY: int = 3
## Remote interpolation delay in snapshot intervals, and max extrapolation.
const INTERP_DELAY_SNAPSHOTS: float = 2.0
const MAX_EXTRAPOLATION_MS: int = 100
const MAX_PLAYERS: int = 8

## Hard, measurable "no lag" pass mark (Greg, 22 Dec 2026):
## smooth steering, bumping and surfing at 150 ms RTT ping with 2% packet loss.
const PASS_MARK_RTT_MS: int = 150
const PASS_MARK_PACKET_LOSS: float = 0.02

## Race structure (Greg, 22 Dec 2026): river races are point-to-point by default,
## run as 3 timed sections (Section 1 / 2 / 3). Loops are kept for lakes or a log
## flume with a lift (CourseConfig.is_loop).
const DEFAULT_SECTION_COUNT: int = 3

## Seed mixed into course-data hashes so clients and server can verify they run the same river.
const COURSE_HASH_SEED: int = 0x4B525230  # "KRR0"

## Bumped whenever a wire format in src/core changes incompatibly.
const PROTOCOL_VERSION: int = 2

## Default graphics preset: Medium for a locked 60 FPS on Greg's PC (High for Jasper's NVIDIA PC).
const DEFAULT_QUALITY_PRESET: int = 1  # QualitySettings.Preset.MEDIUM

## Converts milliseconds to whole simulation ticks (rounded up).
static func ms_to_ticks(ms: float) -> int:
	return int(ceil(ms / 1000.0 * float(TICK_RATE)))

## Converts a simulation tick count to seconds.
static func ticks_to_seconds(ticks: int) -> float:
	return float(ticks) * TICK_DT
