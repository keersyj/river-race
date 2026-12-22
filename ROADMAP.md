# Keersy River Race Roadmap

*Last updated: 22 December 2026. Kept by Grok Bot, acting as product manager.*

## Vision
Keersy River Race is a fun, fast and fair multiplayer river racing game for Jasper, Greg, family and friends. Three things guide every phase:
1. **Smooth above all.** No lag in multiplayer, instant steering, and remote boats that glide. *(Greg, 22 Dec 2026)*
2. **Stunning but scalable graphics.** Beautiful stylised water on powerful GPUs, and a solid 60 FPS on ordinary PCs. *(Greg, 22 Dec 2026)*
3. **Fun first.** Each phase ends with a playable build that Jasper and Greg race against each other.

The full design is in [SPEC.md](SPEC.md).

The step-by-step build schedule, workstreams and test gates are in [DEV_PLAN.md](DEV_PLAN.md).

## Phase 0: Prototype (greybox river + physics + LAN multiplayer)
Goal: prove the game feels great and runs smoothly before building content.
- [x] Title chosen: **Keersy River Race** (22 December 2026).
- [ ] Greg and Jasper review the rest of the spec.
- [ ] **Engine spike:** build the same greybox test in the leading engine candidate(s) (Unity 6 URP recommended; Unreal Engine 5 and Godot 4.x as alternatives), measure FPS on Jasper's and Greg's PCs, compare water quality, then lock the engine.
- [ ] Greybox river circuit from a spline: banks, start/finish, checkpoints, one bend with outer/inner currents.
- [ ] Shared deterministic **flow-field** (downstream current, bend currents, surface height) with a debug overlay of current arrows.
- [ ] One debug vessel with arcade handling: paddle, steer, carve/drift mini-turbo, hop.
- [ ] Basic **capsize** check and climb-back-on-board recovery on the debug vessel, to test the feel early. *(Greg)*
- [ ] Fixed 60 Hz simulation.
- [ ] **LAN two-player** race: authoritative host, UDP, client prediction and reconciliation, interpolation of the remote boat.
- [ ] Network simulator (artificial ping, jitter, packet loss) and a desync check.
- [ ] Performance logging on both PCs.

**Done when:** two players race laps on LAN with no visible lag or rubber-banding, and the game holds its FPS targets on both PCs.

## Phase 1: Core vessels & power-ups
Goal: the core racing and item fun.
- [ ] Vessels: Log Flume, Giant SUP, Kayak, Surfboard *(Greg's vessels)*, plus Greg's **basic starter vessels: Rubber Duck, Lilo and Rubber Ring** *(Greg, 22 Dec 2026)*, and 2–3 extras (Whitewater Raft, Jet Ski, Inflatable Flamingo), with stats and distinct handling.
- [ ] Vessel select screen with stat bars.
- [ ] Item buoys and item roulette; position-weighted item probabilities.
- [ ] Power-ups: Outboard Motor, Paddles, Paddle Team, Hook onto another boat, Anchor for an opponent. *(Greg)*
- [ ] Collisions between vessels and banks; weight classes.
- [ ] **Capsizing, the main delay risk** *(Greg, 22 Dec 2026)* (Workstream 3 / Sprint 1): capsize physics with Stability-based thresholds; tilt/wobble telegraphing with counter-lean/counter-steer saves; cheeky climb-back-on-board recovery animation (~2–3 s by vessel size), drifting with the current, brief post-recovery invulnerability; server-authoritative capsize state and synced recovery timer.
- [ ] Basic bots to fill races; respawn at checkpoints.
- [ ] Basic race HUD: position, lap, timer, item slot, minimap.
- [ ] Placeholder water shader with foam and wakes.

## Phase 2: Courses, sharks & slalom
Goal: varied rivers full of river-reading challenges.
- [ ] Obstacles: whirlpools with slingshot boost, rapids, differing currents around bends. *(Greg)*
- [ ] **Shark attacks:** fin telegraph, lunge/chomp, dodge and counter. *(Greg)*
- [ ] **Slalom poles:** downstream/upstream gates, combo boost meter, clipping penalty. *(Greg)*
- [ ] **Icebergs:** drifting icebergs, partly submerged ice shelves, weight-based collisions (heavy craft glance off, light craft spin out), calving wave surge you can surf; featured on Yukon / Glacier Fjord. *(Greg)*
- [ ] Extra obstacles: waterfalls and plunge drops with air tricks, submerged boulders, strainers, beaver dams, split channels.
- [ ] Power-ups: Wind Gust in favour or against, Bore Wave to ride, plus Life Preserver Shield, Buoy Mine and Shark Bait. *(Greg + extras)*
- [ ] 4 courses of the **Great Rivers Cup**, loosely based on real rivers *(Greg)*: The Thames (London, including cheeky cartoon sewage slicks and floating poop obstacles *(Greg)*), Orange River (South Africa), Zambezi, Colorado River (Grand Canyon).
- [ ] Game modes: Grand Prix cup, VS Race, Time Trial with ghosts, Slalom Challenge.
- [ ] Online play via hosted listen server with invite codes, relay/NAT punch-through, reconnect with bot takeover.
- [ ] Lag compensation for hooks, anchors and item hits.

## Phase 3: Visual polish, online dedicated servers & beta
Goal: a beautiful, smooth beta ready for friends and family.
- [ ] Full stylised water: depth colour, foam, dynamic wakes, reflections, refraction, spray and mist particles.
- [ ] Quality presets Low / Medium / High / Ultra, checked on both PCs.
- [ ] Shader pre-caching to avoid first-race hitches.
- [ ] Remaining vessels (Outrigger Canoe, Airboat, Barrel / Tin Tub) and **World Waters Cup** courses, loosely based on real rivers (River Severn, Amazon, Yukon / Glacier Fjord, Timber Flume).
- [ ] Remaining power-ups: Kraken Tentacle / River Monster, Dam Release, Seaweed Tangle, Fog Horn.
- [ ] Free River / Battle mode; split-screen local play.
- [ ] **Dedicated cloud servers** for internet play, region choice, ping indicator.
- [ ] Music, sound effects, shark theme, commentator; menus, results and podium.
- [ ] Accessibility options: assists, colour-blind-friendly gates, reduced shake.
- [ ] Beta playtest with friends; fix list.

## Later / other ideas
- More cups with real-river-inspired courses (e.g. Nile, Mekong, Rhine); themed twists: Jungle Falls (night, glowing water), Volcano River, City River Festival, Haunted Swamp.
- Shark Survival and Team Relay modes.
- Vessel customisation and custom racer portraits (like Whiteboard World's custom characters).
- Online leaderboards and ghost sharing for Time Trial.
- Steam Deck and console builds.
- Up to 12 racers per race.

## Ideas log
| Idea | From | Status |
|---|---|---|
| Multiplayer river race like Mario Kart, on rivers with vessels | Greg (22 Dec 2026) | Spec drafted |
| Log Flume, Giant SUP, Kayak, Surfboard | Greg (22 Dec 2026) | Spec drafted, Phase 1 |
| Basic starter vessels: Rubber Duck, Lilo, Rubber Ring | Greg (22 Dec 2026) | Spec drafted, Phase 1 |
| Whirlpools, rapids, differing currents around bends | Greg (22 Dec 2026) | Spec drafted, Phase 2 |
| Outboard Motor, Paddles, Paddle Team, Hook, Anchor, Wind Gust, Bore Wave | Greg (22 Dec 2026) | Spec drafted, Phases 1–2 |
| Shark attacks, slalom poles | Greg (22 Dec 2026) | Spec drafted, Phase 2 |
| Icebergs | Greg (22 Dec 2026) | Spec drafted, Phase 2 |
| Courses loosely based on real rivers: Thames (current differences around big London bends), Orange River (SA), Zambezi, Colorado River | Greg (22 Dec 2026) | Spec drafted, Phases 2–3 |
| The Thames should include poop and sewerage obstacles | Greg (22 Dec 2026) | Spec drafted, Phase 2 |
| Capsizing as the main delay risk, Stability differences, climb-back-on-board animation | Greg (22 Dec 2026) | Spec drafted, Phase 1 (Sprint 1) |
| No lags in multiplayer, smooth, no engine/platform that compromises performance or graphics | Greg (22 Dec 2026) | Core requirement for every phase |

## Open decisions
- Engine (after the Phase 0 spike).
- Target platforms.
- GitHub home: Jasper's account (keersyj) or Greg's account with a transfer.
