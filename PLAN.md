# Game plan (working title TBD)

A lethal, tactical first-person shooter that runs in the browser. You fight for a resistance cell in a decaying city run by an AI that was handed control because it worked.

Status: draft for discussion, 28 December 2026. Items marked **[proposed]** are not agreed yet.

## 1. Decisions

| Topic | Decision |
|---|---|
| Engine | Godot, standard build (not .NET) |
| Platform | Desktop browsers |
| Modes | Single-player, co-op, PvP |
| Goal | Commercial release |
| Team | One person, with Claude; Blender for assets |
| Language | GDScript: Godot 4 C# projects can't be officially exported to the web |
| Version | Phase 0 is built with the installed Godot 4.6. **[proposed]** Move to 4.8 stable (10 Dec 2026) before Phase 1 |
| Mode order | **[proposed]** Single-player, then co-op, then PvP, on one shared codebase |
| Phones | **[proposed]** Not supported at launch |

## 2. What the web allows

Official Godot web builds use WebGL 2 through the Compatibility renderer. Forward+ and Mobile don't run there because Godot has no official WebGPU support.

| Available | Not available | What we do instead |
|---|---|---|
| Baked lightmaps | Real-time GI (SDFGI, VoxelGI, SSIL) | Bake all world lighting in Blender (Cycles), with one real-time sun |
| Reflection probes, 2 per mesh | Screen-space reflections | One baked panorama per area, sampled in our shaders; wet streets and puddles |
| Depth and height fog, glow | Volumetric fog | Fog cards and fake light shafts |
| Simplified SSAO | Contact shadows, light projectors | Bake AO into textures; few shadowed lights |
| MSAA | TAA, FXAA, SMAA, FSR2 | MSAA plus render-scale setting |
| Decals, 8 per surface | Compute shaders | Pool bullet holes and blood |
| Full-screen shader effects | Built-in depth of field | Custom scope and suppression shaders |

**Visual target: the quality of Half-Life 2 and its episodes, with modern PBR materials.** Half-Life 2 also relied on baked light, so this approach suits the technology. Modern photorealism in the style of Sandstorm is not a realistic target.

Community WebGPU forks exist. We don't depend on one for a commercial game, but we revisit this if official support arrives.

### Starting budgets (to be tested in Phase 0)

| Item | Target |
|---|---|
| Frame rate | 60 fps at 1080p on a mid-range laptop |
| First download | 50 MB or less before the player can shoot something |
| Each map | 100 MB or less, streamed after the menu |
| Visible triangles | 500k |
| Draw calls | 1,000 |
| Shadowed real-time lights | 1 sun plus 2 local |
| Active enemies | 12 |

An M4 Max will hide performance problems, so an ordinary Windows laptop is needed for testing.

## 3. Game design

### Pillars
1. **Every shot matters.** One to three hits kill, for you and for them.
2. **Information is a weapon.** Sound, sightlines and drones decide fights.
3. **The city is against you.** The AI learns your habits.

### Combat
- No crosshair or ammo counter; check the magazine by hand
- Partly used magazines are kept
- Lean, crouch, prone, and weapon resting on cover
- Suppression blurs vision and adds sway
- Supply points limit weapons, attachments and armor
- Physics props can block doors, make cover and set off traps

### Enemies
| Enemy | Role | Counter |
|---|---|---|
| Collaborator soldier | Cover, flanking, panic | Suppress and flank |
| Scout drone | Marks your position | Break line of sight, shoot it down |
| Heavy machine | Ignores suppression | Armor-piercing rounds, EMP, weak points |
| The network | Adapts between objectives | Vary routes, cut its relays |

**Signature mechanic:** the network records routes, positions and weapons used, then responds with a few readable counters: a blocked route, a new sentry, a drone patrol. This is rule-based, not a language model.

### Modes
- **Single-player:** a chain of missions on the shared maps, with AI squadmates only if time allows
- **Co-op, 1-4 players:** capture, sabotage or extract, then survive the counterattack
- **PvP, 5v5:** one mode at first, Push. Resistance attacks, collaborators defend

All three share maps, weapons and netcode. There is no separate cinematic campaign.

### Setting
An original world. We borrow Half-Life 2's mood, not its names, designs, sounds or assets.

The AI is calm, polite and sincerely believes it is helping. Its architecture is clean white infrastructure grafted onto old brick and concrete. Masked soldiers and machines also avoid the cost of realistic faces.

## 4. Technical design

### Networking
- **The server decides everything.** Clients send inputs, never hits or positions
- Single-player runs the same simulation locally, so there is one set of game rules
- Browsers can't open raw UDP connections. WebSockets run over TCP and stall on packet loss, so gameplay uses **WebRTC unreliable channels**
- Dedicated servers are headless Godot on Linux with the official `webrtc-native` extension
- A small WebSocket service handles matchmaking and signaling; a TURN relay covers strict networks
- Client prediction, snapshot interpolation and server-side hit rewind are custom. Godot's built-in synchronizers don't provide them
- 60 simulation ticks and 30 snapshots per second, as tested in Phase 0

### Browser details that affect design
- **Ctrl can't be crouch by default:** Ctrl+W closes the tab. Use C
- Escape releases the mouse, so it must also open the pause menu
- Audio needs a click before it starts, so begin with a "Click to deploy" screen
- Audio effects don't work on sample playback, the default for web builds. Muffling and reverb need pre-rendered variants or stream playback
- Ship a single-threaded build first; threads need special hosting headers
- Warm up shaders during loading to avoid stutter

### Folder layout
```
game/      Godot project
  core/      simulation, shared by client and server
  client/    camera, HUD, audio, effects
  server/    match logic, hit rewind
  content/   weapons, enemies, maps
services/  matchmaking and signaling
art/       Blender sources (Git LFS)
tools/     export, budget checks, bot tests
```

## 5. Art pipeline
1. Modular city kit in Blender: walls, windows, doors, trims, street pieces
2. CC0 PBR textures first, for example Poly Haven and ambientCG
3. Bought or commissioned weapons, characters and animations where they save the most time
4. Export as glTF, bake lightmaps in Godot, compress textures
5. Log every asset's source and license in `art/LICENSES.csv`

First-person hands, weapon animation and sound define the feel, so spend money there first.

## 6. Phases

Build one phase after another. Each ends with checks that Claude can run; there are no organised playtests.

| Phase | Build | Done when |
|---|---|---|
| **0. Prove the web** | One lit street corner, 12 moving enemies, two browsers connected over WebRTC | Meets the budgets on a mid-range laptop; stays playable at 100 ms latency and 2% packet loss |
| **1. Gunfeel** | One rifle, gray-box range, movement, recoil, reload, sound | The scripted range session passes and the feel is approved |
| **2. Combat** | Soldier and drone, cover, suppression, flanking | A gray-box fight plays differently each time |
| **3. Game loop** | One complete mission, supply points, network adaptation | A scripted player can finish it, and every objective is explained in the game |
| **4. Vertical slice** | One district at final quality | Looks right beside Half-Life 2 and holds 60 fps |
| **5. Co-op** | Servers, matchmaking, reconnects | Four strangers finish a mission |
| **6. Public demo** | Free web release, analytics, feedback | Players return the next day |
| **7. PvP** | Push mode, team balance, anti-cheat | 5v5 matches fill at peak times |
| **8. Launch** | Three maps, progression, store | Ready to charge money |

### Phase 0 results (28 December 2026)

Measured in headless Chrome on the M4 Max. The frame rate is capped at 60 fps in this test.

| Check | Target | Result |
|---|---|---|
| First download | 50 MB | 33 MB |
| 1080p, 12 moving soldiers | 60 fps | 60 fps, also with the CPU slowed 4x |
| 4K, as a rough graphics stress test | none | 53 fps |
| Triangles, including shadows | 500k | up to 490k: close to the limit |
| Draw calls | 1,000 | about 300 |
| Two browsers, 100 ms and 2% loss | Playable | 60 fps in both; host confirms input in about 160 ms; no prediction errors after joining |

**Still open: a real mid-range Windows laptop, and two people on different networks.** Phase 0 isn't passed until both are done. Slowing the CPU doesn't imitate a weaker graphics chip.

Lessons:
- Triangles are the tightest budget. Buildings need simpler distant versions before the district grows
- The browser's own `.local` addresses connect unreliably on one machine, so the test server replaces them. Real play needs STUN/TURN and dedicated servers, neither of which exists yet
- Here one player's browser is the host. That is fine for a test but not for PvP

### Phase 1 progress (28 December 2026)

Built: one rifle, a gray-box range with steel from 10 to 100 m, lanes for leaning, resting, crouching and crawling, and a timed 12-target drill. Generated sounds stand in for recordings.

Rules now in the game:
- Bullets leave the barrel, not the centre of the screen, with travel time and drop. The sight is set for 50 m
- 750 rounds a minute, 30 rounds plus one chambered. Part-used magazines are kept; a speed reload drops them
- About 40% of the recoil climb settles by itself. Resting on cover, going prone or holding breath steadies the rifle
- Rifle rules live in `game/core` without graphics, so a server can run them later. Shooting is off in linked games until then

Every effect is drawn once behind the menu. Without that, the first shot froze the game for 80 to 90 ms while the browser compiled shaders. Do the same for every new weapon and effect.

The rifle's feel was approved on 28 December 2026. Leave its tuning alone unless asked.

### Phase 2 progress (28 December 2026)

Built: a walled yard whose cover is rearranged every time, patrols of 4 to 8 soldiers, a scout drone from the second patrol, wounds and suppression.

- **Soldiers** see, hear and share what they know. They hide, step out, fire short bursts and reload. Their first rounds go wide, so staying in view is what kills you
- **Squads** pick one of five plans: flank left, flank right, pincer, advance in turns, or hold. The others fire to cover movement. Runners prefer ground you can't see. Shaken soldiers fall back
- **Drone:** after 1.5 seconds in view it marks you, and the squad then knows exactly where you are. Two hits bring it down, and it can't see under a roof
- **You** die from two or three hits. Near misses blur your view and shake your aim. Supplies [F] dress wounds and top up magazines
- Rules are in `game/core` (`yard`, `foe`, `scout`, `squad`), without graphics, so a server can run them later

| Check | Result |
|---|---|
| 24 simulated fights | All different; all five plans used; the simple stand-in player wins about 14 of 24 |
| Typical simulated fight | About 45 seconds |
| 8 soldiers and a drone, 1080p on the M4 Max | 60 fps; longest frame seen 39 ms |

Lessons: build soldiers and load sounds behind the menu, and give a squad its orders one soldier per tick. Each of these caused visible hitches.

### Phase 3 progress (29 December 2026)

Built: "Cut the signal", one complete mission, first in gray boxes, through a three-lane district that is rearranged each time.

1. Cut the relay in the square
2. Plant a charge on the core, and get clear within 7 seconds
3. Fight back out through the hatch you came in by

- **The network adapts.** It watches which lanes you use, how far away you fight and how much you keep still. After the relay and after the core it picks 1 to 3 counters and tells you what they are: close your favourite lane, put a sentry gun on the next one, send another drone, send more soldiers, or tell the squads to close in or keep back. If you die, it remembers the way you came
- **You can blind it.** Each half of the district has a hidden junction box. Cutting it switches off sentries there, spares you one counter, and earns 2 points
- **Supply points** buy a vest, suppressor, magnifier, signal jammer, magazines and field dressings. You start with 6 and earn 3 for the relay, 3 for the core and 2 per box. Spend them before the mission or at the crate in the square
- **Sentry guns** need 0.9 seconds to lock on. Two hits in the eye or six anywhere else stop one
- A report at the end says what the network learned about you
- Rules are in `game/core` (`district`, `operation`, `network`, `kit`, `sentry`), without graphics

| Check | Result |
|---|---|
| 40 districts | Every site stays reachable whichever lanes are closed |
| 24 simulated missions with six habits | The lane used is the lane closed; every counter tested for appears |
| The simple stand-in player | Wins 15 of 48, in 3 to 5 minutes |
| Scripted browser run, unable to die, in three stages | All objectives, shopping, the escape and the report work |
| Whole mission, 1080p on the M4 Max | 60 fps; longest frame seen 25 ms |

The counters are fixed rules, not a learning model, so players can understand and outwit them.

Not in yet: soldiers on the street map, grenades, the heavy machine, recorded voices for the network (captions and a chime stand in), and combat in linked games.

### Phase 4 progress (29 December 2026)

Built: the mission's district at final-quality art, on a new street plan. The first plan was made of combat lanes and did not make sense as a place, so it was replaced.

**The town.** You come up from a manhole behind a barricade. A main street and two back streets run north between rows of joined buildings, cross a town square, and end at the network's walled compound.

- Rule for all cover: it needs an everyday or military reason to be there. Cars park at the kerb, bins and crates stand by walls, barriers mark checkpoints, and broken walls appear only where a building fell
- Each half has two shops you can walk through, from main street to the back street
- Rows are 3 to 5 storeys. Roads lie 12 cm below real kerbs, and `District.ground()` tells soldiers and cars how high the ground is
- Four side streets run on into the city behind container barricades, with tower blocks, a church and a crane beyond, so there is no plain boundary wall
- The seed picks buildings, shops, collapsed plots, cars, checkpoints and the relay's place. The streets never move

**The art**
- `art/scripts/district.py` builds every model and bakes its close-range shadow
- The layout changes, so its light cannot be baked. The game traces sky light and sun bounce through the town when it loads, a little per frame (`trace.gdshader`), and every surface and soldier reads the result (`volume.gdshaderinc`)
- Light is traced twice, and the second pass adds what bounces from wall to wall, so deep shade is lit by its surroundings. Shadows from the fixed map are crisp beside what casts them and blur with distance, as real sun does. Sun is warm, shade is cool. Contact darkening (SSAO) was tried and left out: 15% more time per frame for a change of 0.2%
- Rule for light: a wall must look the same from near and far. The town's sun shadows are drawn once at load into a fixed map with 3 cm detail (`_shine` in `city.gd`, `sun_depth.gdshader`), and only things that move use the engine's shadows, which follow the camera. Haze starts 25 m away and is thin until far off. It used to start at the player's feet, so shaded walls went from grey to dark as one walked up to them, which looked like the light changing
- `game/client/city.gd` places the models over the collision boxes in `game/core/district.gd`
- Seven car models and a panel van stand at the kerbs, each with its own collision. They are drawn in full (12,000 triangles) within 30 m and lightly (under 3,500) beyond, with the same glass on both. The parking spot picks the model, so seeds keep their layouts
- Buildings are merged by area, upper windows use fewer faces, and side streets are drawn only where they can be seen
- Rows of buildings hide what is wholly behind them (`_hide` in `city.gd`). A thing goes only if one solid block covers every corner of its box, so nothing in sight can vanish. New see-through or walk-in buildings must not count as walls

**Soldiers, machines and the rifle**
- Soldiers wear a long coat, white armour and a blank mask with one lit slit. Drone and sentry share the same white shell, vents and lamps. The player's rifle has tape, a sling and worn edges; its handling and sight picture are unchanged
- `art/scripts/actor.py` holds the shared tools. Each figure is modelled with real folds and edges, then painted onto one texture sheet, so it is drawn in one go (`figure.gdshader`)
- A soldier's shadow comes from a simple shape (840 triangles instead of 10,500), and only the rifle's body casts one. Looks changed, hit boxes did not
- Soldiers switch to lighter versions sooner: half the triangles from 9 m, a quarter from about 35 m (`LIGHTER` in `soldier.gd`). The small chest light is lost on the lighter ones

**Shops, sound and movement**
- Shops match their signs: a bakery with bread racks and a radio left on, or a pharmacy with a medicine cabinet and the network's ticket machine. Each has a store room behind
- Rule for shop fittings: they hang on walls, lie flat, or stand on the counter and shelf. The rules and cover are unchanged, and nothing can be walked through
- `game/client/life.gd` runs the rest: one wind drives trees, washing, awnings, cables, paper and the wind's sound. Pigeons flee from shots, soldiers and the player alike. It only watches the game and never affects it
- Sounds: wind, far-off city, dogs, crows, distant fighting and the network speaking to other streets. Cutting a machine silences its hum. Footsteps differ on cobbles, shop floors and rubble, but are equally loud, so hearing a soldier stays fair
- Background sound must stay quiet enough to hear footsteps. `tools/play_life.sh` measures what the browser really plays

| Check | Result | Limit |
|---|---|---|
| Mission in three scripted stages, 1080p on the M4 Max | 60 fps, no dips, longest frame 24 ms. With a video call and Chrome busy, the big fights dip in up to 15% of samples | 60 fps |
| Draws, most seen | 986 | 1,000 |
| Triangles, most seen | **584k, over the limit**, at the end of the escape with soldiers in view (562k in another run), still at 60 fps. Fixed test views reach 497k | 500k |
| The same after lighter soldiers and hiding (seed 3, stages 1 and 2) | 366k triangles and 502 draws, from 459k and 670. Starting a new district still counts more for a moment (579k), mostly the one-time sun picture | 500k, 1,000 |
| Full download | 49.3 MB | 50 MB |
| Video memory at 1080p | 306 MB | none set |
| 40 districts | Every site reachable whichever streets close | |
| The simple stand-in player | Wins 9 of 24 (8 of 24 on the old layout). The test's shortest allowed win is now 2 minutes, not 2.5 | |

Solved: one test run of the escape seemed to freeze. The Mac's display had switched off, and Chrome then hides every page and stops drawing. A blank page beside the game stopped at the same moment. When drawing starts again the mission goes on from where it was. The browser tests now keep the display on while they run, and `tools/play_mission.sh` marks a run void if the page was hidden.

The sounds were checked by measuring them, not by ear.

Hiding and lighter soldiers have since made some room, but only seed 3 was replayed, so keep checking what anything new costs. Not measured on a weaker computer.

## 7. Business **[proposed]**
- Free browser demo: one co-op map, no install
- One-time purchase unlocks all missions and maps
- A desktop version on Steam later, from the same project, with better rendering
- No pay-to-win in PvP
- Check each web portal's rules on violence, download size and payments before Phase 6

## 8. Main risks

| Risk | Response |
|---|---|
| Three modes are too much for one person | One ruleset and one set of maps; PvP comes last and can be cut |
| PvP has too few players | Launch it only after co-op has an audience; fill with bots |
| Browser game looks poor | Test the look in Phase 0, before building content |
| Long downloads lose players | Small first download, stream the rest |
| Cheating | Server authority, hide unseen enemies from clients |
| Server costs | Single-player runs locally; co-op servers shut down when empty |
| AI pathfinding slows the browser | Stagger AI updates, cap active enemies |

## 9. Open questions
1. Is single-player, then co-op, then PvP the right order?
2. How many hours a week, and is there a budget for assets and servers?
3. Is a Windows laptop available for testing?
4. What is the title? The folder is called `zombie`; are zombies part of the game?

## Sources
- [Godot web export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)
- [Godot renderer comparison](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)
- [Godot WebRTC](https://docs.godotengine.org/en/stable/tutorials/networking/webrtc.html)
- [Godot releases](https://godotengine.org/download/archive/)
