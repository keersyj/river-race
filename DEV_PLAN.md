# Keersy River Race: Development Plan

*Written 22 December 2026 by Grok Bot to coordinate a parallel multi-agent dev team. Companion to [SPEC.md](SPEC.md) (design) and [ROADMAP.md](ROADMAP.md) (phases). The design source of truth stays SPEC.md; this plan says **how, in what order and by whom** it gets built.*

## Contents
1. [Engine & Buildability Reality Check](#1-engine--buildability-reality-check)
2. [Dev Team Structure: 5 Parallel Workstreams](#2-dev-team-structure-5-parallel-workstreams)
3. [Sprint-by-Sprint Execution Plan](#3-sprint-by-sprint-execution-plan)
4. [Engineering Standards, Test Gates & Git Workflow](#4-engineering-standards-test-gates--git-workflow)
5. [Decisions Needed from Greg & Jasper](#5-decisions-needed-from-greg--jasper)

---

## 1. Engine & Buildability Reality Check

**Greg's top requirement:** *"It must be no lags in multiplayer and nice and smooth. Do not use a platform or engine that will compromise performance or graphics quality."*

**Engine decision: Godot 4.7.2 is Locked for Sprint 0 (decided by Greg, 22 Dec 2026).** Greg approved Sprint 0 on Godot after reviewing whether Godot 4.7.2 can meet the graphics and smoothness requirements. The comparison below is kept as the record of why Godot was chosen: it is the only engine installed on the dev computer, so the team can compile, test and ship playable Windows builds every sprint. Sprint 0 still checks that the water looks great and that FPS targets are met on both PCs.

**"No lag" pass mark (Greg, 22 Dec 2026):** online play can hide delay, not remove it, so "no lag" is defined as: **smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss**.

### 1.1 What this computer actually has (checked 22 Dec 2026)

| Tool | Status on the dev computer | What it means |
|---|---|---|
| Godot | **Godot 4.7.2.stable** at `/workspace/godot-bin/godot` (`/usr/local/bin/godot` does not exist) | Editor, headless runs, imports and exports all work from the command line |
| Godot Windows export templates | **Installed**: `~/.local/share/godot/export_templates/4.7.2.stable/` has `windows_debug_x86_64.exe` and `windows_release_x86_64.exe` | **Verified:** a test project exported to a Windows x86-64 `.exe` (PE32+) from the command line. Only Windows templates are installed (no Linux/macOS/web templates, which the game does not need) |
| GPU / Vulkan | **No GPU** (`/dev/dri` absent, no `nvidia-smi`, no Vulkan ICD). Godot's Vulkan/Forward+ renderer fails to start (`VK_KHR_surface not found`) and falls back to OpenGL 3 | Forward+ (Vulkan / D3D12) **cannot be rendered or benchmarked here** |
| Software 3D rendering | **Mesa llvmpipe** (CPU) under `xvfb-run`, OpenGL 4.5 Compatibility renderer | **Verified:** a 3D scene rendered and saved a PNG screenshot. Good for checking layout, water look at a basic level and UI. **Not** valid for FPS numbers or for judging Forward+ shader features |
| Headless mode | `godot --headless` | Physics, simulation, flow-field determinism and multi-process UDP netcode tests run without any display |
| `xvfb-run` | Installed | Virtual display for screenshot capture |
| Rust | `cargo` / `rustc` 1.85.1 installed (no `rustup`, so no Windows cross-compile target) | Enough for helper tools, not a game engine (Bevy was not recommended in SPEC §10.3) |
| C / C++ | `gcc` 14.2 present; **`g++`, `cmake` and MinGW cross-compiler not installed**; no Wine | Cannot compile C++ game projects or run Windows `.exe` files here |
| .NET | **Not installed** | Cannot compile C# here |
| Unity / Unity Hub | **Not installed** (and needs a licence sign-in) | Cannot compile or export Unity projects here |
| Unreal Engine | **Not installed** (50+ GB, GPU needed) | Cannot compile or export UE5 projects here |
| CPU / RAM | 8 vCPU Intel Xeon, 15 GB RAM | Fine for headless tests, exports and several parallel Godot test processes |

### 1.2 What this means per engine

| Capability | **Option A: Godot 4.7.2** | **Option B: Unity 6 (URP + FishNet)** | **Option C: Unreal Engine 5** |
|---|---|---|---|
| Write game code here | Yes (GDScript, text `.tscn`/`.tres` scenes, GLSL-style shaders) | Yes, as C# source and shader text, but untested | Yes, as C++/Blueprint source text, but untested |
| Compile / import project here | **Yes** | No (needs Unity Editor + licence on Jasper's PC) | No (needs UE5 on Jasper's PC) |
| Automated headless physics / netcode tests here | **Yes** | No | No |
| 3D screenshots here | **Yes**, via software OpenGL (Compatibility renderer) | No | No |
| Export playable Windows `.exe` here | **Yes, verified** | No | No |
| Measure 120 FPS / 60 FPS budgets | Only on the real PCs (Jasper's and Greg's); this computer has no GPU | Only on the real PCs | Only on the real PCs |
| Playtest a Windows build | Greg and Jasper run the `.zip` on their Windows PCs | Greg/Jasper build and run in Unity on Jasper's PC | Greg/Jasper build and run on Jasper's PC |

### 1.3 Option A: Godot 4.7.2 (3D Forward+ / Vulkan / D3D12 + custom water shaders + built-in ENet UDP)
**Ready to build and ship on this computer today.**

- **Graphics:** Godot 4's Forward+ renderer gives full 3D PBR and stylised shading, custom shaders (Godot's shader language compiles to GLSL/SPIR-V), GPU particles, SSAO/SSIL, volumetric fog, glow, screen-space reflections (SSR), depth and screen textures (for refraction and shoreline foam) and MSAA/TAA/FSR upscaling. That covers the stylised Mario-Kart-style water in SPEC §9: animated flow normal maps, shoreline and rapid foam, per-boat wakes, refraction/Fresnel, spray and mist.
- **Honest trade-offs:** Godot has no built-in planar or ray-traced reflections and fewer ready-made high-end water/VFX tools than Unity URP/HDRP or UE5, so the team hand-builds the water shader and effects. The "Ultra" preset's highest-quality reflections would be SSR plus reflection probes. For a **stylised** arcade look this is not expected to be a visible compromise, but Sprint 0 must prove the water looks great.
- **Performance presets:** one codebase, four quality presets (Low / Medium / High / Ultra, SPEC §9.2), with the target of 120 FPS on High/Ultra on Jasper's NVIDIA Asus V16 and a locked 60 FPS on Medium/Low on Greg's PC. Presets change visuals only, never physics or networking.
- **Networking:** built-in low-latency **ENet over UDP** (`ENetMultiplayerPeer`) with separate reliable and unreliable channels. Godot has no ready-made prediction stack, so the team writes client-side prediction, reconciliation, interpolation and lag compensation itself (SPEC §11). That work is needed in Unity too (FishNet helps, but vehicle prediction is still custom).
- **Physics:** custom arcade vessel motion on a fixed 60 Hz tick with a deterministic flow field, not Godot's rigid-body engine (which is not deterministic across machines). The same approach applies in every engine.
- **Familiarity:** Jasper and Greg already build Whiteboard World in Godot 4.7, with Windows `.zip` builds shipped from this same computer.
- **Delivery speed:** the dev team can compile, run automated headless physics/netcode tests, capture screenshots and ship playable Windows `.zip` builds every sprint without waiting on anyone's PC.

### 1.4 Option B: Unity 6 (URP + FishNet UDP)
**The spec's original top pick, but it cannot be compiled or exported on this Linux computer** without the Unity Editor and a licence on Jasper's PC.
- URP is excellent for stylised water (Shader Graph, VFX Graph), scales down well to weaker PCs, and FishNet is a proven UDP networking library.
- The dev team could generate C# source, shaders and project scaffolding here, but **Greg or Jasper would need to open, compile, test and build every change inside the Unity Editor on Jasper's PC**. Automated tests, screenshots and sprint builds would depend on that manual step, which slows a parallel agent team considerably.

### 1.5 Option C: Unreal Engine 5 (C++ / Blueprints)
- Highest photorealistic graphics ceiling and built-in replication.
- **Cannot be compiled or exported on this Linux computer** (50+ GB install, GPU needed), and it is heavy to tune for a locked 60 FPS on Greg's non-gaming PC. Steepest learning curve for the family team.

### 1.6 Decision
**Option A (Godot 4.7.2, Forward+) is Locked for Sprint 0 (decided by Greg, 22 Dec 2026).** Sprint 0 ("First Splash") still checks the quality bar the spec asked for: if the Godot Sprint 0 build does not look stunning or hold the FPS targets on both PCs, Greg and Jasper can revisit the engine before Sprint 1. The simulation and networking rules in SPEC §11 are the same whichever engine wins.

---

## 2. Dev Team Structure: 5 Parallel Workstreams

Five agents work in parallel, each owning its own folders so they never edit the same files. Folder names are for Godot 4.7.2 (locked for Sprint 0).

### 2.0 Shared foundations (set up once, at the start of Sprint 0, before parallel work)
Owned by the **lead/integrator agent** (Workstream 4 coordinates):
- Godot project skeleton: `project.godot` (Forward+ renderer, 60 Hz physics tick, input map), `export_presets.cfg` (Windows Desktop), folder layout.
- **Shared contracts** in `src/core/`: vessel state struct, input command struct, the `FlowField` query interface (position + tick → current vector + surface height), the event/tick scheduler interface, collision/hit event types, and quality-preset settings. Workstreams code against these interfaces, using stubs until the real implementation lands.
- Test runner script `tests/run_all.sh` (headless Godot test scenes + result summary) and build script `tools/build_windows.sh` (export + package `.zip` + checksums).
- Shared folders `src/core/`, `project.godot`, `tools/` are changed only through the integrator, or by agreement in the merge request.

### 2.1 Workstream 1: River Engine, Spline Flow-Field & 3D Water Visuals
**Folders:** `src/river/`, `shaders/`
- Deterministic **spline river generator**: centreline spline, width, banks, depth, checkpoints, start/finish.
- **Bend-current flow field**: fast outer-bend current vs slow inner-bend slack water and eddies (key to The Thames), downstream base flow, rapids turbulence, eddy lines; evaluated from position + tick only, never frame time.
- Flow-field debug overlay (current arrows) and a course-data hash for version checks when joining.
- **Stylised 3D water shader**: depth colour, animated flow normals, shoreline/rapid foam, refraction, Fresnel, reflections per preset, per-vessel wakes and bow waves, spray/mist particles.
- Quality presets Low / Medium / High / Ultra for water and effects, plus shader pre-caching to avoid first-race hitches.
- Cosmetic water detail (ripples, spray, reflections) only reacts to gameplay; it never drives it. **Wakes are the exception and are real gameplay** *(Greg)*: deterministic, surfable V-wakes give a speed boost, and crossing a wake sideways nudges roll/stability (SPEC §3.6.1). Workstream 1 owns the gameplay wake model (from vessel position, heading, speed and Mass) together with Workstream 3.
- **Point-to-point river layout:** spline from an upstream start to a downstream finish with two section gates (Section 1 / Section 2 / Finish), supporting 3 timed sections (SPEC §2.2).

### 2.2 Workstream 2: Zero-Lag Authoritative UDP Netcode
**Folder:** `src/net/`
- Fixed 60 Hz simulation tick; authoritative host or dedicated server over **ENet UDP**; reliable channel for lobby/start/items/results, unreliable sequenced for inputs/snapshots.
- Input packets at 60 Hz with the last 2–3 inputs repeated; snapshots at 30 Hz (20–60 configurable), quantised to stay under **100 kbps per player**.
- **Client-side prediction + server reconciliation** for your own vessel, with small corrections smoothed visually.
- **Remote vessel interpolation** (≈2 snapshot intervals delay, brief extrapolation ≤100 ms).
- **Boat-to-boat bumping** *(Greg)*: rivals are drawn in the past (about 165 ms / ~2.5 m at 100 ms ping and 15 m/s), so bumps use **soft water-cushion separation** plus **server-authoritative, mass-weighted bump impulses** computed from true server positions, with lag-compensated ram checks (SPEC §3.7). **2-boat ramming is a Sprint 0 test requirement.**
- **Lag-compensated** hooks, anchors and item hits (server rewind ≤200 ms, fairness cap above 250 ms ping).
- **Server-scheduled** events announced ahead of time: shark lunges, iceberg calving, bore waves, dam releases, Thames tide changes.
- **Capsize sync:** server-authoritative capsize state, tick-stamped capsize events with a recovery end tick, remaining recovery ticks in snapshots, so every client plays the same climb-back animation and nobody skips it.
- Lobby, invite codes, disconnect → bot takeover, reconnect with session token.
- **Network simulator and test harness**: artificial ping (50/100/150/200/300 ms), jitter, packet loss (1–10%); headless multi-process races that check corrections, desyncs and finish-order agreement. **Pass-mark run: 150 ms RTT + 2% packet loss**, checking smooth steering, bumping and surfing.

### 2.3 Workstream 3: Vessels, Obstacles & Power-Ups
**Folders:** `src/vessels/`, `src/obstacles/`, `src/items/`
- Vessel physics and stat profiles for all **13 vessels** in SPEC §4.2, using **Greg's 4 key attributes: Stability (capsize resistance), Straight-line speed, Manoeuvrability, Mass (collisions/bumps)**, including the rebalanced **Kayak** (Manoeuvrability 5, Stability 2, Mass 1) and buffed **Inflatable Flamingo Float** (Stability 4): Greg's Log Flume, Giant SUP, Kayak and Surfboard; the **basic starter vessels Rubber Duck, Lilo and Rubber Ring** *(Greg)*; plus Whitewater Raft, Jet Ski, Inflatable Flamingo Float, Outrigger Canoe, Airboat and Barrel / Tin Tub.
- Arcade handling: paddle, steer, carve/drift mini-turbo, hop, boost; **Mass-weighted collisions and bumps** with soft water-cushion separation.
- **Capsizing, the main delay risk** *(Greg, 22 Dec 2026)*: per-vessel tilt/balance simulation with a capsize threshold set by the Stability stat; tilt/wobble telegraphing and counter-lean/counter-steer saves; capsize flip and the cheeky climb-back-on-board recovery animation (~2–3 s by vessel size), drifting with the current, controls locked until it ends, brief post-recovery invulnerability (SPEC §3.5).
- Obstacles: whirlpools with rim-slingshot boost, rapids, submerged boulders, slalom poles/gates with combo boost (downstream gates in races; upstream gates only in Slalom Challenge mode), sharks (telegraphed lunges), icebergs (drifting, calving surges, ice shelves), **Thames sewage slicks and floating poop** *(Greg)*, waterfalls, hippos/crocs, beaver dams, locks, sandbars.
- All **14 power-ups** with position-weighted item buoys: Greg's Outboard Motor, Paddles, Paddle Team, Hook, Anchor, Wind Gust and Bore Wave, plus Buoy Mine, Seaweed Tangle, Life Preserver Shield, Kraken Tentacle, Dam Release, Shark Bait and Fog Horn.
- All gameplay logic is deterministic per tick and server-authoritative, using Workstream 1's flow-field interface and Workstream 2's tick/event interfaces.

### 2.4 Workstream 4: Courses, HUD/UI, Modes & QA/Packaging
**Folders:** `src/courses/`, `src/ui/`, `tests/`, `tools/`; build output goes to `build/` (git-ignored)
- The **8 real-river courses** in 2 cups: Great Rivers Cup (The Thames, Orange River, Zambezi, Colorado) and World Waters Cup (River Severn, Amazon, Yukon / Glacier Fjord, Timber Flume). Places obstacle and flow zones from Workstreams 1 and 3 along each spline.
- Screens: title, lobby, vessel select (with stat bars, including Stability / capsize resistance), course select, race HUD (position, section "2/3", section splits, timer, item slot, minimap, ping icon, optional tilt/balance indicator), results/podium; the Thames poop **Blooper-style screen splatter**.
- Modes: Grand Prix, VS Race, Time Trial with ghosts, Slalom Challenge, Free River / Battle.
- **Split-screen** for 2 players on one PC, built early (no networking needed, instant couch fun) *(Greg)*.
- Point-to-point race flow in 3 timed sections (Section 1 / Section 2 / Finish) with section gates and split times.
- AI bots.
- **QA:** the automated test suite, frame-time benchmark scenes, screenshot capture, Windows `.zip` packaging, release notes, and integration merges to `main`.

### 2.5 Workstream 5: 3D Models, Animation & Sound *(new, from Greg's review)*
**Folders:** `assets/models/`, `assets/anim/`, `assets/audio/`, `src/audio/`
Greg's review pointed out that nobody was assigned the 3D models, animation or sound, which may be the **largest job**. This workstream owns:
- **Vessel models** for all 13 vessels (starting with the first-playtest boats: Log Flume, Rubber Duck, Kayak), with LODs for split-screen and lower presets.
- **Racer characters** and animations: paddling, leaning/wobbling, the tilt telegraph, the **capsize and climb-back-on-board animation** (~2–3 s, per-vessel variations), celebrations.
- **Sharks**: model, fin telegraph, lunge/chomp and scare-off animations.
- **River props and obstacles**: banks, bridges, buoys, slalom poles, whirlpool visuals, icebergs, Thames sewage/poop, hippos and crocs, and course scenery per real river.
- **Audio**: water and SFX (rushing water, paddles, bumps, capsizes, shark theme), music per biome, commentator.
- Placeholder/greybox assets are fine in Sprint 0; final stylised assets arrive with each content phase. Until dedicated art exists, the team uses simple procedural/low-poly models and free, licence-safe sound placeholders, tracked in an asset list.

### 2.6 Ownership map

| Path | Owner |
|---|---|
| `src/core/`, `project.godot`, `tools/` | Integrator (changes agreed in merge request) |
| `src/river/`, `shaders/` | Workstream 1 |
| `src/net/` | Workstream 2 |
| `src/vessels/`, `src/obstacles/`, `src/items/` | Workstream 3 |
| `src/courses/`, `src/ui/`, `tests/`, `build/` output | Workstream 4 |
| `assets/models/`, `assets/anim/`, `assets/audio/`, `src/audio/` | Workstream 5 (3D Models, Animation & Sound) |
| `SPEC.md`, `ROADMAP.md`, `DEV_PLAN.md`, `README.md` | Product manager / Greg & Jasper |

Cross-workstream needs go through the shared interfaces in `src/core/`. If an interface must change, the requester proposes it and the integrator merges it.

---

## 3. Sprint-by-Sprint Execution Plan

Each sprint ends with a **verified playable Windows `.zip` build + screenshots + test report** for Greg and Jasper before the next sprint starts.

### Sprint 0: Playable Vertical Slice ("First Splash")
**Goal:** prove that the river feels great, looks good, and that two players can race, bump and surf smoothly. **Engine: Godot 4.7.2, locked for Sprint 0 (decided by Greg, 22 Dec 2026).** Sprint 0 also checks the water look and FPS on both PCs (§1.6).

| Workstream | Sprint 0 deliverables |
|---|---|
| Integrator | Project skeleton, shared contracts, test runner, Windows build script |
| 1 River & Water | 3D greybox **point-to-point** river generated from a spline with two section gates; live bend-current flow field with debug arrows; first stylised water shader (depth colour, flow normals, foam, simple wakes); gameplay V-wakes (surf boost, sideways roll nudge); Low/Medium/High presets |
| 2 Netcode | 2-player LAN/UDP race: authoritative host, 60 Hz tick, client prediction + reconciliation, remote interpolation; network simulator; automated headless 2-client test at 0 ms and at the pass mark, **150 ms RTT + 2% packet loss**; **2-boat ramming test** (head-on, side-by-side, rear-end; heavy vs light) with soft water-cushion separation and server-authoritative mass-weighted bump impulses |
| 3 Vessels | **Log Flume** playable (4 attributes: Stability, Straight-line speed, Manoeuvrability, Mass): paddle, steer, carve/drift mini-turbo, hop, bank collisions; basic capsize + climb-back recovery if time allows; basic handling for the Rubber Duck starter vessel if time allows |
| 4 Courses/UI/QA | **The Thames greybox**, point-to-point in 3 timed sections: big sweeping London bends with current differences, start, section gates, finish, checkpoints; minimal HUD (section, timer, speed); **2-player split-screen** if time allows; screenshot capture; first Windows `.zip` |
| 5 Art & Sound | Greybox/placeholder models for the Log Flume and a racer, basic water and paddle sounds; asset list for vessels, racer + climb-back animation, sharks, river props and SFX |

**Done when:** Greg and Jasper each run `KeersyRiverRace-sprint0-windows.zip` on their PCs and race 2-player on LAN, including bumping/ramming; steering, bumping and surfing are smooth at the pass mark of **150 ms RTT ping with 2% packet loss** in the automated test and in play; FPS is logged on both PCs; screenshots show the water look. Greg and Jasper confirm Godot continues (or ask to revisit Unity).

### Sprint 1: First Playtest Milestone + Split-Screen
**Greg's review (22 Dec 2026):** *"I'd aim for 1 river, 3 boats, 4 items and sharks, then playtest."* Keep this milestone tight, then playtest before expanding to the full roster.
- **1 river: The Thames**, point-to-point in 3 timed sections, with bend currents, Thames sewage slicks and floating poop.
- **3 boats: Log Flume, Rubber Duck, Kayak**, with Greg's 4 attributes and capsizing as the main delay risk (Stability-based thresholds, tilt telegraphing and saves, climb-back-on-board recovery).
- **4 items:** Outboard Motor, Paddles, Hook onto another boat, Anchor for an opponent (proposed pick from Greg's power-ups; Greg and Jasper can swap), from item buoys with position-weighted roulette.
- **Sharks:** fin telegraph, server-scheduled lunge/chomp, dodge and counter.
- **Split-screen moved earlier** *(Greg)*: 2-player split-screen on one PC, no networking needed, instant couch fun.
- **Boat bumping** tuned from Sprint 0 ramming tests; gameplay wakes surfable.
- **Art & Sound (Workstream 5):** first stylised models for the 3 boats, racer with climb-back animation, shark model and animations, Thames props, core SFX.
- **Done when:** Greg and Jasper playtest The Thames with 3 boats, 4 items and sharks, in split-screen and 2-player LAN at the 150 ms RTT + 2% loss pass mark, and give feedback before Sprint 2 starts.

### Sprint 2: Great Rivers Cup & Local Play
- **Vessels:** add Giant SUP, Surfboard, Lilo, Rubber Ring (and others as playtests justify), vessel select with the 4 attribute bars.
- **Obstacles:** rapids, whirlpools with rim-slingshot boost, downstream slalom gates with combo boost (upstream gates only in Slalom Challenge), waterfalls with air tricks, Thames hazards polished.
- **Power-ups:** Paddle Team, Wind Gust, Bore Wave, plus a few extras as needed.
- **Courses:** the rest of the Great Rivers Cup: Orange River (braided channels, boulder gardens), **Zambezi** (rapids, Victoria-Falls-style plunge drop, **hippos and crocs**), Colorado (canyon bends, standing waves, whirlpools, split channels).
- **Modes:** Grand Prix cup, VS Race, Time Trial with ghosts, Slalom Challenge; AI bots; 4-player split-screen later.
- **Done when:** the Great Rivers Cup is playable start to finish on one PC (split-screen) and on LAN.

### Sprint 3: World Waters Cup & Polish
- **Vessels:** remaining vessels, **13 in total**.
- **Power-ups:** remaining power-ups, **14 in total**.
- **Courses:** World Waters Cup: River Severn (bore-wave surfing), Amazon, **Yukon / Glacier Fjord with drifting and calving icebergs**, Timber Flume.
- **Polish:** full stylised water and VFX, all four quality presets, final 3D models and animations, audio/music/shark theme, menus, results and podium, accessibility options.
- **Done when:** all 8 courses and the full roster are playable locally and on LAN in a polished build.

### Sprint 4: Online Play (dedicated phase)
**Greg's review:** online play should be its own phase.
- Internet play via hosted listen server with invite codes, relay/NAT punch-through.
- Lag compensation tuned for hooks, anchors, item hits and ramming over the internet.
- **Dedicated cloud server** deployment, region choice, ping indicator; reconnect and bot takeover.
- Online tested against the pass mark (**smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss**) and graceful degradation beyond it.
- **Done when:** **v1.0-beta** Windows build released for friends and family playtesting online.

---

## 4. Engineering Standards, Test Gates & Git Workflow

### 4.1 Git workflow
1. `main` is always buildable and tested. Nobody commits half-finished work straight to `main`.
2. Each workstream works on its own feature branch: `ws1-river/<topic>`, `ws2-net/<topic>`, `ws3-gameplay/<topic>`, `ws4-courses/<topic>`, `ws5-art/<topic>`.
3. Before merging, the branch runs the automated headless test suite and benchmarks (`tests/run_all.sh`) and must pass.
4. The integrator merges into `main` in a fixed order at integration points (at least daily during a sprint), resolving interface conflicts through `src/core/`.
5. Keep commits small and descriptive; builds (`.exe`, `.pck`, `.zip`) stay out of git (already in `.gitignore`) and are shared as release files or downloads.
6. Pushes go to `keersyj/river-race`.

### 4.2 Hard performance budgets (SPEC §10.5 and §11.9)

| Metric | Budget |
|---|---|
| Frame rate, Greg's PC (Medium/Low) | **60 FPS minimum** (never below 55) |
| Frame rate, Jasper's NVIDIA PC (High/Ultra, 1920×1200) | **120 FPS** typical, never below 90 |
| Frame-time hitches | No hitch over 33 ms during a race |
| Simulation tick | Fixed 60 Hz on server and clients |
| Bandwidth | **< 100 kbps per player** downstream at 30 Hz snapshots |
| Network smoothness ("no lag" pass mark) | **Smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss**; still smooth at 5% loss |
| Load time into a race | ≤ 10 s |
| Memory | ≤ 4 GB RAM on Low preset |

FPS budgets can only be measured on Greg's and Jasper's real PCs, because the dev computer has no GPU. Every build therefore ships with a built-in benchmark/FPS logger and a short "how to report your FPS" note.

### 4.3 Test gates (all must pass before a sprint is called done)
- **Unit/simulation tests (headless):** flow-field determinism (same inputs → same outputs, same hash on repeat runs), vessel motion sanity, item effects, obstacle triggers, capsize thresholds per Stability rating and recovery timing (controls unlocked only at the recovery end tick).
- **Netcode tests (headless, multiple processes):** 2–8 clients race, ram and surf wakes with the network simulator at 0/100/150/200 ms RTT and 0/2/5% loss; the pass-mark run is **150 ms RTT + 2% packet loss**; assert bounded corrections, no desync, fair mass-weighted bumps, identical finish order on server and clients.
- **2-boat ramming test (Sprint 0 onwards):** head-on, side-by-side and rear-end rams between heavy and light vessels, with and without simulated lag; assert the server decides the bump, Mass weighting is correct, and clients show no visible snap.
- **Screenshot check:** capture fixed camera shots of each course and preset-equivalent settings via `xvfb-run` software rendering; review for broken materials, layout and UI. (These shots use the Compatibility renderer, so Forward+ visuals are confirmed on the real PCs.)
- **Windows export check:** export succeeds with no errors; the `.zip` contains the `.exe` (and `.pck` if not embedded), a README with controls, and a checksum.
- **Human playtest:** Greg and Jasper race the build on their PCs and report feel, lag and FPS.

### 4.4 Milestone delivery rule
**Every playable milestone gets a verified Windows `.zip` build + screenshots before moving to the next sprint.** No sprint starts until the previous sprint's build has been delivered and reviewed.

### 4.5 Coding standards
- GDScript with static typing; deterministic simulation stepped only in the fixed physics tick.
- Gameplay never reads frame time, random global state or visual-only data; use seeded RNGs owned by the server.
- Purely cosmetic visual effects never affect gameplay, so quality presets stay fair. Gameplay wakes are simulated deterministically, separate from their visuals (SPEC §3.6.1).
- Keep simulation, networking and presentation separate so each workstream can test its part headlessly.

---

## 5. Decisions Needed from Greg & Jasper
1. ~~**Engine:**~~ **Decided:** **Godot 4.7.2, locked for Sprint 0** (Greg, 22 Dec 2026). Sprint 0 still checks water look and FPS on both PCs.
2. **Starter vessels:** confirm Rubber Duck, Lilo and Rubber Ring are available from the start (unlocked by default) alongside the 4 core vessels.
3. **First playtest items:** confirm the proposed 4 items (Outboard Motor, Paddles, Hook onto another boat, Anchor for an opponent).
4. **Art & sound sourcing:** how Workstream 5 gets 3D models, animations and sounds (procedural/low-poly made by the team, free licence-safe assets, or commissioned art).
5. **Online hosting:** later, choose where dedicated servers run (Sprint 4, the dedicated online phase).
