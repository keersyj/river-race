# Keersy River Race Roadmap

*Last updated: 22 December 2026. Kept by Grok Bot, acting as product manager. Updated with Greg's design and production review (22 Dec 2026).*

## Vision
Keersy River Race is a fun, fast and fair multiplayer river racing game for Jasper, Greg, family and friends. Three things guide every phase:
1. **Smooth above all.** Instant steering, and remote boats that glide. *(Greg, 22 Dec 2026)* The pass mark for "no lag": **smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss**.
2. **Stunning but scalable graphics.** Beautiful stylised water on powerful GPUs, and a solid 60 FPS on ordinary PCs. *(Greg, 22 Dec 2026)*
3. **Fun first.** Each phase ends with a playable build that Jasper and Greg race against each other.

**Engine: Godot 4.7.2, locked for Sprint 0** (decided by Greg, 22 Dec 2026).

**Race format:** river races are **point-to-point downriver in 3 timed sections** (Section 1 / Section 2 / Finish), because rivers flow one way and have waterfalls. Loops are reserved for lakes or a log flume with a lift hill. *(Greg, 22 Dec 2026)*

**Vessel attributes:** **Stability** (capsize resistance), **Straight-line speed**, **Manoeuvrability** and **Mass** (collisions/bumps). *(Greg, 22 Dec 2026)*

The full design is in [SPEC.md](SPEC.md).

The step-by-step build schedule, workstreams and test gates are in [DEV_PLAN.md](DEV_PLAN.md).

Roadmap order after Greg's review: a tight first playtest, **split-screen early**, the old oversized Phase 2 split into smaller phases, **online play as its own phase**, and a dedicated **3D Models, Animation & Sound** workstream running through every phase.

## Phase 0: Sprint 0 "First Splash" (greybox Thames, physics, LAN, ramming)
Goal: prove the game feels great and runs smoothly before building content.
- [x] Title chosen: **Keersy River Race** (22 December 2026).
- [x] **Engine locked: Godot 4.7.2 for Sprint 0** (decided by Greg, 22 Dec 2026). Sprint 0 Godot foundation committed.
- [ ] Greg and Jasper review the rest of the spec.
- [ ] Greybox **point-to-point** Thames from a spline: banks, start, two section gates, finish, checkpoints, big London bends with outer/inner currents.
- [ ] Shared deterministic **flow-field** (downstream current, bend currents, surface height) with a debug overlay of current arrows.
- [ ] **Gameplay wakes**: surfable V-wakes (speed boost); crossing a wake sideways nudges roll/stability.
- [ ] Log Flume with arcade handling: paddle, steer, carve/drift mini-turbo, hop; rated on the 4 attributes.
- [ ] Basic **capsize** check and climb-back-on-board recovery on the Log Flume, to test the feel early. *(Greg)*
- [ ] Fixed 60 Hz simulation.
- [ ] **LAN two-player** race: authoritative host, UDP (ENet), client prediction and reconciliation, interpolation of the remote boat.
- [ ] **2-boat ramming tested in Sprint 0** *(Greg)*: rivals are drawn ~165 ms / ~2.5 m in the past at 100 ms ping and 15 m/s, so bumps use soft water-cushion separation + server-authoritative mass-weighted bump impulses.
- [ ] Network simulator (artificial ping, jitter, packet loss) and a desync check.
- [ ] Placeholder models for the Log Flume and a racer, basic sounds (3D Models, Animation & Sound workstream).
- [ ] Performance logging on both PCs.

**Done when:** two players race and ram each other down the point-to-point Thames on LAN, steering, bumping and surfing are smooth at **150 ms RTT ping with 2% packet loss**, and the game holds its FPS targets on both PCs.

## v0.2.0 Playtest Build (Completed 22 December 2026)
Shipped with Jasper & Greg's playtest feedback on top of Sprint 0:
- [x] Animated paddling on all 3 starter vessels (Log Flume canoe paddle, Rubber Duck twin oars, Kayak double-bladed stroke) + paddle splashes.
- [x] Exhaustion / Stamina boost bar (drains on boost, exhaust lockout until 25%, passive + trick-landing refill).
- [x] 8 Thames Jump Ramps + mid-air tricks (Barrel Roll, 360 Spin, Backflip) with clean-landing boost/stamina reward and skew/incomplete-landing capsize risk.
- [x] Stronger, visibly readable Thames currents (outer bends >= 1.70× base, inner eddies <= 0.45× base, straightaway chutes, animated `>>>` flow chevrons & rushing streaks).
- [x] 12 Floating Power-Up Buoys (**Hook**, **Anchor**, **Speed Surge**, **Turbo Carve**, **Heavy Ram**) with Jasper's **stop-paddling + hold Clear for 2.5 s** removal rule for Hook & Anchor, plus 3D tow-rope, iron anchor chain, and boost auras.
- [x] 10 Floating Spiked **River Mines** in the channel (water blast knockback + capsize risk; Heavy Ram resists).
- [x] **Stochastic collisions** weighted by vessel attributes (Mass, Stability) and **impact angle** (broadside T-bone vs rear-end shunt), seeded deterministically for 60 Hz netcode.

## Phase 1: First Playtest Milestone + Split-Screen
Goal *(Greg's review)*: **1 river, 3 boats, 4 items and sharks, then playtest** before expanding to the full roster.
- [ ] **1 river: The Thames** (London), point-to-point in 3 timed sections, with bend currents, cheeky cartoon sewage slicks and floating poop obstacles. *(Greg)*
- [ ] **3 boats: Log Flume, Rubber Duck, Kayak**, with Stability, Straight-line speed, Manoeuvrability and Mass (Kayak rebalanced: best manoeuvrability, low Stability and low Mass).
- [ ] **4 items:** Outboard Motor, Paddles, Hook onto another boat, Anchor for an opponent (proposed; Greg and Jasper can swap). *(Greg)*
- [ ] **Sharks:** fin telegraph, lunge/chomp, dodge and counter. *(Greg)*
- [ ] **Capsizing, the main delay risk** *(Greg)*: Stability-based thresholds, tilt/wobble telegraphing with counter-lean saves, climb-back-on-board recovery (~2–3 s), server-synced recovery timer.
- [ ] **Split-screen for 2 players on one PC**, moved earlier: no networking needed, instant couch fun. *(Greg)*
- [ ] Boat-to-boat bumping tuned; basic HUD (position, section, timer, item slot, minimap).
- [ ] 3D models for the 3 boats, racer with climb-back animation, shark, Thames props; core SFX.

**Done when:** Greg and Jasper have playtested The Thames with 3 boats, 4 items and sharks, in split-screen and LAN, and their feedback is folded in before Phase 2.

## Phase 2: Great Rivers Cup & Local Play
Goal: more boats, obstacles and rivers, playable on one PC and on LAN.
- [ ] Vessels: Giant SUP (high Stability and high Mass), Surfboard, Lilo, Rubber Ring, and others as playtests justify; vessel select with the 4 attribute bars.
- [ ] Obstacles: whirlpools with slingshot boost, rapids, differing currents around bends. *(Greg)*
- [ ] **Slalom poles:** downstream gates with combo boost meter and clipping penalty in races; **upstream gates only in Slalom Challenge mode**. *(Greg)*
- [ ] Extra obstacles: waterfalls and plunge drops with air tricks, submerged boulders, strainers, beaver dams, split channels.
- [ ] Power-ups: Paddle Team, Wind Gust in favour or against, Bore Wave to ride, plus extras as needed. *(Greg + extras)*
- [ ] Rest of the **Great Rivers Cup**, loosely based on real rivers *(Greg)*: Orange River (South Africa), **Zambezi River (rapids, Victoria-Falls-style plunge drop, hippos and crocs)**, Colorado River (Grand Canyon).
- [ ] Game modes: Grand Prix cup, VS Race, Time Trial with ghosts, Slalom Challenge.
- [ ] Basic bots to fill races.
- [ ] Lag compensation for hooks, anchors, item hits and ramming on LAN.

**Done when:** the Great Rivers Cup is playable start to finish in split-screen and on LAN.

## Phase 3: World Waters Cup & Polish
Goal: all 8 courses, the full roster, and beautiful, smooth local play.
- [ ] **World Waters Cup** courses, loosely based on real rivers: River Severn (bore-wave surfing), Amazon, Yukon / Glacier Fjord, Timber Flume.
- [ ] **Icebergs:** drifting icebergs, partly submerged ice shelves, weight-based collisions (heavy craft glance off, light craft spin out), calving wave surge you can surf; featured on Yukon / Glacier Fjord. *(Greg)*
- [ ] Remaining vessels (**13 in total**: Whitewater Raft, Jet Ski, Inflatable Flamingo Float (buffed: high Stability, buoyant), Outrigger Canoe, Airboat, Barrel / Tin Tub).
- [ ] Remaining power-ups (**14 in total**): Life Preserver Shield, Buoy Mine, Shark Bait, Kraken Tentacle / River Monster, Dam Release, Seaweed Tangle, Fog Horn.
- [ ] Full stylised water: depth colour, foam, dynamic wakes, reflections, refraction, spray and mist particles.
- [ ] Quality presets Low / Medium / High / Ultra, checked on both PCs; shader pre-caching.
- [ ] Final 3D models and animations, music, sound effects, shark theme, commentator; menus, results and podium.
- [ ] Free River / Battle mode (lake arena); 4-player split-screen.
- [ ] Accessibility options: assists, colour-blind-friendly gates, reduced shake.

**Done when:** all 8 courses and the full roster are polished and playable locally and on LAN.

## Phase 4: Online Play (dedicated phase) & Beta
Goal *(Greg's review)*: online play as its own phase, then a beta for friends and family.
- [ ] Online play via hosted listen server with invite codes, relay/NAT punch-through.
- [ ] Lag compensation tuned for internet play: hooks, anchors, item hits, ramming.
- [ ] **Dedicated cloud servers**, region choice, ping indicator.
- [ ] Reconnect with bot takeover.
- [ ] Online tested against the pass mark: **smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss**, with graceful degradation beyond it.
- [ ] Beta playtest with friends; fix list.

**Done when:** **v1.0-beta** is released for friends and family to race online.

## Across all phases: 3D Models, Animation & Sound
Greg's review noted nobody was assigned this, and it may be the largest job. A dedicated workstream owns:
- Vessel models (13 vessels), racer characters, and the capsize / climb-back-on-board animations.
- Sharks and their animations.
- River props, obstacles and course scenery for each real river.
- Water sounds, SFX, music and commentator.

## Later / other ideas
- More cups with real-river-inspired courses (e.g. Nile, Mekong, Rhine); themed twists: Jungle Falls (night, glowing water), Volcano River, City River Festival, Haunted Swamp.
- Loop courses on lakes, or a log flume with a lift hill.
- Shark Survival and Team Relay modes.
- Vessel customisation and custom racer portraits (like Whiteboard World's custom characters).
- Online leaderboards and ghost sharing for Time Trial.
- Steam Deck and console builds.
- Up to 12 racers per race.

## Ideas log
| Idea | From | Status |
|---|---|---|
| Multiplayer river race like Mario Kart, on rivers with vessels | Greg (22 Dec 2026) | Spec drafted |
| Log Flume, Giant SUP, Kayak, Surfboard | Greg (22 Dec 2026) | Spec drafted; Log Flume and Kayak in first playtest |
| Basic starter vessels: Rubber Duck, Lilo, Rubber Ring | Greg (22 Dec 2026) | Spec drafted; Rubber Duck in first playtest |
| Whirlpools, rapids, differing currents around bends | Greg (22 Dec 2026) | Spec drafted, Phase 2 |
| Outboard Motor, Paddles, Paddle Team, Hook, Anchor, Wind Gust, Bore Wave | Greg (22 Dec 2026) | Spec drafted; 4 items in first playtest, rest Phases 2–3 |
| Shark attacks, slalom poles | Greg (22 Dec 2026) | Spec drafted; sharks in first playtest, slalom Phase 2 |
| Icebergs | Greg (22 Dec 2026) | Spec drafted, Phase 3 |
| Courses loosely based on real rivers: Thames (current differences around big London bends), Orange River (SA), Zambezi, Colorado River | Greg (22 Dec 2026) | Spec drafted; Thames in Sprint 0 / first playtest, others Phase 2 |
| The Thames should include poop and sewerage obstacles | Greg (22 Dec 2026) | Spec drafted, first playtest |
| Capsizing as the main delay risk, Stability differences, climb-back-on-board animation | Greg (22 Dec 2026) | Spec drafted, Sprint 0 / first playtest |
| No lags in multiplayer, smooth, no engine/platform that compromises performance or graphics | Greg (22 Dec 2026) | Core requirement for every phase; pass mark 150 ms RTT + 2% packet loss |
| Key vessel attributes: Stability, straight-line speed, manoeuvrability, mass | Greg (22 Dec 2026) | In spec vessel table |
| Point-to-point races in 3 timed sections; loops only for lakes or a log flume with a lift | Greg (22 Dec 2026) | In spec §2.2 |
| Boat-to-boat bumping designed and tested in Phase 0 | Greg (22 Dec 2026) | Spec §3.7; Sprint 0 ramming test |
| Wakes as real gameplay | Greg (22 Dec 2026) | Spec §3.6.1 |
| Tight first playtest, split-screen earlier, smaller phases, online as its own phase, art & sound owner | Greg (22 Dec 2026) | Roadmap re-ordered |
| Kayak/Flamingo rebalance, upstream slalom gates in Slalom mode only, hippos & crocs on Zambezi, Space bar fix | Greg (22 Dec 2026) | Done in spec / roadmap |
| Engine: Godot 4.7.2 for Sprint 0 | Greg (22 Dec 2026) | Locked |

## Open decisions
- ~~Engine~~ **Decided:** Godot 4.7.2, locked for Sprint 0 (Greg, 22 Dec 2026).
- Target platforms.
- ~~GitHub home~~ **Done:** [keersyj/river-race](https://github.com/keersyj/river-race).
- The 4 items for the first playtest (proposed: Outboard Motor, Paddles, Hook, Anchor).


### v0.3.0 — Zambezi Gorge, Jump Height & Underwater Dive (Shipped)
- Selectable **Zambezi Gorge** course (2 waterfalls, 4 spinning whirlpools, 3 whitewater rapids zones, canyon cliffs & tropical greenery, upgraded minimap).
- **5th Vessel Attribute (Jump Height)** + stamina cost on jumping.
- **Hold-Jump Underwater Dive** scaled by jump/waterfall height + **Timed Hook & Anchor Dive Dodge**.
- **451/451** automated headless tests passing across all 8 suites (including 150 ms RTT + 2% packet loss netcode at 54.1 kbps/player).
