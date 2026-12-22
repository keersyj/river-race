# Keersy River Race

*A fun multiplayer arcade river racing game in the spirit of Mario Kart, racing down dynamic, flowing rivers instead of asphalt tracks.*

Race downstream with friends on a **log flume**, **giant SUP**, **kayak**, **surfboard**, **rubber duck**, **lilo**, **rubber ring** and more. Read the currents around bends, slingshot out of whirlpools, thread downstream slalom gates, dodge shark attacks, weave past drifting and calving icebergs, and throw anchors, hooks, wind gusts and bore waves at your rivals.

**Top requirement (Greg, 22 Dec 2026):** *"It must be no lags in multiplayer and nice and smooth. Do not use a platform or engine that will compromise performance or graphics quality."*

**"No lag" pass mark (Greg, 22 Dec 2026):** **smooth steering, bumping, and surfing at 150 ms RTT ping with 2% packet loss.**

**Engine:** **Godot 4.7.2, locked for Sprint 0** (decided by Greg, 22 Dec 2026).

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

## Status
Specification updated with Greg's review (22 December 2026). Engine: **Godot 4.7.2, locked for Sprint 0**. Sprint 0 ("First Splash") is under way on Godot: greybox point-to-point Thames, Log Flume, 2-player LAN, and 2-boat ramming tests at the 150 ms RTT + 2% packet loss pass mark. Next milestone after Sprint 0: the first playtest with 1 river (The Thames), 3 boats (Log Flume, Rubber Duck, Kayak), 4 items and sharks, plus split-screen.
