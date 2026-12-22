# Keersy River Race: Game Design & Technical Specification

*Draft v0.1, 22 December 2026. Written from Greg's ideas (22 Dec 2026), with extra ideas added for Greg and Jasper to pick from.*

> **Title:** **Keersy River Race** (decided by Greg, 22 December 2026). **Engine:** **Godot 4.7.2**, locked for Sprint 0 (decided by Greg, 22 Dec 2026). GitHub repo: `keersyj/river-race`. Earlier name ideas are in [section 1.2](#12-game-title).

---

## Contents
1. [Vision & Design Pillars](#1-vision--design-pillars)
2. [Core Gameplay Loop & Controls](#2-core-gameplay-loop--controls)
3. [River Physics & Flow-Field Model](#3-river-physics--flow-field-model) (incl. [3.5 Capsizing](#35-capsizing-the-main-delay-risk), [3.6.1 Wakes](#361-wakes-are-real-gameplay-greg-22-dec-2026), [3.7 Bumping](#37-boat-to-boat-bumping--ramming))
4. [Vessels Roster](#4-vessels-roster)
5. [Obstacles & Track Mechanics](#5-obstacles--track-mechanics)
6. [Power-Ups & Item Balance](#6-power-ups--item-balance)
7. [Courses, River Biomes & Cups](#7-courses-river-biomes--cups)
8. [Game Modes](#8-game-modes)
9. [Audio & Visual Direction](#9-audio--visual-direction)
10. [Engine (Godot 4.7.2, locked) & Performance Targets](#10-engine-godot-472-locked--performance-targets)
11. [Zero-Lag Multiplayer Architecture](#11-zero-lag-multiplayer-architecture)
12. [UI/UX & Accessibility](#12-uiux--accessibility)
13. [Risks & Open Decisions](#13-risks--open-decisions)
14. [Appendix: Ideas Credit List](#14-appendix-ideas-credit-list)

---

## 1. Vision & Design Pillars

### 1.1 Vision
**A fun, fast, fair multiplayer arcade river race in the spirit of *Mario Kart*, played on dynamic, flowing rivers instead of asphalt tracks.** Up to 8 (later 12) racers charge downstream on a log flume, a giant SUP, a kayak, a surfboard and other river craft. They read the currents around bends, slingshot out of whirlpools, thread slalom gates, dodge shark attacks, and throw anchors, hooks and bore waves at each other.

Greg's hard requirement drives every technical decision: **"It must be no lags in multiplayer and nice and smooth. Do not use a platform or engine that will compromise performance or graphics quality."** *(Greg, 22 Dec 2026)*

### 1.2 Game title
| Title | Feel |
|---|---|
| **Keersy River Race** | **Chosen title** (decided by Greg, 22 December 2026) |
| **Rapids Rush** | Fast, alliterative, easy to shout |
| **Whitewater GP** | Sporty, hints at cups and championships |
| **River Riot Racers** | Chaotic, power-up-heavy party vibe |
| **Current Clash** | Competitive, head-to-head |
| **Flume Frenzy** | Playful, arcade |
| **Downriver Dash** | Simple, describes the game |

The game lives in the GitHub repo `keersyj/river-race`.

### 1.3 Design pillars
1. **The river is the track.** The water moves, so the fast line is something you *read*: outer-bend currents, eddies, rapids tongues and bore waves. Skill means river-reading, not just steering.
2. **Smooth above all.** 60+ FPS everywhere, instant steering response, and remote boats that glide. No stutter, no rubber-banding, no lag spikes. This is a shipping requirement, not a nice-to-have.
3. **Stunning stylised water.** Foam, spray, wakes, reflections and refractions on powerful GPUs, with clean quality presets so ordinary PCs still look great and run at 60 FPS.
4. **Chaos that stays fair.** Power-ups cause laughs and comebacks, but every attack has a warning and a counter, and rubber-banding keeps races close for all ages.
5. **Easy to pick up, deep to master.** Steer and paddle in seconds; drift-carves, whirlpool slingshots, wave rides and slalom combos reward practice.
6. **Built for small steps.** Playable greybox first, then vessels, items, courses and polish, with a playtest on Jasper's and Greg's PCs at every milestone (the same way Whiteboard World is built).

### 1.4 Target audience & platforms
- **Players:** families and friends of all ages; Jasper, Greg and friends first.
- **Players per race:** 2–8 at launch (design supports 12 later).
- **Primary platform:** Windows PC (Steam-ready). Controllers (Xbox / PlayStation / generic gamepads) and keyboard.
- **Later, optional:** Steam Deck, consoles, split-screen couch play.
- **Not targeted:** browser / WebGL builds (see [10.4](#104-why-browser--webgl-is-rejected)).

---

## 2. Core Gameplay Loop & Controls

### 2.1 Moment-to-moment loop
```
  Read the river ──► Pick a line (fast current / shortcut / slalom gate)
        ▲                           │
        │                           ▼
  Use boost / item ◄── Collect buoys ◄── Carve, drift, hop waves
        │
        ▼
  Attack / defend ──► Dodge sharks & obstacles ──► Reach the next checkpoint / finish
        │
        └──► Hit hard / lose balance ──► CAPSIZE ──► climb back on board (~2–3 s) ──┘
```

### 2.2 Race structure
- **Default race format (Greg, 22 Dec 2026): a point-to-point race downriver in 3 timed sections.** Rivers flow one way and have waterfalls, so a river can't sensibly loop back to its start. Each race runs from a start at the top of the river to a finish at the bottom, split by two **section gates**:
  - **Section 1:** start → Section 1 gate. The section time is recorded.
  - **Section 2:** Section 1 gate → Section 2 gate. The section time is recorded.
  - **Section 3 (Finish):** Section 2 gate → finish line. Total time and finishing order are recorded.
  - The HUD shows the current section ("Section 2/3") and the running total time, plus section splits in Time Trial.
- **Loops are reserved for special courses** where a loop makes sense: **lakes** (and lake arenas), or a **log flume with a lift hill** that carries vessels back to the top. Loop courses can run 3 laps.
- **Section gates and checkpoints** along the river stop players cutting across land or going backwards for long, and give respawn points.
- **Capsizing is the main delay risk** *(Greg)*: mistakes, hard hits and lost balance tip you over, and you must watch your racer climb back on board before racing on (see [3.5](#35-capsizing-the-main-delay-risk)).
- **Respawn buoys:** only for leaving the river entirely (e.g. falling off a waterfall into a cave or out of bounds) or getting stuck; you respawn at the last checkpoint after ~1.5 s, with a short speed boost. Ordinary capsizes are handled by the climb-back-on-board recovery, not a respawn.

### 2.3 Controls (default gamepad layout)
| Action | Gamepad | Keyboard |
|---|---|---|
| Steer | Left stick | A / D or ← / → |
| Paddle / accelerate | RT (Right trigger), or hold for auto-paddle assist | W / ↑ |
| Brake / back-paddle | LT | S / ↓ |
| **Carve (drift)** | LB / RB (hold while turning) | **Shift** |
| **Hop** (small jump to start a carve or dodge a low obstacle) | A | **Space** |
| **Boost** (use a stored carve boost / mini-turbo) | Right stick click (R3) | **F** or **Right-Click** |
| **Use item** (tap forward / hold + brake to trail behind) | X (forward), B (backward) | **Tab** |
| **Lean / balance** (SUP, surfboard, barrel) and **counter-lean to save a capsize** | Right stick left/right | **Q** (left) / **E** (right) |
| Look back | Y | R |
| Trick (in air off waterfalls / ramps) | Flick right stick | Arrow keys in air |
| Horn / emote | D-pad | 1–4 |

Keyboard bindings match the input map in `project.godot`: `Shift` = drift, `Space` = hop, `F` / Right-Click = boost, `Q`/`E` = lean, `Tab` = use item. All controls are remappable.

**Assist options:** auto-accelerate, steering assist (gently follows the river), auto-balance for tippy vessels, and simplified controls for younger players.

### 2.4 Signature river skills
| Skill | How | Reward |
|---|---|---|
| **Carve boost** | Hold drift while turning; release after the wake turns blue → orange → white | Mini-turbo boost, longer for each colour |
| **Current riding** | Stay in the fast outer-bend current or the rapids "tongue" | Free speed, but harder to control |
| **Eddy turn** | Dip into the slow inner-bend eddy to turn sharply without sliding wide | Tighter apex, risk of losing speed |
| **Whirlpool slingshot** | Enter a whirlpool at the rim, circle with it, then carve out at the exit tangent | Big boost if timed well; spin-out if mistimed |
| **Wave ride** | Catch the face of a standing wave, bore wave or wake | Sustained surf speed + style points |
| **Waterfall trick** | Flick a trick while airborne off a drop | Landing boost; botched landing = splash slow-down |
| **Slalom combo** | Thread gates cleanly in a row | Combo meter fills → boost |
| **Paddle rhythm** | Tap paddle in time with the stroke animation (optional rhythm assist) | Small speed bonus |
| **Drafting** | Sit in another racer's wake / slipstream | Pull forward, then slingshot past |
| **Start boost** | Paddle at the right moment during the countdown | Rocket start (too early = stall) |
| **Brace / save** *(Greg's capsizing)* | When your vessel tilts and wobbles, lean or counter-steer against the tilt | Avoid a capsize and the ~2–3 s climb back on board |

---

## 3. River Physics & Flow-Field Model

### 3.1 Goals
- Water must **feel alive**: it pushes, pulls, lifts and spins the vessels.
- The flow must be **identical on every machine** (server and all clients) so multiplayer never desyncs because of water.
- It must be **cheap**: evaluating the flow for a vessel costs microseconds, not a fluid simulation.

### 3.2 Approach: authored flow field, not real-time fluid simulation
Each river is built around a **centreline spline** (a smooth 3D curve down the river). Around it we store a compact **flow field** made of analytic functions plus small baked textures:

| Layer | What it describes | How it's stored |
|---|---|---|
| Centreline spline | River path, width, bank positions, checkpoints | Spline control points (shared data asset) |
| Downstream flow | Main current speed along the river (faster in narrows, slower in pools) | Curve along spline distance *s* |
| Cross-river profile | Faster near the outside of bends, slower / reversed (eddies) on the inside | Analytic bend model from spline curvature + tweak texture |
| Surface height | Waves, standing waves, drops, waterfalls, bore waves | Height function of (s, lateral offset, time) |
| Turbulence | Rapids chop, bounce, reduced grip | Turbulence texture / volumes |
| Feature zones | Whirlpools, eddies, mist zones, sandbars, locks | Placed volumes with parameters |

Every vessel, at every simulation tick, asks the flow field: *"At my position and this tick's time, what is the water velocity, height, normal and turbulence?"* The answer is computed from the same data and the same math on the server and on every client.

### 3.3 Bend currents: apex vs flow
```
          outer bank (fast current, deep)
        ╭───────────────────────────────╮
   ────►│  ═══════════════►►►►►►►►►►    │  fast water swings wide
        │      ──────────►►►►           │
        │   ◄◄ eddy (slow / reverse)    │  inner bank (slow, shallow)
        ╰───────────────╮   ╭───────────╯
                        │   │
```
- **Outer bend:** strongest downstream push. Fast, but it carries you wide towards the bank and rocks.
- **Inner bend:** slower water and **eddies** that can push slightly upstream. A good place to turn sharply (like a racing apex), but you lose the current's help.
- **Skill choice:** heavy, stable vessels can hold the outer current; nimble vessels can cut the inside eddy line. Items like the **Wind Gust** or **Anchor** can change which line is best.

### 3.4 Vessel motion model (arcade, deterministic)
Each vessel is a lightweight rigid body with arcade handling, stepped at a **fixed 60 Hz** tick:
1. **Paddle / motor thrust** along the vessel's heading, limited by top speed.
2. **Flow advection:** the vessel is carried by the local water velocity (light, shallow vessels such as the Rubber Ring, Flamingo and Giant SUP are carried more strongly; heavy vessels such as the Log Flume less).
3. **Lateral grip / carve:** sideways slip is damped; carving lowers grip for stylish slides and charges the mini-turbo.
4. **Buoyancy & orientation:** the hull follows the water surface height and normal (pitch/roll from waves), with spring-damper smoothing.
5. **Turbulence:** in rapids, add small deterministic bumps (from a seeded noise keyed by tick and position) and lower grip.
6. **Collisions:** banks, rocks, other vessels, obstacles; solved with simple shapes (capsules/boxes) for stability and speed. Vessel-to-vessel bumps are **mass-weighted** (see [3.7](#37-boat-to-boat-bumping--ramming)).

**Determinism rules:** fixed timestep; same tick order for all vessels; seeded randomness only; no dependence on frame rate; physics written in engine-independent, deterministic code (or a fixed-point / locked-float setup if needed). This lets the client re-simulate ("replay") its own inputs during reconciliation ([11.5](#115-client-side-prediction--server-reconciliation)).

### 3.5 Capsizing: the main delay risk

**Greg's direction:** *"Capsizing should be the main delay risk. Some vessels will be much more stable than others. If a player capsizes they have to watch the animation of the player getting back on board before proceeding."* *(Greg, 22 Dec 2026)*

Capsizing is the **primary penalty** in Keersy River Race. Other mistakes (clipping a slalom pole, brushing a rock, driving through a sewage slick) cost a little speed, but losing your balance and tipping over costs the most time, because you have to watch your racer get back on board.

#### 3.5.1 Stability sets the capsize threshold
Each vessel tracks a **balance / tilt value** (how far it is leaning, plus how fast the lean is changing). When the tilt passes the vessel's **capsize threshold**, it flips. The threshold comes directly from the **Stability** stat: higher Stability means a higher threshold, so the vessel can take bigger hits, steeper waves and sharper cross-currents before tipping.

| Stability | Capsize threshold | Vessels | Feel |
|---|---|---|---|
| **5** | Very high | Log Flume, Whitewater Raft, Giant SUP | Very hard to flip; only the biggest hits, drops or whirlpool centres tip them |
| **4** | High | Lilo, Outrigger Canoe, Inflatable Flamingo Float | Hard to flip; forgiving in rapids (the Flamingo is very buoyant) |
| **3** | Medium | Rubber Duck, Jet Ski, Airboat | Balanced |
| **2** | Low | Kayak, Rubber Ring | Tippy; needs care in heavy water |
| **1** | Very low | Surfboard, Barrel / Tin Tub | Tips easily; high skill ceiling |

These groupings match the Stability ratings in the fleet table ([4.2](#42-the-fleet)). Following Greg's capsizing brief, the **Giant SUP has high Stability** (and high Mass), so it is hard to flip, and the **Kayak has low Stability** (and low Mass), so it tips easily (see resolved decision 9 in [13.2](#132-open-decisions-for-greg--jasper)).

What pushes a vessel towards capsizing:
- **Heavy rapids** and **holes (stoppers)** that grab the bow.
- **Sharp cross-currents**, such as eddy lines at the edge of fast outer-bend flow.
- **Whirlpool rims** and centres.
- **Obstacle impacts:** submerged boulders, strainers, icebergs and ice shelves, hippos, bridge piers, bank hits at speed.
- **Shark nudges** and lunges.
- **Sideways wakes** and wave faces hit at an angle; bore-wave and calving surges landing badly.
- **Attacks:** hooks yanking you off-line, anchors, buoy mines, River Monster dunks.
- **Botched landings** after waterfall drops or jumps.

#### 3.5.2 Tilt telegraphing: save it before you flip
- Before a capsize, the vessel **visibly tilts and wobbles**: it leans further, the rider flails their arms for balance, and the water starts to wash over the low side.
- Warnings grow with the tilt: a slight lean, then a strong lean with a wobble sound and creaking, then a "point of no return" just before the flip.
- **Skilled players can save it** by **counter-leaning** (lean / balance control) or **counter-steering** into the tilt, or by easing off the throttle. Bracing works best early; once past the point of no return, the capsize happens.
- An optional HUD tilt indicator and the auto-balance assist help younger players.

#### 3.5.3 The capsize and climb-back-on-board recovery
1. **Flip:** the vessel turns over and the racer splashes into the water (comic splash, no harm).
2. **Recovery animation (must be watched):** the racer swims to the vessel, **rights it** and **hauls themselves back on board**, with cheeky, readable variations per vessel and character (e.g. a clumsy scramble onto the Log Flume, a graceful roll-and-mount on the Kayak, a belly-flop onto the Lilo, the Rubber Duck squeaking as its rider climbs back).
3. **Duration:** about **2–3 seconds**, depending on vessel size: small, light vessels ~2.0 s; medium ~2.5 s; big, heavy vessels ~3.0 s (they rarely flip, but take longer to right).
4. **Drifting:** while recovering, the vessel and racer **drift slowly with the current**, so you usually lose a little ground rather than stopping dead.
5. **No control:** throttle, steering and items are disabled until the animation finishes. The player cannot skip it.
6. **Post-recovery protection:** about **1.5 s of brief invulnerability** after getting back on board (shown by a shimmer), so a racer cannot be instantly chain-flipped by another hit, shark or item.
7. **Items:** a capsize may drop the held item into the water (tunable); the Life Preserver Shield prevents a capsize from one hit.

#### 3.5.4 Capsizing and obstacles / attacks
| Cause | Effect on balance |
|---|---|
| Rapids | Repeated small tilts; holes can flip tippy vessels |
| Whirlpools | Spinning on the rim adds tilt; the centre flips most vessels |
| Sharks | A nudge adds a big tilt; a direct lunge capsizes unless dodged or countered |
| Icebergs | Light craft that hit an iceberg can be tipped; heavy craft glance off; calving surges can flip boats that meet them side-on |
| Submerged boulders | A hard bump adds tilt, more at speed |
| Hooks / anchors | A hook yank or anchor drag adds tilt and can capsize tippy vessels |
| Sideways wakes, bore waves, surges | Hitting a wave face side-on adds tilt; riding it straight is safe |

#### 3.5.5 Capsizing in multiplayer
- The **server decides** every capsize: it simulates each vessel's tilt and threshold on the fixed 60 Hz tick.
- A capsize is a **tick-stamped server event** with a **recovery end tick**. Every client plays the same climb-back animation over the same ticks, so nobody can skip it or finish it early.
- The capsized state and remaining recovery ticks are part of snapshots, so late joiners, reconnecting players and remote views show the correct recovery.
- The local client predicts the tilt and telegraph immediately for responsive feel; if the server disagrees about a capsize, reconciliation ([11.5](#115-client-side-prediction--server-reconciliation)) corrects it. Remote racers' capsizes are shown through interpolated snapshots.
- Bots follow the same capsize rules and recovery times.

### 3.6 Visual water vs gameplay water
- **Gameplay** uses the shared, deterministic flow field above.
- **Visuals** can add purely cosmetic detail on top: GPU ripples, foam particles, spray and reflections. Purely cosmetic detail never affects gameplay, so it can be scaled down on weaker PCs without changing the race.

#### 3.6.1 Wakes are real gameplay *(Greg, 22 Dec 2026)*
Wakes are **not** cosmetic. Greg pointed out that the earlier draft called wakes cosmetic here while other sections let you surf them; wakes are now gameplay everywhere:
- **Surfable V-wakes:** every moving vessel leaves a deterministic **V-shaped wake** (two wave ridges spreading behind it). Riding along a wake ridge, or catching its face, gives a **speed boost**. This powers **drafting** and the slingshot past a rival ahead, and is part of the **Wave ride** skill ([2.4](#24-signature-river-skills)).
- **Sideways wake crossings:** crossing another vessel's wake at an angle **nudges your roll and balance**, pushing you towards a tilt. On tippy, low-Stability vessels this can lead to a wobble or even a capsize ([3.5](#35-capsizing-the-main-delay-risk)). Wake size grows with the vessel's **Mass** and speed, so a heavy Log Flume leaves a wake that can unsettle a light Kayak.
- **Deterministic and networked:** gameplay wakes are computed from each vessel's position, heading, speed and Mass on the fixed 60 Hz tick (a short history of wake segments), never from GPU visuals. They are therefore identical on the server and every client, and are predicted and reconciled like the rest of the simulation. The pretty foam and displacement drawn on screen follow the gameplay wake but add nothing to it.
- **Quality presets** may simplify how wakes *look*, but the gameplay wake (boost and roll nudge) is the same on every preset.
- Sprint 0 tests **surfing** a wake as part of the "no lag" pass mark ([11.12](#1112-network-testing--the-no-lag-pass-mark)).

### 3.7 Boat-to-boat bumping & ramming
Greg's review *(22 Dec 2026)*: *"What happens when boats bump? This is the biggest multiplayer gap. You see your own boat now, but rivals slightly in the past. At 100 ms ping that's roughly 165 ms, or about 2.5 m at 15 m/s, so bumps will feel wrong."*

**The interpolation offset.** Your own boat is shown at the present (predicted), but rival boats are drawn from interpolated snapshots slightly in the past: about half the round-trip ping plus the interpolation delay (~2 snapshots, ~66 ms at 30 Hz). At **100 ms ping** a rival is shown roughly **165 ms in the past**, which at **15 m/s** is about **2.5 m** behind where the server has it. A naive "bump when the boats touch on my screen" would therefore feel wrong: you'd hit a rival that isn't really there, or pass through one that is.

**Our approach:**
1. **Soft water-cushion separation:** when vessels come close, a soft cushion of water pushes them apart sideways before the hulls overlap hard. Contacts are forgiving and gradual, so small position differences from interpolation don't cause sudden, jarring hits.
2. **Server-authoritative, mass-weighted bump impulses:** the **server** decides every bump on the fixed 60 Hz tick from the true (present) positions of both vessels, and applies an impulse weighted by **Mass**: the heavier vessel pushes the lighter one further; equal masses split the push. Bumps can add tilt, so a hard ram from a heavy boat can push a tippy vessel towards a capsize.
3. **Lag-compensated ramming checks:** for deliberate rams, the server can use the attacker's view (bounded rewind, as for hooks in [11.7](#117-lag-compensation-for-hits-hooks--shark-attacks)) so a ram that looked like a hit on the attacker's screen counts.
4. **Smooth presentation:** your own boat's bump reaction is reconciled and smoothed; the rival's reaction is shown through interpolation, with a bump splash and sound at the contact so the hit reads clearly.

**Sprint 0 requirement:** **2-boat ramming** is tested in Sprint 0 (not just racing), head-on, side-by-side and rear-ending, with heavy vs light vessels, under the pass-mark network condition of **150 ms RTT ping with 2% packet loss** ([11.12](#1112-network-testing--the-no-lag-pass-mark)).

---

## 4. Vessels Roster

### 4.1 Stats: Greg's 4 key vessel attributes
**Greg (22 Dec 2026):** *"Key attributes for vessels: Stability, straight line speed, manoeuvrability, mass affecting collisions/bumps."*

Each vessel is rated on these **4 core attributes**, each **1–5**. Ratings are a starting point for tuning during playtests.

| Attribute | Meaning |
|---|---|
| **Stability** | Capsize resistance. Directly sets the **capsize threshold** ([3.5](#35-capsizing-the-main-delay-risk)): high Stability = hard to flip, low Stability = tips easily |
| **Straight-line speed** | Top speed on flat water, and how well the vessel holds speed downriver |
| **Manoeuvrability** | How sharply it turns and carves, and how well it drifts and threads tight lines |
| **Mass** | Weight in **collisions and bumps**: heavier vessels push lighter ones further and are knocked less off line; heavier, faster vessels also leave bigger wakes ([3.7](#37-boat-to-boat-bumping--ramming)) |

Other handling quirks (acceleration, wave and wake riding, how strongly the current carries a vessel) are described in each vessel's personality and tuned from these four attributes; they are no longer separate rated stats.

### 4.2 The fleet
| Vessel | Stability | Straight-line speed | Manoeuvrability | Mass | Personality |
|---|---|---|---|---|---|
| **Log Flume** *(Greg)* | 5 | 4 | 2 | 5 | A hollowed-out giant log, heavy and unstoppable. Ploughs through bumps and anchors barely slow it, but it turns like a barge. Leaves a big wake. Water splashes over the bow. |
| **Giant SUP** *(Greg)* | 5 | 3 | 4 | 4 | Huge, wide stand-up paddleboard; the rider stands and leans. **High Stability and high Mass**, so it is hard to flip and hard to bump off line, with good handling and rhythm-paddle boosts. |
| **Kayak** *(Greg)* | 2 | 4 | 5 | 1 | Sleek whitewater kayak. **Best manoeuvrability** and fast, but **low Stability and low Mass**: agile and quick, yet easy to bump aside and easy to capsize. High skill ceiling; rolls back upright with an Eskimo-roll-style climb-back animation. |
| **Surfboard** *(Greg)* | 1 | 3 | 4 | 1 | King of waves. Superb on bore waves, standing waves and wakes; weak in flat pools, light, and easily knocked over. |
| **Whitewater Raft** *(new)* | 5 | 3 | 3 | 5 | Big inflatable raft with a crew of paddlers. Very stable and heavy, bouncy in rapids, fun crew cheers. Slower to get going. |
| **Jet Ski / PWC** *(new)* | 3 | 5 | 3 | 3 | Fastest straight-line speed and rocket acceleration, with a rooster-tail spray. Slides wide in turns. |
| **Inflatable Flamingo Float** *(new)* | 4 | 2 | 3 | 2 | Giant pink flamingo (or swan) pool float. Slow, silly and light, but **very stable and buoyant**: it bobs over waves, wakes and bumps instead of tipping, and the current carries it along like a leaf. Comic favourite, and no longer the weakest overall. |
| **Outrigger Canoe** *(new)* | 4 | 4 | 3 | 3 | Long canoe with a side float. Stable, good wave rider, turns better one way than the other (small quirk to master). |
| **Airboat** *(new)* | 3 | 5 | 2 | 4 | Flat-bottomed boat with a giant rear fan. Very fast and fairly heavy, barely affected by currents, but clumsy in turns. Loud and characterful. |
| **Barrel / Tin Tub** *(new)* | 1 | 3 | 5 | 1 | A wooden barrel or tin bath tub. Spins on the spot, accelerates quickly, light and hopelessly unstable. High skill ceiling, very funny. |
| **Rubber Duck** (Giant Inflatable Rubber Duck) *(Greg, basic starter)* | 3 | 3 | 3 | 2 | A giant yellow inflatable rubber duck with a cheerful squeak on every bump. Balanced, friendly and easy to drive: the classic starter vessel for new and younger players. One of the 3 boats in the first playtest. |
| **Lilo** (Inflatable Air Mattress / Pool Lounger) *(Greg, basic starter)* | 4 | 2 | 2 | 2 | A long inflatable pool lounger. Slow and lazy to turn, but very floaty and comfy: it rides waves and bore waves beautifully and shrugs off small bumps. Great for relaxed cruising. |
| **Rubber Ring** (Inflatable Swim Ring / Tube) *(Greg, basic starter)* | 2 | 3 | 4 | 1 | An inflatable swim ring / tube that spins as it drifts. Quick off the line and carried along strongly by fast currents, but light, so big hits and whirlpools spin it around. |

### 4.3 Balance notes
- **Basic starter vessels** *(Greg, 22 Dec 2026)*: **Rubber Duck**, **Lilo** and **Rubber Ring** are simple, friendly inflatables that are available from the start, alongside Greg's four original vessels. Their attributes are deliberately middle-of-the-road to forgiving, in line with the rest of the fleet, so beginners can jump in without being at a big disadvantage, while skilled players still get more out of the specialist vessels.
- **No vessel should be best at everything.** Every vessel trades one attribute for another: the Jet Ski and Airboat are fastest but less manoeuvrable; the Log Flume and Raft are stable and heavy but turn slowly.
- **Kayak rebalance** *(Greg's review, 22 Dec 2026)*: the Kayak used to be the best carver with no stat below 3, which made it overpowered. It keeps the best **Manoeuvrability (5)** and good **Straight-line speed (4)**, but now has **low Stability (2)** and **low Mass (1)**: agile and fast, but easy to bump aside and easy to capsize.
- **Inflatable Flamingo Float buff** *(Greg's review)*: it used to be the weakest vessel overall. It now has **high Stability (4)** thanks to its very buoyant inflatable body, and handles waves and wakes well by bobbing over them, so its low speed is balanced by being forgiving and fun.
- **Mass decides bumps:** in vessel-to-vessel collisions the heavier vessel pushes the lighter one further ([3.7](#37-boat-to-boat-bumping--ramming)). Mass classes: light (1–2), medium (3), heavy (4–5).
- **Stability and capsizing** *(Greg)*: Stability decides how easily a vessel capsizes, and capsizing is the main delay risk. Stable vessels are forgiving; tippy vessels are often faster or more agile but punish mistakes with the climb-back-on-board animation ([3.5](#35-capsizing-the-main-delay-risk)).
- Vessels can be **customised** later: colours, stickers, flags, crew characters (could reuse Whiteboard World's custom character portrait idea).
- Unlockables: win cups to unlock new vessels and liveries. The basic starter vessels (Rubber Duck, Lilo, Rubber Ring) and Greg's four original vessels are unlocked from the start.

---

## 5. Obstacles & Track Mechanics

### 5.1 Greg's obstacles and dynamics
| Feature | Behaviour | Skill / counter |
|---|---|---|
| **Whirlpools** *(Greg)* | Swirling vortex that pulls vessels towards its centre and spins them. Falling into the centre stalls you for ~1 s and spits you out. | Enter at the rim, circle with the spin, then carve out on the exit tangent for a **slingshot boost**. Boosting at the right moment also escapes. |
| **Rapids** *(Greg)* | Churning whitewater: turbulent bounce, high speed, **low traction** (you slide more). | Use the smooth "tongue" of fast water between rocks; avoid holes (stoppers) that grab and hold you. |
| **Differing currents around bends** *(Greg)* | Outer bend current is faster; inner bend has slower water and eddies. | Choose apex vs flow depending on vessel, position and items. |
| **Shark attacks** *(Greg)* | A **fin** appears and circles, telegraphing for ~1.5 s with music sting and a fin trail. Then the shark **lunges/chomps**: chucks the racer into the air (losing speed and possibly the held item) or **steals the held power-up**. | Dodge by hopping or carving aside when the fin dives; counter with a paddle bash, a hop onto its back (bonus!), or scare it off with a Life Preserver Shield. Sharks can be **lured** towards rivals with Shark Bait. Cartoon, not scary-gory: the shark is a cheeky character. |
| **Slalom poles** *(Greg)* | Gates of poles suspended over the river. In standard races, gates are **downstream gates** (green) only, so the race keeps flowing downriver. **Upstream gates** (red, passed in reverse direction, whitewater-slalom style) appear **only in Slalom Challenge mode** *(Greg's review, 22 Dec 2026)*, where paddling back upstream is part of the challenge. Optional gates give bonuses; some courses have mandatory gates. | Thread cleanly to build a **combo / boost meter**; clipping a pole slows or spins you and breaks the combo. Perfect combos give a big boost. |
| **Icebergs** *(Greg)* | **Drifting icebergs** float slowly with the current, changing the racing line as they drift. **Calving icebergs** crack (with a loud crack and falling chunks as a warning), then break apart and drop ice into the river, sending out a sudden **wave surge** in a ring. **Partly submerged ice shelves** sit just under the surface as pale blue patches. | **Collisions depend on weight:** heavy, stable craft (Log Flume, Whitewater Raft) can glance off an iceberg or chip off small **bergy bits**, while lighter craft (Surfboard, Barrel, Flamingo) spin out or bounce off. Partly submerged shelves slow and bump boats that ride over them; light, shallow-draft craft skim over more easily. Time your approach to a calving and **surf the surge wave** for a boost, or hop over it. Icebergs drift on the shared flow field, and calving happens on server-scheduled ticks, so every player sees the same ice at the same time. |
| **Sewage & poop obstacles (The Thames)** *(Greg)* | Cheeky, cartoonish hazards on The Thames course, loosely inspired by real storm overflows. **Storm-overflow sewage slicks:** murky brown-green patches that bubble up from riverside overflow pipes, with gurgling sounds and comic stink lines as a warning; driving through one makes your vessel sluggish and slippery for a short time. **Floating poop:** cartoon poop (with little eyes) bobbing in the current; hitting one causes a brief **splatter on your screen**, like the Blooper ink in *Mario Kart*, and a short slowdown. | Steer around slicks and floating poop, or **hop** over floating poop. Watch for bubbles and stink lines before a slick appears. A Life Preserver Shield or a quick Paddles burst clears the splatter and recovers speed. Playful and silly, never gross-out: rounded cartoon shapes, comic sound effects. |

### 5.2 Additional obstacles & track features
| Feature | Behaviour | Skill / counter |
|---|---|---|
| **Waterfalls & plunge drops** | The river drops off a ledge; racers fly through the air and land in a plunge pool with a big splash. | Do air tricks for a landing boost; land flat to avoid a splash slow-down. Some drops hide cave shortcuts behind the curtain of water. |
| **Submerged boulders** | Rocks just under the surface, shown by a pillow of smooth water and ripples downstream. | Read the water and steer around; hitting one bounces and slows you. |
| **Strainers / fallen logs** | Trees fallen across the river. Water flows through, but boats get caught. | Go under/around gaps, or hop over low logs. |
| **Beaver dams / logjams** | Destructible walls of sticks and logs. | Ram through at speed (heavy vessels do it easily), or use an Outboard Motor / boost; breaking one opens a shortcut for everyone behind. |
| **Hippos** | Tropical rivers: hippos surface suddenly with a big yawn, blocking lanes and making waves. | Watch for bubbles/ears first; swerve or hop. Hitting one bounces you high. |
| **Snapping crocodiles** | Crocs on sandbanks snap at passing racers. | Stay in the deeper channel, or time your pass between snaps. |
| **Lock gates & weir spillways** | Canal-style locks open and close on a timer; weirs are small stepped drops. | Time your arrival for open gates, or take the spillway slide (fast but bumpy). |
| **Tidal sandbars** | Shallow banks that appear and disappear with a slow tide cycle. | In shallow water big vessels slow down; light vessels (SUP, surfboard, flamingo) skim over. |
| **Floating docks & split channels** | The river splits around islands, docks and pontoons. | Shortcuts are narrower, with more obstacles; main channel is safer but longer. Docks can be jumped from ramps. |
| **Mist / spray zones** | Waterfall spray or river fog reduces visibility. | Follow the current lines and glowing buoys; a risk for overtakes. |
| **Standing waves & haystacks** | Regular wave trains in rapids. | Hop or surf them for speed; mistimed hits bounce you. |
| **River traffic** | Slow tourist boats, log rafts or ducks to weave through (moving obstacles). | Draft behind them or dodge. |
| **Item buoys** | Floating "?" buoys that give a random power-up when touched; they respawn after a few seconds. | Fight for buoy lines on the racing line. |

### 5.3 Track design rules
- Every course has at least **one current-reading bend**, **one risk/reward shortcut**, and **one signature set-piece** (waterfall, whirlpool field, shark lagoon, slalom run).
- Hazards always **telegraph** themselves visually and with sound.
- Shortcuts are faster but harder, never strictly better.
- Wide enough for 8 racers side by side at the start, narrowing at choke points for exciting overtakes and collisions.

---

## 6. Power-Ups & Item Balance

### 6.1 Greg's assists & power-ups
| Power-up | Type | Effect | Counter |
|---|---|---|---|
| **Outboard Motor** *(Greg)* | Boost | Motor clamps onto the stern for ~4 s of sustained turbo propulsion, with a roar and prop spray. | None needed; rivals can try to hook you while you're fast. |
| **Paddles** *(Greg)* | Boost / recovery | A burst of rhythmic paddle strokes: short speed boost, and instantly recovers from spins or shark hits. Can be stored as up to 3 paddles. | — |
| **Paddle Team** *(Greg)* | Boost | A synchronised crew jumps aboard and paddles in unison for massive acceleration and extra stability for ~3 s. | — |
| **Hook onto another boat** *(Greg)* | Attack / catch-up | Fire a grappling hook / tow rope at a boat ahead to **reel yourself forward**, or at a boat alongside to **yank it off-line**. | Target can brake sharply or carve to snap the rope; Life Preserver Shield blocks it. |
| **Anchor for an opponent** *(Greg)* | Attack | Drop an anchor behind you, or lob it onto a rival ahead, to drag them down to a crawl for ~2 s. Heavy vessels are slowed less. | Hop over a dropped anchor; shield blocks a lobbed one. |
| **Wind Gust in favour or against** *(Greg)* | Boost / trap | **Tailwind:** a gust from behind pushes you (and nearby allies) forward. **Headwind / squall:** a gust or small storm cloud placed on a rival slows them. Light vessels (flamingo, SUP) are affected more. | Duck behind a heavier boat to shelter from headwinds (drafting). |
| **Bore Wave to ride** *(Greg)* | Boost / chaos | Summons a roaring tidal bore wave that sweeps downriver. You can surf it for a long speed ride, and **clever rivals can catch it too**. | Rivals who miss it get lifted and dropped; timing a hop onto the wave face catches it. |

### 6.2 Additional power-ups
| Power-up | Type | Effect | Counter |
|---|---|---|---|
| **Buoy Mine / Floating Barrel** | Trap | Drop a floating buoy mine or barrel behind you; it bobs in the current. Touching it spins the victim. | Watch the water; hop over; shoot it with a hook. |
| **Seaweed Tangle (Oil Slick)** | Trap | A patch of floating seaweed that makes steering slippery and cuts speed. | Steer around; carving helps escape. |
| **Life Preserver Shield** | Defence | A ring buoy orbits you and blocks one hit (anchor, hook, shark, mine). | Multi-hit attacks (bore wave, river monster) break it. |
| **Kraken Tentacle / River Monster** | Leader attack | Blue-shell-style: a giant tentacle rises from the depths and grabs the race leader, dunking them. Racers near the leader get splashed. | Leaders can hold a shield; others hear the rumble and scatter. |
| **Dam Release / Jet Stream** | Boost | A surge of water is released behind you, giving a strong push along the current for a few seconds; nearby racers behind get a smaller push. | — |
| **Shark Bait / Flare** | Attack | Throw bait or a flare that attracts the nearest shark (or spawns one) towards a chosen rival. | Same as shark attacks: dodge or counter. |
| **Fog Horn / Splash Bomb** | Attack | A blast of spray that blinds and wobbles nearby rivals for a moment. | Being far away or shielded. |
| **Double Hull** *(optional)* | Defence | Temporary extra stability: immune to spins for a short time. | — |

### 6.3 Item boxes & rubber-banding
- Items come from **item buoys** placed in rows across the river.
- Each racer holds **one item** (plus a second "reserve" slot as an unlockable option), shown in the HUD with a short roulette animation.
- **Position-weighted probabilities** keep races close and fun for all ages: racers at the back get stronger catch-up items; leaders mostly get defensive or minor items.

| Position (8 racers) | Typical items |
|---|---|
| 1st | Life Preserver Shield, Buoy Mine, Seaweed Tangle, Paddles (single) |
| 2nd–3rd | Paddles, Anchor, Hook, Shield, Buoy Mine, Outboard Motor (rare) |
| 4th–6th | Outboard Motor, Hook, Anchor, Wind Gust, Shark Bait, Paddle Team (rare) |
| 7th–8th | Paddle Team, Bore Wave, Dam Release, Kraken Tentacle / River Monster, Outboard Motor, Wind Gust |

- **Soft rubber-banding on speed** (optional setting): trailing racers get a very small top-speed catch-up (a few %), and leaders never get slowed artificially. Can be turned off for competitive play.
- **Catch-up fairness:** strong leader-targeting items have clear warnings (sound + HUD icon) and a counter.
- **Item strength settings:** Gentle (family), Normal, Chaos.

### 6.4 Multiplayer rules for items
- The **server decides** every item pickup, roll and hit. Clients only show the roulette and effects.
- Hits are checked with **lag compensation** ([11.7](#117-lag-compensation-for-hits-hooks--shark-attacks)): the server tests the hit at the moment the attacker saw it, within a bounded window.
- Item effects are **tick-stamped events**, so every client plays the same animation at the same race time.

---

## 7. Courses, River Biomes & Cups

### 7.1 Launch courses (8) in 2 cups
**Greg's direction:** *"Courses loosely based on real rivers including Thames (slow but with current differences around big London bends), Orange River (SA), Zambezi, Colorado River..."* *(Greg, 22 Dec 2026)*

All launch courses are **loosely based on real, iconic rivers**. They borrow each river's character, scenery and famous features, then add arcade shortcuts, hazards and set-pieces for fun. Greg's four rivers (Thames, Orange, Zambezi, Colorado) are featured prominently. Courses are inspired by real places and are not exact copies.

| Cup | Course (real river) | Biome | Signature features |
|---|---|---|---|
| **Great Rivers Cup** | **1. The Thames (London, UK)** *(Greg)* | Wide, slow tidal city river | **Great opener course.** Slower flow, so **reading current differences around the big sweeping London bends** (fast outer-bend flow vs slack water and eddies on the inside) makes all the difference. Dodge river traffic (tour boats, barges, rowing crews) and bridge piers; thread slalom gates under famous-looking bridges; tide pushes up or down the river. **Sewage and poop obstacles** *(Greg)*: cheeky cartoon **storm-overflow sewage slicks** that slow you down, and **floating poop** that splatters your screen and slows you briefly if you hit it (see [5.1](#51-gregs-obstacles-and-dynamics)). |
| | **2. Orange River (South Africa)** *(Greg)* | Sun-baked desert gorge | Braided channels around islands, boulder gardens, sandy shoals and sandbars, technical rapids. Pick the right braid: fast and rocky, or calm and longer. |
| | **3. Zambezi River (Southern Africa)** *(Greg)* | Big African river and gorge | Roaring whitewater rapids, a dramatic **Victoria-Falls-inspired waterfall plunge drop** with mist and spray, and hippos and crocs lurking in the calm pools. |
| | **4. Colorado River (Grand Canyon, USA)** *(Greg)* | Towering red-rock canyon | Big canyon bends, big standing waves, churning whirlpools, and high-speed split channels around rock islands. |
| **World Waters Cup** | **5. River Severn (UK)** | Tidal estuary | Famous for the real-life **Severn Bore** tidal wave: the perfect showcase for **bore-wave surfing**, with tidal mudflats and sandbars, and wind gusts across the open estuary. |
| | **6. Amazon River (South America)** | Wide jungle river | Wide jungle channels, overhanging strainers and fallen trees, shortcuts through flooded forest, and bull sharks and other river hazards. |
| | **7. Yukon / Glacier Fjord (Alaska / Canada)** | Icy northern river and fjord | Icy meltwater rapids and **Icebergs** *(Greg)*: drifting icebergs, partly submerged ice shelves, and surfable calving wave surges; ice floes, slippery banks, freezing spray. |
| | **8. Timber Flume (Pacific Northwest)** | Steep mountain gorge | Timber-chute log flume sections, beaver dams, slalom canyon, and big drops. (Alternative inspiration: the **Kaituna River, New Zealand**, famous for its waterfall drop.) |

Later cups could add more real-river-inspired courses (e.g. the Nile, the Mekong, the Rhine, the Dart or Tryweryn slalom courses), plus themed twists such as **Jungle Falls** (night course with glowing water), **Volcano River** (lava-warmed steam vents), **City River Festival** (fireworks, cheering crowds), **Haunted Swamp** (ghost boats, fog).

### 7.2 Course pipeline
- Block out the river spline and banks in **greybox** first; test flow and section times with a debug boat.
- Tune flow-field curves (bend currents, rapids, eddies) with debug overlays showing current arrows.
- Then art pass: terrain, foliage, props, water materials, lighting.
- Target time per **section**: **60–90 s**; 3 timed sections ≈ 3–4.5 min per point-to-point race.
- River courses are **point-to-point** (start upstream, finish downstream). Loops are only used for lake courses or a log flume with a lift hill ([2.2](#22-race-structure)).

---

## 8. Game Modes

| Mode | Players | Description |
|---|---|---|
| **Grand Prix** | 1–8 (+ bots) | A cup of 4 courses; points per finishing position (e.g. 15-12-10-8-6-4-2-1); podium and trophy ceremony. Difficulty: Gentle / Rapid / Torrent. |
| **Race (VS)** | 2–8 (+ bots) | Single point-to-point races with custom rules: items on/off, number of sections, teams. |
| **Time Trial** | 1 (+ online ghosts) | Race alone against the clock; save ghost replays and race friends' ghosts. Leaderboards later. |
| **Slalom Challenge** *(Greg's slalom poles)* | 1–8 | Score attack through slalom gates: clean gates add points and combo multipliers, missed/clipped gates cost time penalties. Race or time-trial format. |
| **Free River / Battle** | 2–8 | Open river arenas (e.g. a lake with islands and whirlpools) where players pop each other's 3 balloons with items, or collect floating rubber ducks. Last afloat / most ducks wins. |
| **Shark Survival** *(new, optional)* | 1–8 | Stay ahead of a rising shark frenzy; sharks get bolder as the race goes on. |
| **Team Relay** *(new, optional)* | 4–8 | Teams of 2 swap vessels at checkpoints. |

**Local play:** **split-screen** for 2 (later 4) players on one PC, built **early** because it needs no networking and is instant couch fun *(Greg's review)*; **LAN play** with zero internet latency; **online play** through hosted servers or invite codes.

---

## 9. Audio & Visual Direction

### 9.1 Visual style
- **Vibrant, stylised, slightly cartoon 3D**, like modern kart racers: saturated colours, chunky readable shapes, expressive characters.
- **Water is the star:**
  - Stylised water shading with depth-based colour (clear shallows → deep blue/green), shoreline foam, and flow-mapped currents that visibly move downstream.
  - **Foam**: whitewater in rapids, foam trails behind boats, whirlpool foam spirals.
  - **Dynamic wakes**: each vessel leaves a wake (foam + wave displacement) that others can surf.
  - **Real-time reflections** (screen-space on lower presets, higher-quality reflections on Ultra) and **refraction** so submerged rocks and fish shimmer below the surface.
  - **Particle spray**: paddle splashes, waterfall mist, rapids spray, motor rooster tails, shark splash.
- **Characters:** fun animal and human racers (otters, beavers, ducks, pelicans, paddlers), with celebrations, wobbles and wipeouts.

### 9.2 Quality presets (same gameplay everywhere)
| Feature | Low (ordinary PCs) | Medium | High (Jasper's NVIDIA PC) | Ultra |
|---|---|---|---|---|
| Water shading | Depth colour + flow normals | + shoreline foam | + refraction, wakes | + better refraction, foam detail |
| Reflections | Sky/cubemap | Screen-space (low) | Screen-space (high) | High-quality / planar or ray-traced where supported |
| Particles / spray | Reduced count | Medium | Full | Full + mist volumes |
| Shadows | Low-res | Medium | High | Highest, long distance |
| Anti-aliasing | FXAA / TAA | TAA | TAA / DLSS-quality upscaling where available | DLSS / TAA |
| Target | 60 FPS at 1080p on integrated / older GPUs | 60 FPS | 120+ FPS at 1920×1200 | 120+ FPS |

Presets change **visuals only**, never physics or networking, so players on Low and Ultra race fairly together.

### 9.3 Audio
- Rushing water that changes with speed and rapids; deep roar near waterfalls; eerie swirl in whirlpools.
- Vessel sounds: paddle strokes, outboard motor buzz, airboat fan, barrel clonks.
- **Shark theme** (like *Jaws*) as the telegraph; crowd cheers at the finish.
- Upbeat, adventurous soundtrack per biome; music speeds up in the final section.
- Voice barks from racers and a cheeky race commentator (optional).

---

## 10. Engine (Godot 4.7.2, locked) & Performance Targets

### 10.1 What the engine must deliver
1. **Top-tier 3D graphics** for stylised water: custom shaders, particles, reflections, refractions, good lighting.
2. **High, stable frame rates** on both a powerful NVIDIA PC (Jasper's Asus V16, 1920×1200) and a less powerful PC (Greg's).
3. **Built-in or proven real-time multiplayer** over UDP with support for client prediction, reconciliation and lag compensation.
4. **Deterministic fixed-tick simulation** we control.
5. **Reasonable for a small family team** to learn and build with, ideally building on what they already know.

### 10.2 Comparison
| Criterion | **Unreal Engine 5** (C++ / Blueprints) | **Unity 6** (URP / HDRP, C#) | **Godot 4.x** (Forward+, GDScript / C# / C++) | **Custom / Rust (Bevy)** |
|---|---|---|---|---|
| Graphics ceiling (water, particles, lighting) | **Highest**: Niagara particles, strong water plugin, Lumen/reflections, Nanite | **Very high**: URP for stylised, HDRP for high-end; Shader Graph; VFX Graph | **Good**: Forward+ renderer, custom shaders; fewer high-end water/VFX tools built in | Depends entirely on what we build; large effort to reach parity |
| Stylised look | Excellent, but easy to drift towards heavy realism; needs care to stay light | Excellent for stylised; URP is efficient | Good; the team already makes good-looking art in Godot (Whiteboard World) | Possible, lots of work |
| Performance on weaker PCs | Good if settings are tuned; heavier baseline (bigger runtime, shader compilation stutter risk unless pre-cached) | Good; URP scales down well | Good; lightweight runtime | Could be excellent, but only after much engineering |
| Multiplayer networking | **Built-in replication**, dedicated server support, Iris replication; prediction via Character Movement (for characters) or custom / Network Prediction plugin for vehicles | No single built-in prediction stack; **FishNet** (free) or Netcode for GameObjects + custom prediction; Unity Transport (UDP) | High-level multiplayer API over ENet (UDP); prediction/reconciliation must be written by the team | Full control (e.g. Renet, Lightyear), but everything from scratch |
| Physics determinism | Chaos physics is not deterministic across machines by default; would use custom arcade physics | PhysX not deterministic across machines; custom arcade physics | Godot physics not deterministic across machines; custom arcade physics | Custom physics by design |
| Build size / install | Large editor (~tens of GB), larger builds | Medium | **Small** (single ~100 MB editor, small builds) | Small |
| Learning curve for this team | Steepest (C++, large editor) | Medium (C#) | **Lowest**: Jasper and Greg already build Whiteboard World in Godot 4.7 | Highest |
| Licence cost | Free until revenue threshold, then royalty | Free under revenue threshold; licensing terms have changed before | Free, MIT, open source | Free, open source |
| Dev speed for small team | Slower to start, very powerful later | Good | **Fastest for this team** | Slowest |

### 10.3 Decision: Godot 4.7.2, locked for Sprint 0
> **Engine: Godot 4.7.2 (Forward+ renderer, built-in ENet UDP networking). Locked for Sprint 0, decided by Greg, 22 Dec 2026.**

Why: Godot 4.7.2 is installed on the dev computer with its Windows export templates, so the dev team can compile, run automated physics and netcode tests, and ship playable Windows `.zip` builds every sprint. It is lightweight and free, Jasper and Greg already build Whiteboard World in it, and its Forward+ renderer supports the custom stylised water shaders in [section 9](#9-audio--visual-direction). Sprint 0 still checks the water look and FPS on both PCs (see [DEV_PLAN.md](DEV_PLAN.md)).

*Original comparison notes, kept for the record:*

**Primary recommendation: a native engine with UDP networking and custom shaders, chosen in this order of preference:**
**Primary recommendation: a native engine with UDP networking and custom shaders, chosen in this order of preference:**

1. **Unity 6 (URP) + custom stylised water shader + FishNet (UDP)**, as the **best balance** of high-end stylised graphics, scalability down to weaker PCs, proven prediction-friendly UDP networking, and manageable learning for a small team. URP gives vibrant stylised water with foam, wakes, refraction and reflections without UE5's heavier baseline, which matters for Greg's less powerful PC.
2. **Unreal Engine 5**, if the top priority is the **absolute highest graphics ceiling** and built-in dedicated-server replication, and the team accepts a steeper C++/Blueprint learning curve, larger installs and more tuning to keep weaker PCs smooth.
3. **Godot 4.x (Forward+)**, the **familiar option**: Jasper and Greg already know it from Whiteboard World, it is lightweight and free, and it can produce attractive stylised 3D with custom water shaders. Its high-end water/VFX tooling and ready-made prediction networking are weaker, so more of the water look and netcode would be hand-built. It is acceptable **only if** the Phase 0 prototype proves it hits the graphics and 60 FPS targets on both PCs.

**Custom / Rust (Bevy)** is not recommended: too much engine work before the game is fun.

**Original proposed decision process (superseded by Greg's decision above):** in Phase 0, build the same greybox river + one boat + LAN two-player test in the top candidate(s) for a short time-boxed spike (e.g. 1 week each for Unity URP and Godot, UE5 only if wanted), measure FPS on both PCs and look at water quality, then lock the engine.

> Note: the **simulation and networking rules in section 11** are what make multiplayer smooth, and they apply in Godot.

### 10.4 Why browser / WebGL is rejected
- **Browser overhead and limits:** WebGL/WebGPU in a browser has less predictable performance, stricter memory limits and can throttle background tabs.
- **Networking:** browsers cannot use raw UDP directly. WebRTC data channels can be unreliable-ordered but add complexity and overhead; WebSocket is TCP, where one lost packet stalls later packets (**head-of-line blocking**), causing visible stutter. JSON-over-HTTP polling is far worse: high latency, high overhead and jitter.
- **Graphics:** fewer high-end rendering features and less control than native.
- Whiteboard World's web server (Cloudflare Worker + Durable Object, JSON messages) suits a turn-light drawing app, but not a 60 Hz real-time racer.

### 10.5 Performance targets & budgets
| Metric | Target |
|---|---|
| Frame rate, Jasper's NVIDIA PC (1920×1200, High/Ultra) | 120 FPS typical, never below 90 |
| Frame rate, Greg's PC (Medium/Low) | Solid 60 FPS, never below 55 |
| Frame-time hitches | No hitch > 33 ms during a race (shader pre-caching, pooled effects) |
| Simulation tick | Fixed 60 Hz on server and clients |
| Input-to-screen latency (local steering) | ≤ 1 frame + input delay (local prediction) |
| Load time into a race | ≤ 10 s |
| Memory | ≤ 4 GB RAM on Low preset |

Profiling is part of every milestone: record FPS and frame times on **both** PCs.

---

## 11. Zero-Lag Multiplayer Architecture

### 11.1 Principles
1. **The local boat never waits for the network.** Your steering, paddling and boosts happen immediately on your own PC (client-side prediction).
2. **The server is the referee.** It runs the authoritative simulation and decides collisions, items, sharks and finishing order.
3. **Remote boats are drawn slightly in the past and interpolated**, so they glide smoothly even if packets arrive late or out of order.
4. **Water behaves identically everywhere**, from shared deterministic flow-field data.
5. **UDP, not TCP/HTTP**, for real-time state.

### 11.2 Topology
```
                 ┌───────────────────────────────┐
                 │  Authoritative Server         │
                 │  (dedicated cloud server, or  │
                 │   host's PC as listen server) │
                 │  60 Hz fixed simulation       │
                 └──────────────┬────────────────┘
            UDP snapshots 30 Hz │  ▲ UDP inputs 60 Hz
        ┌───────────────┬───────┴──┴──────┬───────────────┐
        ▼               ▼                 ▼               ▼
   ┌─────────┐     ┌─────────┐       ┌─────────┐     ┌─────────┐
   │Client A │     │Client B │       │Client C │     │  Bots   │
   │predicts │     │predicts │       │predicts │     │(server) │
   │own boat │     │own boat │       │own boat │     └─────────┘
   └─────────┘     └─────────┘       └─────────┘
```

| Play type | How it works | Latency |
|---|---|---|
| **LAN** | One PC hosts (listen server); others join by LAN discovery or IP | ~1–5 ms, effectively zero lag |
| **Online, hosted listen server** | A player's PC hosts; friends join via invite code; NAT punch-through / relay service of the networking library (e.g. Steam Networking Sockets relay) | Depends on host's connection |
| **Online, dedicated server** | Small cloud servers in a few regions run headless builds; matchmaking or private lobby codes | Lowest and fairest for internet play |
| **Split-screen** | One PC, several controllers, no network | Zero |

### 11.3 Transport
- **UDP-based real-time transport**: **ENet (built into Godot 4.7.2, `ENetMultiplayerPeer`)**; optionally Steam Networking Sockets for relay / NAT punch-through.
- Separate **reliable** channel (lobby, race start, item pickups, results) from **unreliable sequenced** channel (inputs, snapshots).
- Optional **relay** for players behind strict NATs.

### 11.4 Tick & snapshot rates
| Item | Rate |
|---|---|
| Simulation tick (server + client) | **60 Hz** fixed |
| Client → server input packets | 60 Hz (each packet also repeats the last 2–3 inputs for loss protection) |
| Server → client snapshots | **30 Hz** default (20–60 Hz configurable) |
| Interpolation delay for remote boats | ~2 snapshot intervals (~66 ms at 30 Hz), adaptive to jitter |

### 11.5 Client-side prediction & server reconciliation
```
Client:  input ─► simulate immediately ─► render own boat (no waiting)
                   │
                   └─► send input (tick N) ─► Server simulates tick N ─► snapshot (state at tick N, last processed input N)
                                                                              │
Client:  ◄──────────────────────────────────────────────────────────────────┘
         compare server state at tick N with saved predicted state at tick N
         if different beyond tolerance: rewind to server state, replay inputs N+1..now
         smooth any small visual correction over ~100 ms
```
- The client keeps a ring buffer of its recent inputs and predicted states.
- Small corrections are smoothed visually; large corrections (e.g. after a collision decided by the server) are blended quickly but without a visible snap where possible.

### 11.6 Entity interpolation for remote vessels
- Remote boats, sharks, floating mines and bore waves are rendered from a buffer of recent snapshots, **interpolated** between the two snapshots around the render time.
- If a snapshot is late, **extrapolate** briefly (≤ 100 ms) using velocity, then ease back.
- Result: remote boats glide with no jitter or rubber-banding.

### 11.7 Lag compensation for hits, hooks & shark attacks
- Hits are decided by the server. When a player fires a hook or drops an anchor, the server **rewinds** other racers to where the attacker saw them (based on the attacker's view delay), within a maximum window (e.g. 200 ms), tests the hit, then restores.
- Shark lunges are scheduled by the server at a future tick and announced to clients in advance (fin telegraph), so every player sees the same warning and timing regardless of ping.
- Fairness cap: very high ping (> 250 ms) gets no extra rewind advantage.

### 11.8 Deterministic shared river flow field
- Flow-field data (spline, curves, textures, feature zones) is part of the course asset and identical for all players; a **hash of the course data + game version** is checked when joining, so mismatched versions can't race.
- Flow evaluation uses tick number and position only, never local frame time.
- Dynamic water events (bore wave, dam release, tide cycle, lock gates) are **server events with a start tick**, so every client animates them at the same race time.

### 11.9 Bandwidth & network budgets
| Budget | Target |
|---|---|
| Input packet (client → server) | ≤ 32 bytes (+ repeated inputs) → ~15–25 kbps up per client |
| Snapshot per vessel | ~30–40 bytes compressed (quantised position, rotation, velocity, state flags) |
| Snapshot for 8 racers + events | ≤ ~400 bytes → ~100 kbps down at 30 Hz |
| Packet loss | Inputs repeated; snapshots tolerate loss; the pass mark is smooth at 2% loss, and 5% loss should still look smooth |
| Ping indicator | Shown in lobby and optional in race; colour-coded connection quality icon |

### 11.10 Disconnects, reconnects & bots
- A dropped player is replaced by a **bot** after ~3 s; the player can **reconnect** within the race (e.g. 60 s) with a session token and take back control.
- **Bots / AI fill** small lobbies up to the chosen racer count, with difficulty matched to the lobby and rubber-band rules like human players.
- Server detects silent drops with heartbeat timeouts.

### 11.11 Anti-cheat (basic)
- Server validates inputs (rates, ranges), speed limits and item use; clients can't grant themselves items or speed.
- Enough for friendly play; stronger measures only if the game goes public with leaderboards.

### 11.12 Network testing & the "no lag" pass mark
**Greg (22 Dec 2026):** *"What does 'no lag' mean? Online play can hide delay, not remove it. Set a pass mark, such as 'smooth at 150 ms ping with 2% packet loss'."*

> **Pass mark for "no lag": smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss.**

"Smooth" means: your own steering responds instantly (predicted locally), remote boats glide without visible rubber-banding or snapping, bumps and rams between boats look and feel fair, and wake/wave surfing works without jitter or corrections you can see. Sprint 0 must pass this on steering, **2-boat ramming/bumping** and wake surfing.

- Built-in **network simulator**: add artificial ping (50/100/200/300 ms), jitter and packet loss (1–10%) in debug builds.
- Automated test: two or more headless clients race, bump/ram, and surf wakes with simulated bad networks; the pass-mark run is **150 ms RTT + 2% packet loss**; check for corrections, desyncs, unfair bumps and finish-order agreement.
- Playtest checklist on Jasper's and Greg's PCs over LAN and internet.

---

## 12. UI/UX & Accessibility

### 12.1 Screens
- **Title → Main menu:** Single Player, Multiplayer (LAN / Online / Split-screen), Time Trial, Options, Credits.
- **Vessel & racer select** with the 4 attribute bars (Stability, Straight-line speed, Manoeuvrability, Mass) and a rotating 3D preview on water.
- **Course / cup select** with course map preview showing currents and hazards.
- **Lobby:** player list, ping, vessel picks, ready status, invite code, bot fill toggle.
- **Race HUD:** position (e.g. "3rd"), section counter ("Section 2/3"), timer, item slot, boost / slalom combo meter, minimap of the river with racers and hazards, speed, wrong-way warning, connection icon.
- **Results:** finishing order, times, points, highlights (best slingshot, longest combo).

### 12.2 Accessibility
- Colour-blind-friendly slalom gates and item icons (shapes + colours).
- Subtitles for commentator and sound cues (shark warning icon).
- Assist options: auto-accelerate, steering assist, auto-balance, reduced screen shake, reduced flashing.
- Remappable controls; full controller and keyboard support.
- Text readable at 1280-wide screens and larger.

---

## 13. Risks & Open Decisions

### 13.1 Risks & mitigations
| Risk | Mitigation |
|---|---|
| Godot 4.7.2 (locked for Sprint 0) falls short on graphics or weak-PC performance | Sprint 0 checks water look and measures FPS on both PCs; if it misses the bar, Greg and Jasper revisit the choice |
| Network jitter causes visible rubber-banding | Prediction + reconciliation + interpolation from day one (Sprint 0), network simulator tests against the pass mark (150 ms RTT + 2% packet loss) |
| Boat-to-boat bumps feel wrong because rivals are drawn in the past (~2.5 m offset at 100 ms ping and 15 m/s) | Soft water-cushion separation + server-authoritative mass-weighted bump impulses; 2-boat ramming tested in Sprint 0 ([3.7](#37-boat-to-boat-bumping--ramming)) |
| Scope too big before anyone plays it | Tight first playtest: 1 river (The Thames), 3 boats, 4 items and sharks, then playtest ([ROADMAP.md](ROADMAP.md)) |
| 3D models, animation and sound have no owner | Dedicated **3D Models, Animation & Sound** workstream ([DEV_PLAN.md](DEV_PLAN.md) §2) |
| Water physics desync between players | Deterministic shared flow field, version/course hash checks, desync detection in tests |
| Stylised water looks great on High but poor on Low | Design Low preset early; check on Greg's PC every milestone |
| Power-ups feel unfair to younger players | Telegraphs, counters, Gentle item setting, position-weighted items |
| Scope too big for a small team | Smaller roadmap phases, split-screen early, online play as its own phase; greybox fun first; ship playable builds early |
| Shader compilation stutter | Pre-cache / pre-warm shaders on first launch and loading screens |

### 13.2 Open decisions for Greg & Jasper
1. ~~**Working title:**~~ **Decided:** *Keersy River Race* (22 December 2026).
2. ~~**Engine:**~~ **Decided:** **Godot 4.7.2**, locked for Sprint 0 (Greg, 22 Dec 2026).
3. **Target platforms:** Windows PC only at first, or also Steam Deck / split-screen from the start?
4. **Players per race:** 8 at launch (proposed) or 12?
5. **Online hosting:** start with LAN + hosted listen server, and add dedicated cloud servers in Phase 3 (proposed)?
6. **Art style:** cartoon animals and paddlers, or human racers?
7. **Tone of sharks:** cheeky cartoon sharks (proposed) — confirm it's fun rather than frightening for younger players.
8. ~~**GitHub home:**~~ **Done:** the spec and code live in [keersyj/river-race](https://github.com/keersyj/river-race).
9. ~~**Stability vs capsizing for Kayak and Giant SUP:**~~ **Resolved** using Greg's capsizing brief and 4 key attributes: **Giant SUP = Stability 5, Mass 4** (high Stability and high Mass, harder to flip); **Kayak = Stability 2, Mass 1** (low Stability and low Mass, tips easily, and easy to bump). The capsize table ([3.5.1](#351-stability-sets-the-capsize-threshold)) and fleet table ([4.2](#42-the-fleet)) now agree.

---

## 14. Appendix: Ideas Credit List

| Idea | From |
|---|---|
| Multiplayer river race like *Mario Kart*, racing down rivers on vessels | Greg (22 Dec 2026) |
| Vessels: Log Flume, Giant SUP, Kayak, Surfboard | Greg |
| Basic starter vessels: Rubber Duck (Giant Inflatable Rubber Duck), Lilo (Inflatable Air Mattress / Pool Lounger), Rubber Ring (Inflatable Swim Ring / Tube) | Greg (22 Dec 2026) |
| Whirlpools, rapids, differing currents around bends | Greg |
| Shark attacks, slalom poles, icebergs | Greg |
| Courses loosely based on real rivers: Thames (slow, with current differences around the big London bends), Orange River (SA), Zambezi, Colorado River | Greg (22 Dec 2026) |
| The Thames should include poop and sewerage obstacles | Greg (22 Dec 2026) |
| Capsizing should be the main delay risk; some vessels much more stable than others; a capsized player must watch the animation of getting back on board before proceeding | Greg (22 Dec 2026) |
| Outboard Motor, Paddles, Paddle Team, Hook onto another boat, Anchor for an opponent, Wind Gust in favour or against, Bore Wave to ride | Greg |
| No lags in multiplayer, nice and smooth; no platform or engine that compromises performance or graphics quality | Greg |
| Key vessel attributes: Stability, straight-line speed, manoeuvrability, mass affecting collisions/bumps | Greg (22 Dec 2026) |
| Point-to-point races in 3 timed sections for rivers; loops only for lakes or a log flume with a lift | Greg (22 Dec 2026) |
| Boat-to-boat bumping must be designed and tested in Phase/Sprint 0 (interpolation offset) | Greg (22 Dec 2026) |
| Wakes as real gameplay (surf for boost; sideways crossings nudge stability) | Greg (22 Dec 2026) |
| A hard "no lag" pass mark: smooth at 150 ms ping with 2% packet loss | Greg (22 Dec 2026) |
| Tight first playtest (1 river, 3 boats, 4 items, sharks); split-screen earlier; smaller phases with online play on its own; an owner for 3D models, animation and sound | Greg (22 Dec 2026) |
| Rebalance Kayak and Flamingo; upstream slalom gates in Slalom mode only; hippos and crocs on the Zambezi roadmap; fix the Space bar conflict; doc tidy-ups | Greg (22 Dec 2026) |
| Engine: Godot 4.7.2 for Sprint 0 | Greg (22 Dec 2026) |
| Extra vessels, obstacles, power-ups, courses, modes and technical design | Added in this draft for Greg & Jasper to review |
