# Velmont Estate — Design Document

Status: draft v0.1 · 2026-12-02
Owner: VitalTheGreat
Repo: https://github.com/VitalTheGreat/Velmont-Estate

---

## 1. Vision

A private country estate, built for the owner's own enjoyment rather than for a
market. The player is the proprietor of Velmont: they walk their own grounds,
are attended by their own staff, drive their own cars, and shoot clays on their
own range. Success is not retention or revenue — it is whether the place feels
worth spending an evening in.

The reference point is a quiet, well-kept estate at dusk, not a theme park.

## 2. Design pillars

1. **Realism over spectacle.** No neon, no floating pickups, no cartoon
   proportions. Restraint is the aesthetic.
2. **Lived-in, not staged.** Staff keep routines whether or not anyone is
   watching. The groundskeeper mows at ten because it is ten.
3. **Diegetic over HUD.** Information lives in objects — a pocket watch, a map
   on the wall, a ledger on the desk — not in screen-space panels.
4. **Owner-first.** Every system is designed for a single player enjoying it
   alone. Multiplayer is additive and never a requirement.
5. **One source of truth.** One clock, one remotes module, one theme. Systems
   read from shared data rather than holding their own copies.

## 3. Decisions

Defaults chosen so work can start. Each is reversible at stated cost.

| Decision | Default | Rationale | Cost to change later |
| --- | --- | --- | --- |
| Rig | **R15** | Realism requires custom animation and foot IK; R6 cannot carry either | High — rewrites animation and IK layers |
| Vehicles | **Constraint-based chassis** | Estate speeds are low; constraints give good feel at roughly a quarter the work of a raycast chassis | Medium — `ChassisController` rewrite, definitions survive |
| Occupancy | **Private by default, guests invitable** | Matches the brief; keeps persistence simple while leaving the door open | Low if `AccessService` is built first, high if retrofitted |
| Grounds scale | **~2048 × 2048 studs, streaming enabled** | Large enough for a drive and a clay range, small enough to path cheaply | Medium — streaming changes NPC lifecycle assumptions |
| Palette | **Charcoal + champagne gold** | Carried from existing projects | Low |

## 4. The estate

### 4.1 Zones

| Zone | Contents | Notes |
| --- | --- | --- |
| **Manor — ground floor** | Entrance hall, drawing room, dining room, library, kitchen, servants' corridor | Butler stationed in the hall; cook in the kitchen |
| **Manor — upper floor** | Owner's suite, guest rooms, study, gallery landing | Owner's suite is rank-gated to Owner only |
| **Manor — cellar** | Wine store, boiler room, storage | Low light, cold ambience |
| **Front drive** | Gatehouse, gravel sweep, fountain | Arrival point; gate is the first interaction a visitor meets |
| **Gardens** | Formal parterre, hedge walk, greenhouse, orchard | Groundskeeper's primary work area |
| **Outbuildings** | Garage, stables, groundskeeper's cottage | Garage is the vehicle spawn point |
| **Clay range** | Two trap houses, shooting stands, scoring post | Set away from the manor, downhill |
| **Lakeside** | Boathouse, jetty, treeline | Ambience and view; minimal interaction |

### 4.2 Zone responsibilities

Zones are data, not geometry. `EstateData.lua` defines each zone's bounds,
ambience bed, light group, and access rank. `AmbienceService`, `LightingService`
and `AccessService` all read the same definitions, so adding a zone is a data
change rather than a code change in three places.

## 5. Systems

### 5.1 Foundation

Everything below depends on this. Built first, end to end, before any feature.

| Script | Path | Responsibility |
| --- | --- | --- |
| `Remotes.lua` | `ReplicatedStorage/Modules/` | Creates and returns every RemoteEvent and RemoteFunction. The only place remotes are instantiated |
| `EstateData.lua` | `ReplicatedStorage/Modules/` | Zones, rooms, door IDs, light groups, seat points, spawn pads |
| `AccessService.server.lua` | `ServerScriptService/` | Ranks: Owner, Resident, Guest, Visitor. Authoritative answer to "may this player do this here" |
| `InteractionService.server.lua` | `ServerScriptService/` | Single validator for every `ProximityPrompt`. Re-checks distance and rank server-side |
| `SaveService.server.lua` | `ServerScriptService/` | DataStore wrapper: retry with backoff, session locking, schema versioning |
| `OwnerService.server.lua` | `ServerScriptService/` | Owner-only controls — set time, set weather, lock a wing, teleport, summon staff |

**Rank model**

| Rank | Granted to | Can |
| --- | --- | --- |
| Owner | Place owner | Everything, including owner controls |
| Resident | Explicit whitelist | All rooms except the owner's suite; drive cars |
| Guest | Invited in session | Public rooms, grounds, clay range |
| Visitor | Anyone else, if opened | Front drive and gardens only |

### 5.2 Realism layer

Built second, because it changes how every later system feels and is cheap to
get wrong once content exists.

| Script | Path | Responsibility |
| --- | --- | --- |
| `CharacterController.client.lua` | `StarterPlayerScripts/` | Neck `Motor6D` tracking toward the camera look vector; torso counter-lean; breathing idle offset |
| `HeadTrackingService.server.lua` | `ServerScriptService/` | Receives a compressed neck angle per client at ~20Hz, relays to clients within 150 studs |
| `FootIKController.client.lua` | `StarterPlayerScripts/` | Downward raycast per foot, adjusts ankle and hip height on slopes and stairs |
| `AnimationController.client.lua` | `StarterPlayerScripts/` | Custom R15 animation set, idle variation, walk/run blend by velocity |
| `CameraController.client.lua` | `StarterPlayerScripts/` | Over-shoulder default, FOV control, low-amplitude sway, interior collision handling |
| `FootstepController.client.lua` | `StarterPlayerScripts/` | Material-aware footsteps — marble, gravel, hardwood, carpet, grass |

**Head tracking replication**

Head movement is the stated priority, so the budget is worth stating plainly.
The naive version — a remote fired every frame per player — is what breaks
these systems. The design:

- Client computes its own neck CFrame locally every frame, so the owning player
  sees zero latency.
- Client sends a quantised pitch/yaw pair at 20Hz, and only when the angle has
  changed beyond a small threshold.
- Server relays to subscribers within 150 studs, not to everyone.
- Receiving clients interpolate toward the last received angle rather than
  snapping to it.

At single-player occupancy this costs almost nothing; it stays correct if guests
arrive.

### 5.3 World and atmosphere

"Everything real" is mostly this section, and most of it is configuration rather
than code.

| Script | Path | Responsibility |
| --- | --- | --- |
| `TimeService.server.lua` | `ServerScriptService/` | The single authoritative estate clock. Publishes time to clients and drives NPC schedules |
| `AtmosphereService.server.lua` | `ServerScriptService/` | Applies and transitions the lighting stack |
| `WeatherService.server.lua` | `ServerScriptService/` | Weather state machine with timed transitions, feeding lighting and ambience |
| `AmbienceService.server.lua` | `ServerScriptService/` | Per-zone sound beds, crossfaded on zone entry |

**Lighting stack** — set once in the place file, modulated at runtime:

- `Lighting.Technology = Future` (required; the other modes cannot carry this look)
- `Atmosphere` — density, haze, glare tuned per weather state
- `Clouds` — cover and density driven by weather
- Custom `Sky` with a real skybox asset set; not the default
- Post-processing: `DepthOfField` (subtle), `SunRaysEffect`, `ColorCorrection`, `BloomEffect` at low intensity
- `SurfaceAppearance` with PBR maps on hero materials — stone, timber, brass, marble

**Weather states**

| State | Lighting | Audio | Notes |
| --- | --- | --- | --- |
| Clear | High brightness, tight haze, low cover | Birds, distant surf | Default daytime |
| Overcast | Reduced brightness, raised haze, high cover | Wind | Flattens shadows |
| Rain | Low brightness, dense haze, full cover | Rain, rain-on-glass indoors | Particle emitters, wet `ColorCorrection` |
| Fog | Short fog distance, dense haze | Muffled, sparse | Dawn and dusk only |
| Night | Interior lights up, moonlight ambient | Insects, owls | Driven by `TimeService`, not a weather state proper |

### 5.4 Staff

The largest engineering item. Designed as data plus one driver, never as scripts
parented to each character.

| Script | Path | Responsibility |
| --- | --- | --- |
| `NPCDefinitions.lua` | `ReplicatedStorage/Modules/` | Per-staff-member appearance, home zone, schedule, dialogue tree, task list |
| `NPCService.server.lua` | `ServerScriptService/` | Spawns, owns and updates every NPC from a single loop |
| `ScheduleService.server.lua` | `ServerScriptService/` | Maps estate time to the active task for each staff member |
| `PathingService.server.lua` | `ServerScriptService/` | Pre-baked waypoint graph with A* over nodes; `ComputeAsync` only for off-graph movement |
| `NPCTasks/*.lua` | `ServerScriptService/NPCTasks/` | One module per behaviour, each exposing `start`, `step`, `stop` |
| `DialogueService.server.lua` | `ServerScriptService/` | Serves dialogue trees, rank-aware, with state memory per staff member |
| `DialogueClient.client.lua` | `StarterPlayerScripts/` | Diegetic dialogue presentation |
| `NPCAnimator.client.lua` | `StarterPlayerScripts/` | Reads a replicated state attribute per NPC and plays the matching animation |

**Initial staff roster**

| Staff | Home zone | Routine |
| --- | --- | --- |
| Butler | Entrance hall | At the door 07:00–22:00; greets arrivals; attends the drawing room when summoned |
| Housekeeper | Manor interior | Rotates rooms through the day, dusting and tidying |
| Cook | Kitchen | Prepares at 07:00, 12:00, 18:00; otherwise in the kitchen or cellar |
| Groundskeeper | Cottage, gardens | Mows 10:00–12:00, tends the parterre 14:00–16:00, shuts the gate at dusk |
| Stablehand | Stables | Morning and evening rounds; idles at the stable yard |
| Gatekeeper | Gatehouse | Opens the gate for recognised arrivals; closes it at night |

**Task modules**: `Idle`, `Walk`, `Sweep`, `Dust`, `Mow`, `Tend`, `Serve`,
`Patrol`, `Greet`, `Converse`.

**Performance stance**

- Cap at 8 concurrent NPCs; the roster above is 6.
- Disable unused `Humanoid` states (climbing, swimming, jumping) per NPC.
- `NPCService` steps NPCs round-robin at 10Hz, not every NPC every frame.
- NPCs outside the player's streamed region tick a cheap "logical" update —
  schedule advances, position lerps along the graph — with no physics.

### 5.5 Vehicles

| Script | Path | Responsibility |
| --- | --- | --- |
| `VehicleDefinitions.lua` | `ReplicatedStorage/Modules/` | Per-car mass, torque curve, suspension stiffness and travel, steer angle, top speed |
| `VehicleService.server.lua` | `ServerScriptService/` | Spawn, despawn, key ownership, occupancy, damage state |
| `ChassisController.client.lua` | `StarterPlayerScripts/` | Input handling, gear logic, camera coupling |
| `GarageService.server.lua` | `ServerScriptService/` | Garage doors, spawn pads, car selection |

**Network ownership** is the whole game here. On entry the server sets the
chassis assembly's network owner to the driver; on exit it returns ownership to
the server. Skipping this makes every car feel like it is driving through mud,
and no amount of suspension tuning will fix it.

Starting fleet: three cars — a saloon, an estate wagon, a convertible — plus a
utility vehicle for the groundskeeper. Definitions-driven, so the fleet grows
without code changes.

### 5.6 Clay shooting

Self-contained, and the most immediately satisfying thing on the grounds. Good
candidate for the first feature slice after the foundation.

| Script | Path | Responsibility |
| --- | --- | --- |
| `SkeetService.server.lua` | `ServerScriptService/` | Round flow, stand rotation, scoring, trap sequencing |
| `DiscService.server.lua` | `ServerScriptService/` | Spawns clays with launch velocity, handles break-apart and cleanup |
| `ShotgunService.server.lua` | `ServerScriptService/` | Authoritative hit resolution over a spread cone; ammunition state |
| `ShotgunClient.client.lua` | `StarterPlayerScripts/` | Aim down sights, recoil, shell ejection, break-action reload, lead indicator off by default |

**Hit resolution**: the client sends a fire event with its aim ray; the server
re-traces that ray against clay positions it owns, within a tolerance cone. The
client never reports a hit. Clays are server-owned parts so their trajectories
are consistent for everyone watching.

**Round format**: 25 clays over five stands, singles and doubles, scored on the
post at the range and recorded to the owner's record via `SaveService`.

### 5.7 Interface

| Script | Path | Responsibility |
| --- | --- | --- |
| `UITheme.lua` | `ReplicatedStorage/Modules/` | Palette, type scale, spacing, easing curves. Sole source of visual constants |
| `UIComponents.lua` | `ReplicatedStorage/Modules/` | Panel, button, prompt, list — built once, reused |
| `InteractionClient.client.lua` | `StarterPlayerScripts/` | Styled interaction prompts |
| `PocketWatchController.client.lua` | `StarterPlayerScripts/` | Raise-to-view watch showing estate time and weather |
| `EstateMapController.client.lua` | `StarterPlayerScripts/` | Physical wall map; opens on approach, shows staff positions |
| `LedgerController.client.lua` | `StarterPlayerScripts/` | Desk ledger for settings and the clay record |

**Direction**: diegetic. No persistent HUD. Time comes from a watch the player
raises, navigation from a map on the wall, settings from a ledger on the study
desk. This is more work than screen GUIs and it is the single clearest way the
place will read as deliberately made rather than assembled from defaults.

Where screen-space UI is unavoidable — a settings panel, a score summary — it
uses `UITheme` only: charcoal grounds, champagne rules, generous margins, one
weight of type at two sizes.

### 5.8 Life on the estate

The systems above make a working estate. These make it one worth spending an evening in. Each is
small on its own; together they are most of the difference between a well-built map and a place
that feels inhabited.

| Script | Path | Responsibility |
| --- | --- | --- |
| `CompanionService.lua` | `src/server/Services/` | A dog. Follows the owner at a loose distance, sits when you stop, waits outside doors it cannot pass, comes when called, and sleeps in front of a lit hearth. Uses the same waypoint graph as staff |
| `CompanionController.lua` | `src/client/Controllers/` | Companion animation state and the whistle/call input |
| `SeasonService.lua` | `src/server/Services/` | Spring, summer, autumn, winter on a long cycle driven by `TimeService` |
| `HearthService.lua` | `src/server/Services/` | Fireplaces lit by hand. Light, flicker, chimney smoke visible from the grounds, burn-down over hours |
| `PostService.lua` | `src/server/Services/` | A letter or two on the hall table each morning |
| `GramophoneService.lua` | `src/server/Services/` | Record player in the drawing room, server-synced so everyone hears the same groove at the same timestamp |
| `Records.lua` | `src/shared/` | The record collection as data — sleeve art, title, asset ID, year |
| `GuestBookService.lua` | `src/server/Services/` | Physical book in the entrance hall; every visitor signs it with a date, persisted |

**The dog.** The single highest-value item on this list for a place meant to be enjoyed alone. An
empty mansion is lonely in a way a mansion with a dog in it is not. Keep it quiet — no quest
markers, no stats, no inventory. It follows, it waits, it sleeps by the fire. Name set in
`Config.lua`.

**Seasons.** The grounds are static geometry, so the cheapest way to make them feel alive over time
is to change their dress. Tagged `SeasonalFoliage` instances swap colour and transparency; winter
bares the orchard and accumulates snow on tagged `SnowSurface` parts; autumn warms the lighting and
drops leaves in the hedge walk; spring blossoms. Ambience follows — birdsong in spring, wind in
winter. One tag set, four palettes, and the estate stops looking like the same afternoon forever.

**Hearths.** Fire is the warmest thing you can put in a cold charcoal palette. Lighting a fire
should be a deliberate act with a match, not a toggle, and the smoke should show from the drive so
the house reads as occupied from outside.

**The post.** Letters are the cheapest possible world-building: they imply everything beyond the
gates without building any of it. Estate business, a note from the groundskeeper about the orchard,
a seasonal notice, an invitation. Read at the hall table or in the study ledger.

**The gramophone.** A record player in the drawing room, browsing physical sleeves rather than a
menu. The owner's own uploads belong here.

**Lights out.** Not a script of its own — a behaviour of `ScheduleService`. At night the staff
visibly close the house: room lights go out one by one, shutters draw, the gate shuts, the butler
walks a final circuit and retires. Watching the house go to sleep is the single best argument that
the staff are real and not decoration.

**The guest book and the gallery.** Everyone who visits signs the book in the entrance hall. Recent
signatories appear as framed portraits on the gallery landing. Over a year the estate accumulates a
visible history of who has been there.

**Range records.** Personal bests on the scoring post at the clay range, seasonal high score, and a
plaque for a clean 25.

## 6. Technical architecture

### 6.1 Tag-driven instances

No scripts parented to individual parts. Objects carry `CollectionService` tags
and a single service claims each tag:

| Tag | Claimed by |
| --- | --- |
| `EstateDoor` | `DoorService` |
| `EstateLight` | `LightingService` |
| `EstateSeat` | `SeatingService` |
| `EstateZone` | `AmbienceService` |
| `VehiclePad` | `GarageService` |
| `TrapHouse` | `SkeetService` |
| `NPCWaypoint` | `PathingService` |

An estate with 40 doors and 200 lights cannot afford a script per instance, and
the place file becomes unmanageable long before it becomes slow.

### 6.2 Server authority

Every state change is decided on the server. Clients send intent, never
outcomes. Specifically: clients do not report hits, do not report proximity,
do not set their own rank, and do not write to DataStores.

### 6.3 One clock

`TimeService` is the only source of estate time. Lighting, staff schedules,
weather and the pocket watch all read from it. Separate clocks drifting against
each other is the defect that is hardest to find later.

### 6.4 Update budget

| Loop | Rate | Owner |
| --- | --- | --- |
| Head tracking send | 20Hz, threshold-gated | Client |
| Head tracking relay | 20Hz, 150-stud cull | Server |
| NPC step | 10Hz, round-robin | Server |
| Schedule evaluation | 1Hz | Server |
| Weather transition | Tween over 30–90s | Server |
| Foot IK | Every frame, local character only | Client |
| Chassis | Every frame, driver only | Client |

### 6.5 Module contract

One module per file, returning a single table. Services expose `start()` and
nothing else; `EstateBootstrap.server.lua` requires and starts them in
dependency order. No service requires another service — shared state goes
through data modules.

## 7. Build slices

Each slice ends somewhere worth standing in.

**Slice 1 — foundation and feel**
`Remotes`, `EstateData`, `AccessService`, `InteractionService`, `TimeService`,
`AtmosphereService`, `CharacterController`, `HeadTrackingService`,
`CameraController`, `FootstepController`.
Outcome: walk the grounds at dusk under a real sky, head tracking live, doors
and prompts working. The place already feels right before there is any content.

**Slice 2 — the house awake**
`NPCDefinitions`, `NPCService`, `ScheduleService`, `PathingService`, the first
four task modules, `NPCAnimator`, butler and groundskeeper.
Outcome: staff keep routines whether or not anyone is watching.

**Slice 3 — the drive**
`VehicleDefinitions`, `VehicleService`, `ChassisController`, `GarageService`.
Outcome: take a car out of the garage and down the drive.

**Slice 4 — the range**
`SkeetService`, `DiscService`, `ShotgunService`, `ShotgunClient`.
Outcome: a scored round of 25.

**Slice 5 — diegetic interface**
`UITheme`, `UIComponents`, `PocketWatchController`, `EstateMapController`,
`LedgerController`.
Outcome: no HUD anywhere, and the place stops looking like a Roblox place.

**Slice 6 — depth**
`WeatherService`, `AmbienceService`, `FootIKController`, `DialogueService`,
remaining staff and task modules, `SaveService` records.

**Slice 7 — life on the estate**
`SeasonService`, `HearthService`, `CompanionService` and `CompanionController`,
`PostService`, `GramophoneService` and `Records`, `GuestBookService`, the
lights-out routine in `ScheduleService`, and range records in `SkeetService`.
Outcome: the estate changes with the season, the fires are lit, the post comes,
the house goes to sleep at night, and the dog is asleep in front of the hearth.

## 8. Constraints

All Lua is Lua 5.1-compatible Luau, validated by `luac5.1 -p` in the build. No
compound assignment, no `continue`, no backtick interpolation, no type
annotations. Full rules in `CLAUDE.md`; the build fails rather than warns.

The place ships as a single generated `out/velmont-estate.rbxlx`. Geometry is
built in Studio and committed as assets; scripts are never authored inside the
place file.

## 9. Open questions

1. Is the owner's suite interactive, or scenery? Affects whether sleep and a
   time-skip mechanic are in scope.
2. Horses in the stables — animated NPCs, or static set dressing? Animated
   quadrupeds are a slice of their own.
3. Does weather need to persist across sessions, or reset each join?
4. Should staff recognise and react to individual guests, or treat all
   non-Owner ranks identically?
5. Is there a progression axis at all — restoring wings, acquiring cars — or is
   the estate complete from the first join?

## 10. Non-goals

- Monetisation of any kind
- Combat against players
- Minigames unrelated to the estate
- Anything aimed at a young audience
