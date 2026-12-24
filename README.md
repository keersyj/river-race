# Keersy River Race

*A fun multiplayer arcade river racing game in the spirit of Mario Kart, racing down dynamic, flowing rivers instead of asphalt tracks.*

Race downstream with friends on a **log flume**, **giant SUP**, **kayak**, **surfboard**, **rubber duck**, **lilo**, **rubber ring** and more. Read the currents around bends, slingshot out of whirlpools, thread downstream slalom gates, dodge shark attacks, weave past drifting and calving icebergs, and throw anchors, hooks, wind gusts and bore waves at your rivals.

**Top requirement (Greg, 22 Dec 2026):** *"It must be no lags in multiplayer and nice and smooth. Do not use a platform or engine that will compromise performance or graphics quality."*

**"No lag" pass mark (Greg, 22 Dec 2026):** **smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss.**

**Engine:** **Godot 4.7.2, locked for Sprint 0** (decided by Greg, 22 Dec 2026).

## What's New in v0.4.3 — Mobile FPS Deep Optimization

- **15x faster Thames river lookups:** Fixed `ThamesRiverFlowField` spatial grid (single midpoint segment registration, zero-alloc search), switched hot per-frame callers to `sample_at_near_s()`, and cached `ThamesTraffic.poses_at_tick()` per simulation tick.
- **Zero physics catch-up spiral & smart mobile Web defaults:** Capped `max_physics_steps_per_frame.web = 2`, auto-detected Android/iOS mobile Web (`QualitySettings.is_mobile_web()`) to default phones to `LOW`, lowered mobile 3D scale floor to target ~1.25x effective DPR, and capped Web directional shadow maps at `1024`.
- **Boat batching & massive triangle cuts:** Batched static boat hull details, paddles, and racer torso/legs; turned off shadows on Zambezi greenery and small boat parts; chunked Zambezi `TropicalGreenery` with `visibility_range_end` and low-poly geometry; reduced mine, buoy, `FinishBanner`, and `Bridge2` tessellation; switched river water to opaque rendering; and throttled idle `TouchControlsOverlay` redraws.
- Main Menu version badge & subtitle now show **v0.4.3**.

## What's New in v0.4.2

Jasper's playtest notes plus the v0.4.2 Thames obstacles from the roadmap:

- **Paired Power-Up Buoys (The Thames & Zambezi Gorge):** Fewer buoy stations (9 per course instead of 16 scattered buoys). **4 stations on each course are side-by-side pairs**: two buoys at exactly the same distance along the river, about 8 m apart across the channel, so two racers side by side can each grab one, or you choose left or right. 13 buoys per course, all in open navigable water. Driving between a pair collects only the closest buoy, never both.
- **Backflip moved off `Space`:** `Space` (P2 `.`, gamepad `A`, touch **JUMP / DIVE**) now **only hops and dives underwater**, so you can dive cleanly under Humpback Whales and Sharks without accidentally flipping. **Backflip** is now **`B`** for P1, **`;`** for P2 in split-screen, **R3** (right stick click) on gamepad, and a dedicated **FLIP** touch button.
- **Upriver Thames Rowing Sculls:** 4 animated racing sculls row *upriver* through distinct sections of The Thames at about 4.7–5.3 m/s in clear side lanes, so you see them coming and weave around them. Glossy navy/white shells with varnished decks, sliding seat, aluminium outriggers, dipping and feathering club-colour oar blades with splashes, and a rower in Thames club hoops and cap leaning through the stroke. Bumping one slows and knocks you sideways; a hard head-on hit can capsize you; **diving underwater lets you pass cleanly underneath**. At the end of its stretch each scull fades out and loops back, always rowing upriver.
- **Cruising Thames Narrowboats:** 3 classic narrowboats (forest green or crimson, cream coachline and gold trim, curved cabin roof, brass chimney, brass-rimmed portholes, bow cratch with coiled rope, stern tiller and foam wake) cruise slowly upriver along the bank lanes at 2.0–2.4 m/s. Bumping the side deflects and slows you with a wooden hull thud; a head-on hit knocks you back. You are always pushed clear, so a narrowboat never traps you.
- **Fully deterministic traffic:** every scull and narrowboat position comes only from the race clock, so Solo, Split-Screen and LAN stay in sync with no extra network traffic.
- **Incoming Whale / Shark dive warning:** when a Whale or Shark is homing in on you and within about 55 m (around 2 seconds before impact), a pulsing banner reads **WHALE INCOMING — PRESS SPACE TO DIVE!** or **SHARK INCOMING — PRESS SPACE TO DIVE!** (touch: **HOLD JUMP TO DIVE!**), with a short two-tone warning sound. It disappears as soon as the creature passes, is dodged, or hits.
- Main Menu version badge & subtitle now show **v0.4.2**.

## What's New in v0.4.0

- **Two-Slot FIFO Power-Up Queue (HUD + Netcode):** Replaced the single item slot with **2 strict FIFO slots**. **Slot 1 (Primary)** is rendered bigger on the HUD with a custom stylized vector icon and is always used next; **Slot 2 (Secondary)** sits compactly beside it and immediately shifts into Slot 1 when Slot 1 is fired. Players cannot choose Slot 2 directly. Both slots, active boosts, and cannon salvo state sync deterministically in the 91-byte `VesselState` wire packet.
- **All 6 Overhauled Power-Ups with Sculpted 3D Models:**
  - **Anchor:** Same drag & hold-Clear removal, now targeting the **rival closest to you** (minimum horizontal distance).
  - **Cannon:** Mounts a cast-iron naval bow cannon with brass bands and fires **5 iron cannonballs** straight ahead with a **1.0-second gap** between shots (muzzle flash + smoke puff on each shot); hitting a rival capsizes them!
  - **Humpback Whale:** Spawns a sculpted lofted 3D Humpback Whale (wet slate-blue back, pleated pale belly, knobby rostrum, long white-edged flippers, beating notched tail fluke & twin mist spout) charging at **80 km/h (22.22 m/s)** at the rival directly ahead of you. Shown live on the **Course Minimap**; cleanly dodgeable by timing an underwater dive!
  - **Shark Attack:** Spawns a sculpted lofted 3D Great White Shark (counter-shaded steel-grey/white torpedo body, gill slits, tall curved dorsal fin slicing the water, swishing crescent tail & foaming wake) charging at **105 km/h (29.17 m/s)** at the **1st-place leader**. Shown live on the **Course Minimap** with an urgent red dorsal-fin marker; cleanly dodgeable by timing an underwater dive, and if it hits, it capsizes the leader for **1.4× normal capsize time**!
  - **Outboard Motor:** Mounts a glossy stern 3D Outboard Motor with racing stripe, spinning 3-blade brass propeller, and frothy whitewater rooster tail, strongly boosting your speed for **6.0 seconds**.
  - **Energy Drink:** Grants a snappy **1.5-second** speed burst with an electric-cyan/lime fizzy speed trail (shorter and smaller than the Outboard Motor).
- **More Frequent Buoys & Position-Weighted Loot Odds:** Increased power-up buoys by +33% on both The Thames and Zambezi Gorge (16 buoys each, 3.8 s respawn). **1st place** never receives Outboard Motor, Humpback Whale, Cannon, or Shark Attack (**75% Energy Drink, 25% Anchor**); **last place** rarely gets Energy Drink (**5%**) and often gets **Outboard Motor (40%)** plus strong Shark Attack (22%), Humpback Whale (15%), and Cannon (12%) odds, with smooth rubber-banding across middle positions.
- Main Menu version badge & subtitle now show **v0.4.0**.

## What's New in v0.3.10

- **Barnes Railway Bridge rebuilt to match Greg's photo of the real bridge:** Three spans cross the Thames between two chunky square Victorian brick/stone river piers, with brick abutments and the brick approach viaduct continuing inland on both banks. Above the deck, three pale cream bowstring truss arches rise over the three spans on **both** the upstream and downstream sides of the railway deck, each with a charcoal curved top chord, vertical web posts and diagonal lattice bracing, plus cream pilaster posts above the piers. A flat cream horizontal side-girder fascia runs across all three spans, with the railway tracks on top and a subtle pedestrian walkway rail on the downstream side. Below the deck, three matching pale cream cast-iron arch ribs on each face curve down into the piers, with open vertical spandrel ribs up to the deck underside. The piers have dark weathered brick bodies, cream stone corner quoins and face pilasters, a stepped stone cap at deck level and dark waterline cutwater bases. All repeated bridge parts are batched into 8 meshes (10 nodes instead of 216), so the Thames build stays fast (about 0.4 s headless). The solid pier colliders and their coordinates are unchanged. Hammersmith Bridge and Harrods Depository are untouched.
- Main Menu version badge & subtitle now show **v0.3.10**.

## What's New in v0.3.9

- **Continuous "boing boing" fixed:** The 0.28 s one-shot that repeated throughout every race was `paddle_stroke`. The old synthesized stroke mixed in four rising sine "bubble chirps" (540 -> 1850 Hz), was peak-normalised to 0 dBFS and played at gain 1.24 with alternating left/right pitch, so every paddle stroke sounded like a bouncy "boing" about twice a second, louder than the brook. `paddle_stroke` is now a soft, real water splish sliced from Greg's Sample 2 rowing recording (0.30 s, peak -4 dBFS), played at a gentle 0.42. On the Zambezi there was a second source: the player boat can ride alongside an AI boat in hull contact for seconds, and each rubbing contact produced a small bump impulse every 1-2 ticks, so `boat_bump` + `splash_small` played about 4 times a second. Boat-bump sounds now play only for the local player's meaningful impacts (impulse >= 0.75) and at most once every 0.5 s (Solo, Split-Screen and LAN).
- **Sample 4 babbling brook clearly audible:** In v0.3.8 `river_ambience` was quiet in the file itself (RMS -26.3 dBFS, -25.2 LUFS) and was then played at only ~0.20 linear (~-14 dB), so the brook came out around -40 dBFS, inaudible on a phone speaker, while paddle and bump sounds peaked near 0 dBFS. The same Sample 4 loop is now loudness-normalised (-13 LUFS, RMS -14.1 dBFS, peak -2.9 dBFS, loop seam preserved) and played at ~0.57-0.65 linear, about -18 dBFS RMS while cruising. The waterfall sound is unchanged.
- **Loading progress bar now advances through stages:** After the Main Menu handed its launch overlay to the scene tree root, the overlay animation script looked up the progress bar and status label with `find_child()`, which by default only finds nodes owned by the overlay. The overlay's children are created in code and have no owner, so the lookup returned nothing and the bar stayed at its starting sliver while the status text never changed. The lookup now includes unowned children, and the bar is a real staged progress bar: 15% "Opening course..." (menu tap), 20% "Loading course...", 35% "Building river current & flow field...", 60% "Shaping riverbanks, bridges & scenery...", 80% "Launching vessels & pilots...", 95% "Preparing water & sound...", 100% "Ready! Dropping into the river..." with a short beat before the 3D river appears.
- Main Menu version badge & subtitle now show **v0.3.9**.

## What's New in v0.3.8

- **PLAY SOLO launch-screen freeze fixed:** In v0.3.7 the Thames race froze the browser for a long time on the launch screen (about 41 s of blocked main thread in headless desktop Chrome, longer on phones). Two causes: the Thames river mesh was built twice (once by ThamesRiverMesh._ready() and again by the explicit build() right after add_child()), and every one of the ~15,700 water vertices ran the full river closest-point grid search (sample_at(), about 1 ms each). The mesh is now built once, before it enters the tree, and the water vertices use a hinted local search (sample_at_near_s()) that returns exactly the same samples. Headless Thames scene build: about 30 s -> about 1.7 s.
- **Launch screen stays alive while the race builds:** The Main Menu now hands its launch overlay to the scene tree root, so it survives the scene change, and the race builds in stages across frames ("Preparing the river...", "Launching the boats...", "Drawing the 3D river...") with the progress sweep and dots still animating between stages. The overlay is removed once the 3D race is drawn. The longest single main-thread block after tapping PLAY SOLO dropped from about 41 s to about 3.5 s (that remaining block is the first 3D frame drawing / shader compile).
- **Loud continuous noise fixed:** In Solo / Split-Screen the local bump step resolved every pair of boats on every physics tick without checking whether their hulls touched, and BumpResolver.resolve() still returns events for boats that are apart. So the boat "BOING" (boat_bump, gain 1.38) and splash_small (gain 0.92) played on every tick, about 60 times a second, which sounded like loud continuous noise on top of the brook. The local step now uses the same are_touching() guard as LAN play, so bump sounds only play on real contact. During a normal Thames race the only continuous sound is now the gentle Sample 4 brook (river_ambience, browser loop gain about 0.19-0.22, roughly -14 dB); rapids, waterfall, whirlpool and underwater loops stay stopped on the Thames. No water_wake loop exists, and the old v0.3.6 HTML audio brook element is not created, so nothing plays twice.
- Main Menu version badge & subtitle now show **v0.3.8**.

## What's New in v0.3.7

- **Mobile-friendly Main Menu for phones & small screens:** On Android / iPhone browsers, touch devices and small screens the Main Menu switches to a dedicated large-font, thumb-friendly landscape layout. A compact header shows **KEERSY RIVER RACE** (36 px) with a crisp **v0.3.7** badge. The left column has two big **COURSE** buttons (The Thames — *Bridges & Harrods*, Zambezi Gorge — *Waterfalls & Whirlpools*) and three big **VESSEL** cards with short trait summaries. The right column has a huge green **PLAY SOLO** button (34 px), a **Multiplayer / LAN** toggle (collapsed by default) that reveals 2-Player Split-Screen, the P2 vessel picker, Host LAN, Join LAN and the LAN IP field, plus a short touch-controls hint. The desktop keyboard legend is hidden on mobile. The launch / loading screen is enlarged on mobile too. Desktop keeps its existing layout. Detection uses the mobile/touch platform features, touchscreen availability, and on the Web a coarse-pointer / small-screen / mobile user-agent check.
- **All Web audio moved to the browser's own Web Audio engine:** Greg heard "machine gun" glitching on Android Chrome in v0.3.6 because Godot's single-threaded Web mixer was still playing the one-shot SFX and hazard loops, and it stutters whenever a frame runs long. On the Web, Godot's Master bus is now muted and no Godot `AudioStreamPlayer` is ever started. Instead a small browser helper (`window.__keersyAudio`) plays everything through the browser's `AudioContext` on Chrome's dedicated audio thread: the Sample 4 brook and the rapids, waterfall, whirlpool and underwater loops as gapless looping `AudioBufferSourceNode`s, and every sound effect as a one-shot with its own volume and pitch. The sounds are served as MP3s from `sfx/` next to `index.html` (`river_ambience.mp3` also stays next to `index.html`). Mute, volume levels and stopping when leaving the race behave as before. Windows / desktop builds are unchanged.
- Main Menu version badge & subtitle now show **v0.3.7**.

## What's New in v0.3.6

- **Race Launch Screen:** Tapping **Solo Race** (or 2-Player Split-Screen / Host LAN / Join LAN) now immediately shows a full-screen launch screen — *KEERSY RIVER RACE*, "Launching Solo Race — The Thames / Zambezi Gorge", the chosen vessel, animated water-wave dots, a pulsing progress bar and "Building 3D river, scenery & water shaders..." — so you can see the race is loading. The launch screen is painted before the 3D river build starts (2-frame yield), and the play buttons are locked so a double tap can never launch twice.
- **Native Browser River Audio on Web:** On the web / Android Chrome build, the Sample 4 babbling brook background is now played by the browser's own HTML5 `<audio>` player (`river_ambience.mp3`, 128 kbps mono, served next to `index.html`) on Chrome's dedicated audio thread, instead of Godot's single-threaded mixer, to eliminate the crackling. It follows the same gentle level, mute button and pause when leaving the race. Windows keeps playing `assets/sfx/river_ambience.wav` through Godot as before.
- Main Menu version badge & subtitle now show **v0.3.6**.

## What's New in v0.3.5

- **Real recorded babbling brook background (Greg's chosen Sample 4):** The background river sound is now the real CC0 recording "Bachlauf plätschert" from Wikimedia Commons (Neumann TLM 102 + Zoom H6), built into a clean, seamless 10-second loop (`assets/sfx/river_ambience.wav`: mono, 44.1 kHz, 16-bit PCM, 60 Hz high-pass, 1 s equal-power tail/head crossfade, peak -4 dBFS). The old synthesized filtered-noise drone and the interim synthesized gentle-lap clips are gone.
- **Anti-crackle mobile Web Audio:** looping players keep a fixed `pitch_scale = 1.0` (no per-frame resampling); rapids, waterfall, whirlpool and underwater loops start only once audible (level > 0.005) and stop when silent (<= 0.002), so no idle streams run during normal Thames racing; loop volumes are only updated when they change by more than 0.25 dB. The brook plays at ~0.19-0.23 linear while cruising, ducks softly underwater, and is silent when muted or in menus.
- **Web audio headroom:** `audio/driver/output_latency.web=100` and `audio/driver/mix_rate.web=44100` give mobile Chrome a larger audio buffer to avoid underruns/crackles.
- **Rubber Duck rowing direction fixed:** the duck's oar blades now sweep backward toward the stern while dipped in the water (power stroke) and return forward toward the bow while lifted (recovery). The Log Flume canoe paddle had the same reversed stroke and is fixed too; the Kayak was already correct.
- Main Menu version badge & subtitle now show **v0.3.5**.

## What's New in v0.3.4

- **Harrods Furniture Depository — twin domed turrets:** Rebuilt to match the real Barnes riverside landmark as seen from the Thames: a long warm terracotta-brick main wing on the left (vertical piers, rows of dark-framed windows, pedimented left-end pavilion, dark ground-level archway) and the pale cream-stone right-hand wing with tall arched windows, arched entrance and a subtle HARRODS fascia, topped by **two domed cupola turrets** (one at the inner corner where the wings meet, one at the far-right corner), each with a cream-stone tower, open lantern drum, rounded dome and tall white flagpole. A stone quay wall with dark iron railings and autumn riverside trees frame the building.
- Main Menu version badge & subtitle now show **v0.3.4**.

## What's New in v0.3.3

- **Detailed Sculpted 3D Vessels & Pilots:**
  - **Log Flume:** Custom lofted hollowed-out carved cedar trunk with procedural bark PBR maps (albedo/normal/roughness + wet waterline), warm carved interior trough, slatted bench seat, footrest ribs, side grab rails, forged-iron bow/stern bands with rivets, bow mooring ring, and a sculpted laminated teardrop wooden canoe paddle.
  - **Rubber Duck:** Smooth lofted glossy clearcoat inflatable vinyl duck body with molded cockpit, graceful S-neck and round head, scalloped side wings, smiling orange bill, expressive glossy eyes with catchlights, and twin moulded duck oars.
  - **Kayak:** Sleek whitewater slalom composite V-hull with crisp racing livery & woven carbon-fibre bow/stern caps, elliptical cockpit coaming, black neoprene spray skirt, crossed deck bungees & pad-eyes, grab toggles, stern skeg fin, and a carbon-fibre double paddle with asymmetric spooned blades.
  - **Whitewater Pilots:** Contoured wetsuit torso, high-vis PFD life jacket with foam panels & chest buckle straps, sculpted whitewater helmet (visor brim, ear-guards, vents, chin strap), and wrap-around water goggles (all head meshes on the Pilot POV hidden layer).
- **Bow Water Cannon Power-Up (replaces Hook):** Power-up buoys now award **Water Cannon**, **Anchor**, **Speed Surge**, **Turbo Carve**, and **Heavy Ram**. Holding Water Cannon mounts a 3D brass/chrome fireboat nozzle on the bow; firing blasts a high-pressure foaming water jet that soaks and blinds rivals for 3.5 seconds (dodgeable by diving underwater!).
- **Thames Landmarks, Bridge Approaches & Solid Pier Collisions:** Added the 5-storey terracotta-brick **Harrods Furniture Depository** (with river-facing HARRODS signboard) on the right bank downstream of Hammersmith Bridge, extended both **Barnes Railway Bridge** and **Hammersmith Bridge** 78 m inland past both banks on solid viaduct/embankment approaches, and added solid bridge-pier collisions that bounce you to a dead standstill.
- **Smooth Realistic Water Shaders:** 3-octave multi-directional ripples, organic fBM-feathered transitions for shallow sandbars, whitewater rapids, whirlpools, and plunge pools (zero hard stripes or edges).
- **Crisp Splish-Splash Audio Mix:** Whisper-quiet gentle river ambience (-25 to -30 dB) so alternating paddling splish-splash, carving bow spray, big waterfall plunge splashes, pier bounce impacts, and collision BOINGs pop clearly on phone speakers.

## What's New in v0.3.2
- **The Thames — Chiswick to Putney Boat Race Scenery & Iconic Bridges:**
  - **Barnes Railway Bridge** (`Bridge1`): Victorian three-span cast-iron arch bridge on warm London brick & Portland stone piers with pointed cutwaters, strictly upper cast-iron arch ribs (clean open water underneath), double-track railway deck with iron lattice girders, and cantilevered pedestrian footbridge.
  - **Hammersmith Bridge** (`Bridge2`): Iconic Victorian British racing green (`#1e5638`) & cream castellated suspension towers with gleaming gold cornices, finials & crests, sweeping catenary suspension chains, vertical iron suspender rods, Victorian globe lamps, and high clear roadway deck.
  - **Chiswick → Barnes → Hammersmith → Putney Riverbanks:** Georgian & Victorian red/buff brick and cream stucco riverside townhouses with pitched slate roofs, chimneys, warm windows & garden walls; cozy riverside pubs with timber terrace decks & red awnings; Putney Embankment timber & brick Thames rowing club boathouses with slipways & moored rowing skiffs; and MultiMesh-batched weeping willows & London plane trees lining the leafy Thames Path.
  - **Minimap & HUD Landmark Cues:** `BARNES` and `HAMMERSMITH` markers on the Thames minimap + approach banner toasts.
- **Transparent Shallow River-Side Shoals / Sandbars (The Thames & Zambezi Gorge):**
  - Inner-bend sandy/pebbly gravel shoals with crystal-clear transparent water (`river_water.gdshader` alpha drop) revealing the warm sandy riverbed and river pebbles underneath.
  - Slow current + hull bottom-drag slows vessels crossing the shallows, with a `SHALLOWS! Hull dragging` HUD cue and subtle sandy gravel-scrape SFX.
- **Audio Overhaul (28 Procedural WAVs):**
  - Eliminated low-end "diesel engine" growl from `river_ambience.wav`, `rapids_roar.wav`, and `whirlpool_swirl.wav` — now a soft, airy, gentle flowing stream mixed ~8 dB quieter.
  - Clear, bright foaming cascading `waterfall_roar.wav`, crisp wet water-slap & whitewater spray splash/capsize SFX, and alternating left/right **"splish, splash"** gentle paddle strokes.
  - Funny, punchy rubbery cartoon **"BOING!"** + wet splash tail on boat-to-boat collisions (`boat_bump.wav` & `boat_ram.wav`).
- **Brushed-Steel Metallic Hook & Mobile Polish:**
  - Replaced the oversized yellow hook/rope with a sleek forged brushed-steel grappling hook and slim dark steel cable.
  - Visible `v0.3.2` badge on the Main Menu and cache-busting network-first PWA service worker for Android Chrome.

## What's New in v0.3.1
- **Graphics & Visuals Overhaul (OpenGL3 + WebGL2):**
  - **Parabolic Curved Animated Waterfalls** on Zambezi Gorge with custom GLSL rushing water streaks, rocky basalt chute framing, churning plunge-pool boil, and rising billowing mist plumes.
  - **True 3D Depressed Vortex Whirlpools** with differential-speed logarithmic spiral foam ribbons, seamless outer edge feathering, and orbiting surface foam flecks.
  - **Zambezi Gorge Canyon Walls** fixed & enhanced with stratified basalt/terracotta cliffs, wet-rock waterline, and riverbank boulders; upgraded river water shader, ACES lighting, and multi-layer splash/mine-blast geysers.
  - **Clean Thames Bridges & Natural Foaming Weir Waves:** removed bridge arch torus loops for wide open pilot clearance and replaced wooden weir boards with natural foaming standing-wave crests.
  - **3D Dropped Iron Ship's Anchor & Chain + Taut Grappling Hook:** trailing interlocking 3D iron chain links down to a half-submerged anchor with drag wake.
  - **First-Person Pilot POV Barrel Roll:** camera rolls a full 360° with the boat during mid-air barrel rolls.
- **Full Procedural Sound Effects & Dynamic Ambience (27 WAVs, 1.43 MB):**
  - 5 seamlessly crossfaded ambience loops (rushing river, whitewater rapids roar, distance-attenuated waterfall thunder, whirlpool swirl, and muffled underwater loop with surface ducking).
  - 22 action & physics SFX (paddling, hops, small/medium/big splash landings, dive plunge/surface, capsize & climb-back, mine explosion, boat bumps/rams, boost whoosh, hook latch, anchor drop, unhook clear, celebratory buoy pickup chime, trick land, dive dodge, start/finish cues) + HUD **SFX ON / MUTED** button (N key).
- **Playtest & Mobile Touch Upgrades:**
  - **Circular Left Thumbstick** for Android Web (neutral = auto-paddle, slide left/right = analog steering, slide forward = BOOST, slide back = STOP/brake) + much larger right-side JUMP/DIVE, TRICK, ITEM, and UNHOOK buttons.
  - **Stronger Whirlpool Gameplay** (bigger outer-rim slingshot boost + reliable inner-core capsize) and **Launch + Deceleration-Driven Bumping** (heavy boats launch light boats sideways/airborne; violent water deceleration/splashdown tips & capsizes instead of frame-1 contact capsize).
  - **Log Flume straight-line speed** tuned slightly slower than Rubber Duck & Kayak while staying the heavy, stable bruiser.

## Key features
- **The river is the track:** faster outer-bend currents vs slower inner-bend eddies, rapids, whirlpools you can slingshot out of, waterfalls, beaver dams, hippos, crocs, locks and sandbars.
- **13 vessels** rated on Greg's 4 key attributes, **Stability** (capsize resistance), **Straight-line speed**, **Manoeuvrability** and **Mass** (collisions/bumps), each with its own personality: Greg's Log Flume, Giant SUP, Kayak and Surfboard; Greg's **basic starter vessels** Rubber Duck, Lilo and Rubber Ring; plus Whitewater Raft, Jet Ski, Inflatable Flamingo Float, Outrigger Canoe, Airboat and Barrel / Tin Tub. The Kayak is the best at manoeuvring but has low Stability and low Mass; the Giant SUP is stable and heavy; the Flamingo is slow but stable and buoyant.
- **River power-ups:** Greg's Outboard Motor, Paddles, Paddle Team, Hook, Anchor, Wind Gust and Bore Wave, plus Buoy Mine, Seaweed Tangle, Life Preserver Shield, Kraken Tentacle, Dam Release, Shark Bait and more, with Mario-Kart-style position-weighted items.
- **Sharks, slalom poles and icebergs:** telegraphed shark lunges you can dodge or counter; downstream slalom gates that build a combo boost meter (upstream gates only in Slalom Challenge mode); drifting and calving icebergs that heavy craft can glance off and whose wave surges can be surfed.
- **Courses based on real rivers** *(Greg)*: 8 courses in 2 cups, loosely based on iconic rivers. Great Rivers Cup: The Thames (London, with cheeky sewage and poop obstacles), Orange River (South Africa), Zambezi and Colorado River (Grand Canyon). World Waters Cup: River Severn (home of the Severn Bore), Amazon, Yukon / Glacier Fjord and Timber Flume (Pacific Northwest).
- **Point-to-point races in 3 timed sections** *(Greg)*: river races run downriver from start to finish through Section 1, Section 2 and the Finish, because rivers flow one way and have waterfalls. Loops are reserved for lakes or a log flume with a lift hill.
- **Boat-to-boat bumping:** soft water-cushion separation plus server-authoritative, mass-weighted bump impulses, so rams feel fair even though rivals are drawn slightly in the past; 2-boat ramming is tested in Sprint 0.
- **Wakes are real gameplay:** surf a rival's V-wake for a speed boost; crossing a wake sideways nudges your roll and stability.
- **Capsizing, the main delay risk** *(Greg)*: each vessel's Stability sets how easily it tips over. A tilting, wobbling vessel warns you so you can counter-lean and save it; if you capsize, you must watch your racer climb back on board (~2–3 s) before racing on.
- **Modes:** Grand Prix cups, VS Race, Time Trial with ghosts, Slalom Challenge, Free River / Battle, and more.
- **Smooth multiplayer:** authoritative server, UDP transport, 60 Hz fixed simulation, client-side prediction and reconciliation, interpolation and lag compensation, deterministic shared river flow field. Split-screen and LAN first, online play as its own later phase.
- **Scalable stunning graphics:** stylised water with foam, wakes, reflections, refraction and spray on powerful GPUs, with quality presets for a solid 60 FPS on ordinary PCs.

## Documents
- [SPEC.md](SPEC.md): full Game Design & Technical Specification.
- [ROADMAP.md](ROADMAP.md): phased milestone plan.
- [DEV_PLAN.md](DEV_PLAN.md): development plan for the parallel dev team: engine & buildability check, 5 workstreams (including 3D Models, Animation & Sound), sprints, test gates and git workflow.

## Title (decided)
| Title | Feel |
|---|---|
| **Keersy River Race** | **Chosen title** (decided by Greg, 22 December 2026) |
| **Rapids Rush** | Fast and alliterative |
| **Whitewater GP** | Sporty, championship feel |
| **River Riot Racers** | Chaotic party vibe |
| **Current Clash** | Competitive |
| **Flume Frenzy** | Playful arcade |
| **Downriver Dash** | Simple and descriptive |

## Play on Android (Web / GitHub Pages)

**Play v0.3.0 in your phone browser:** https://keersyj.github.io/river-race/

Open the link in Chrome on an Android phone and turn the phone sideways (landscape). For full-screen play like an app, use Chrome's **Add to Home screen**. Solo races against 2 AI bots work on both **The Thames** and **Zambezi Gorge**, and 2-player split-screen works too. LAN multiplayer only works in the Windows download, because browsers cannot use UDP, so the menu marks it as desktop only.

**On-screen touch controls** appear automatically in the browser and on touchscreens. Desktop players can switch them on with the small **Touch: ON/OFF** button in the race HUD or on the Main Menu.
- **Left thumb:** **LEFT** / **RIGHT** steering, **AUTO** paddle toggle (on by default, so the boat paddles by itself), and **STOP** brake.
- **Right thumb:** **BOOST** (hold), **JUMP / DIVE** (tap to hop, hold on landing to dive underwater; never Backflips), **FLIP** (Backflip in the air), **TRICK** (spin in the air or drift on the water), **ITEM**, and **CAM** (cycles Chase / Pilot POV / Wide).
- **UNHOOK** appears and pulses while you are Hooked or Anchored. Hold it: it stops paddling for you and clears the Hook or Anchor in 2.5 s.
- Multi-touch: each finger is tracked separately, so steering, boosting and jumping at the same time works.

The web build is single-threaded WebAssembly (no SharedArrayBuffer needed), exported with the `Web` preset in `export_presets.cfg` and published to the `gh-pages` branch.

## v0.3.0 Playtest Release (Zambezi Gorge & Underwater Dive)
- **New Course — Zambezi Gorge:** selectable on the Main Menu alongside **The Thames**. ~1.8 km canyon river with tighter S-bends, steeper terracotta & basalt cliffs, tropical rim greenery, **2 dramatic Waterfalls** (*Devil's Chute* 9 m drop & *Thunder Falls* 11 m drop), **4 spinning Whirlpools** (ride the outer rim for a slingshot boost; avoid the centre vortex pull & heavy roll!), **3 Whitewater Rapids zones** (+45% surging flow + choppy wave bounce + high turbulence), plus floating Power-Up Buoys, Spiked River Mines, and Jump Ramps.
- **5th Vessel Attribute — Jump Height + Stamina-Cost Jumping:** Kayak (4.5), Rubber Duck (4.0), Log Flume (2.5), displayed on the Main Menu stat bars. Hopping (`Space` / `.`) scales with Jump Height and costs 12 stamina (with a scaled emergency hop if low/exhausted).
- **Hold-Jump Underwater Dive:** hold Jump (`Space` for P1, `.` for P2) as you touch down from a hop, ramp, or waterfall drop to plunge underwater! Dive duration scales strictly with jump/waterfall height (~0.7–1.0 s off a hop, ~1.4 s off a ramp, up to **2.6 s** off a waterfall!), with rising bubble particles, blue underwater HUD tint, and an `UNDERWATER (1.4s)` badge.
- **Timed Hook & Anchor Dive Dodge:** diving underwater dodges incoming Hook and Anchor attacks (85% deterministic chance on standard dives, 100% on deep waterfall plunges) and triggers a `DIVE DODGE!` HUD celebration banner.
- **Upgraded Minimap:** supports both `THE THAMES` and `ZAMBEZI GORGE`, displaying live Waterfall bars and spinning Whirlpool spirals on Zambezi Gorge.

## v0.2.1 Playtest Release (The Thames)
- **Course Overview Minimap:** live on-screen map of the whole Thames with Start, Section splits, Finish, every racer (local players ringed with heading chevron, capsized boats pulse red), the moving Tidal Bore wave bar, yellow Hook lines and orange Anchor rings.
- **Camera Views:** Chase (default), **Pilot POV** first-person over the bow, and Wide. Press `V`/`C` (P1) or `M` (P2 split-screen, independent) to cycle; choose the default view on the Main Menu.
- **Split-Screen Input Fix:** physical key polling, no HUD focus stealing (Tab is P1's item key), alternate P2 **`I`/`J`/`K`/`L`** layout, and gamepad support (1 pad = P2, 2 pads = P1 + P2).
- **Tidal Bore Wave:** a deterministic foamy wall of water rolling upstream along the Thames; meet it bow-first or hop (`Space`) to launch over the crest, broadside hits slam your roll. HUD warns `TIDAL BORE AHEAD!` within 120 m.
- **Hook & Heavy Ram visuals:** curved metallic grappling hook at the end of the Hook rope; 3D spiked battering prow on the bow during Heavy Ram.

### Controls added in v0.2.1
- **Camera:** `V` / `C` cycle P1 view • `M` / `Numpad 0` cycle P2 view
- **P2 alternate:** `I`/`K` throttle/brake • `J`/`L` steer left/right
- **Gamepad:** Left Stick move • `A` hop / hold to dive • `R3` (right stick click) Backflip • `B` drift/spin • `LB`/`RB` lean/roll • `RT`/`X` boost • `LT`/`Y` item • `L3` clear Hook/Anchor

## v0.2.0 Playtest Release (The Thames)
Built with Jasper & Greg's playtest feedback (22 December 2026):
- **Animated paddling on every vessel:** chunky wooden canoe paddle (Log Flume), twin mini-oars (Rubber Duck), and double-bladed alternating figure-8 stroke (Kayak), with paddle water splashes.
- **Exhaustion / Stamina Boost Bar:** drains while boosting (`F` / RMB), locks out briefly if depleted until recovering to 25%, and refills passively or via clean mid-air jump tricks.
- **Jump Ramps & Mid-Air Tricks:** 8 floating Thames ramps launch boats for big air; perform **Barrel Roll** (`Q/E`), **360 Spin** (`Shift`), or **Backflip** (`B`) for a clean-landing speed boost & stamina refill — or risk a heavy wobble / **capsize** if you land skew or mid-trick!
- **Stronger, Unmistakably Visible Currents:** fast outer-bend jets (up to ~1.85× base flow), slow inner eddies (down to ~0.35× base flow), straightaway fast-current chutes, and animated `>>>` water flow chevrons & rushing streaks.
- **Floating Power-Up Buoys & River Mines:** 12 glowing buoys grant **Hook**, **Anchor**, **Speed Surge**, **Turbo Carve**, or **Heavy Ram** (2.5× mass). Hook & Anchor stay attached until the target **stops paddling and holds Clear (`R` / `Backspace`) for 2.5 s**! Plus 10 spiked floating **River Mines** to dodge (heavy knockback + capsize blast, resisted by Heavy Ram).
- **Stochastic Attribute & Impact-Angle Collisions:** boat-to-boat bumps are server-authoritative and deterministically stochastic — Mass, Stability, and ramming angle (broadside T-bone vs rear shunt) set capsize probability, so even a Kayak has a real upset chance against a Log Flume!

### Controls (v0.2.0)
- **Player 1:** `WASD` Move • `Shift` Drift / Mid-air 360 Spin • `Space` Hop / Hold to Dive Underwater • `B` Mid-air Backflip • `Q/E` Counter-Lean / Mid-air Barrel Roll • `F` / RMB Boost • `Tab` / `X` Use Power-Up • Stop paddling + Hold `R` (2.5 s) to remove Hook/Anchor • `Esc` Menu
- **Player 2 (Split-Screen):** `Arrow Keys` Move • `Right-Shift` Drift / 360 Spin • `.` Hop / Hold to Dive • `;` Mid-air Backflip • `, / '` Counter-Lean / Barrel Roll • `Enter` / `Right-Ctrl` Boost • `/` Use Power-Up • Stop paddling + Hold `Backspace` (2.5 s) to remove Hook/Anchor

## Status
**v0.2.1 released** on Godot 4.7.2 with all automated tests passing across all 7 test suites (contracts, river/water, 60 Hz UDP netcode at 150 ms RTT + 2% packet loss, vessels, integration, and v0.2.0 features).
