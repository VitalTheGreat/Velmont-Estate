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
| Vehicles | **Constraint-based chassis**, except the owner's own A-Chassis cars | Estate speeds are low; constraints give good feel at roughly a quarter the work of a raycast chassis. The owner drives a downloaded A-Chassis car (the Vulcan) as is — see §5.5 | Medium — `ChassisController` rewrite, definitions survive |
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

**As built (Slice 6: saving)**

- Each player's record lives in `src/shared/Profiles.lua` (server-side, in memory): `Dialogue`
  (what each member of staff remembers) and `Range` (rounds and best). Services change it there
  and call `Profiles.touch`; they never touch a DataStore.
- `SaveService` is the only DataStore code. It uses one key per player (`player_<UserId>` in
  `VelmontRecords`), `UpdateAsync` with four tries and doubling backoff, and a session lock
  (JobId plus time, refreshed by the two-minute autosave, stale after ten minutes). A record
  locked by another server is loaded read-only and never overwritten. Records are upgraded
  through `Profiles.upgrade` (bump `Profiles.Version` with any change to the default). Saves run
  on leaving and on shutdown.
- **Off until the owner approves:** `Config.Save.Enabled = false`. While off, nothing is read or
  written and records last for the visit. Turning it on changes nothing else.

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

**As built (Slice 6: foot IK)**

- `FootIKController` (client) works on the six R15 characters nearest the camera: this player,
  other players and the staff. Three rays each (the body's ground and each foot's) lower the hips
  to the lower foot's ground and set each foot on its own with an `IKControl`. It fades out by
  walking pace, so walks and runs play as animated, and it is purely local.
- It handles both rig joints: `Motor6D` hips (offset `C0`) and the newer `AnimationConstraint`
  hips (offset the root attachment). The owner's avatar uses the latter.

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

**As built (Slice 6: weather)**

- `WeatherService` runs the states on the one clock. Each lasts a random span of estate hours,
  then eases into one of its `Next` states by weight over 0.75 estate hours. Fog is chosen, and
  lasts, only at dawn and dusk. Everything is in `Config.Weather`.
- It never sets a lighting property. It writes `Weather_<field>` (scale) and
  `WeatherAdd_<field>` (offset) attributes on `Lighting`, and `AtmosphereService` applies them on
  top of the time of day, clamped to each property's range. Cloud cover and density have no
  keyframes; they start from `Config.Atmosphere.Clouds` and only the weather moves them.
- The state being moved toward, and when the move began, are the `EstateWeather` and
  `EstateWeatherSince` attributes on ReplicatedStorage (read by the watch, rain and ambience), and
  the `WeatherChanged` Bus topic on the server.
- `WeatherController` (client) draws the rain as particles over the camera, eased across the same
  transition and stopped under any roof. The streak texture is a built-in placeholder,
  TODO(assets). Rain on glass and the audio column wait for licensed sounds.
- Ambience is `AmbienceController` on the client, not a server service: what a player hears is
  theirs alone. One bed plays at a time, crossfaded. The order of choice is a zone's own bed,
  then the weather's, then day or night, indoors (a roof overhead) or out. All eight beds in
  `Config.Ambience` are silent until licensed `SoundId`s are chosen (TODO(audio)).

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

**As built (Slice 2)**

- Code lives in `src/server/Services/` (`NPCService`, `ScheduleService`, `PathingService`),
  `src/server/NPCTasks/` and `src/shared/` (`NPCDefinitions`, `NavGraph`, `StaffState`). Services
  never require each other: `ScheduleService` writes the entry in force to `StaffState`,
  `PathingService` feeds `NavGraph`, and `NPCService` reads both.
- Places are data, not part names: an `NPCWaypoint` part carries a `Place` attribute
  (`ButlerPantry`, `EntranceHall`, `Cottage`, `Lawn`, `Parterre`, `MainGate`, …). Waypoints in
  clear sight within 60 studs link themselves; `WaypointId` + `Links` attributes force a link
  round corners and up stairs.
- `Mow`, `Tend` and `Dust` are one `Tend` task (work each waypoint of a place in turn, showing the
  entry's `State`); the module list above is behaviours, not files.
- "Logical" update is by distance, not streaming: an NPC with no player within 220 studs is
  anchored and slid along its route at walking pace; nearer, it is a server-owned Humanoid.
- Staff open doors by `DoorId` through `DoorService` (the dusk gate), never by touching parts.

**As built (Slice 6: the household)**

- Five staff are on the roster: the butler, housekeeper (Mrs Hale, rooms in rotation 08:00–17:00),
  cook (Mrs Briggs, at the range 06:30, 11:30 and 17:30), groundskeeper and gatekeeper (Mr Dunne, at
  the gate 07:00–21:00). The stablehand waits until there are stables (question 2).
- `studio/SetupHousehold.lua` lays out `Workspace.Household`: nine places (`EntranceHall`,
  `ButlerPantry`, `Kitchen`, `EastWing`, `Lawn`, `Parterre`, `Cottage`, `Gatehouse`, `MainGate`)
  and chains of plain waypoints along the routes `PathfindingService` finds between them. A corner
  waypoint is nudged until it sees both neighbours, and the script checks that the graph connects
  the way `NavGraph` will link it. Run again after moving furniture.
- Not yet placed: the west wing and sunken bar (behind doors not yet tagged `EstateDoor`), the
  gardens below the east terrace and the clay range (no walkable way down). The `Kitchen` and
  `ButlerPantry` places are rooms of the east wing chosen for now, not the rooms' real names;
  rename the `Place` attributes once the owner says which rooms they are.
- `Dust`, `Sweep` and `Cook` are `StaffState`s of the `Tend` task. Their animations are
  TODO(animations) and fall back to idle.

**As built (Slice 6: dialogue)**

- `NPCService` puts a "Speak" prompt on each member of staff (`ActionId` `Converse`).
  `DialogueService` claims it once `InteractionService` has validated it. While a conversation
  lasts, `StaffState.conversations` outranks the schedule: the `Converse` task halts them, nods
  and keeps them turned to the speaker, and the schedule resumes when it ends.
- Trees are data in `src/shared/Dialogue.lua`, one per staff member. Openings and lines are
  chosen on the server by conditions: first meeting, spoken to today, hours, weather, rank. The
  client (`DialogueController`) only draws the line and sends back the number of the reply
  picked. A pick from out of reach, walking away (14 studs) or 90 idle seconds ends it.
- What each member of staff remembers (times spoken, last estate day) lives in `Profiles`, the
  per-player record. It is kept for the visit only until `SaveService` writes are approved.
- Nobody is addressed as sir or madam. Staff clothing is still unset (TODO(assets)), so they
  appear as plain mannequins.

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

**As built (Slice 3).**

- Cars live as models in `ServerStorage` tagged `VehicleTemplate` with a `VehicleId` attribute;
  each parks on a part tagged `VehiclePad` with the same `VehicleId` (and an optional `DoorId`
  for the garage door to open). Every car is brought out onto its pad at server start; while it
  is away and nobody is driving it, its pad offers "Have it brought round".
- Constraint chassis: wheel parts carry a `Wheel` attribute (FL/FR/RL/RR); each hangs on a
  CylindricalConstraint (slide = suspension, motor = drive/brake) with a spring alongside;
  front wheels steer by turning the body-side attachment on the driver's client.
- **Owner-approved exception — the Vulcan.** The owner's car is a downloaded A-Chassis 6C kit,
  kept as downloaded (`Chassis = "Template"` in `VehicleDefinitions`). Its scripts drive it, take
  network ownership for the driver with no further check, and run lights and sound plugins over
  RemoteEvents that trust the client: an accepted break of "the server is the only authority"
  for this car only. `VehicleService` spawns it (anchored, faced by its driver's seat, since the
  kit builds its suspension where it finds the car), turns away drivers below `RequiredRank`,
  and leaves the rest alone. The kit's auto-updater (`Tune.AutoUpdate`) loads a Roblox asset at
  runtime and can replace the Drive script with what it finds — remote code — so it is switched
  off in the template; keep it off if the kit is ever replaced. Several legacy scripts in the kit
  (`Pickup`, the `Owner` scripts) refer to parts the model does not have and log errors.
- With more than one `VehicleSeat` in a template, mark the driver's with a `DriverSeat` attribute.
- Damage state is not built: a client-owned car cannot be trusted to report its own damage.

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

**As built (Slice 4).**

- Modules: `SkeetService`, `DiscService`, `ShotgunService` (server); `ShotgunController`,
  `ClayController` (client); shared `ClayFlight`, `RangeState`, `CameraEffects`.
- Map pieces: `TrapHouse` parts with `House` = `High` or `Low` (the front face is the window;
  optional `LaunchSpeed` / `LaunchElevation` attributes override `Config.Clay.Houses`),
  `ShootingStand` parts with `Stand` = 1..5, and one `RangePost` (its front face carries the
  scorecard; its prompt begins or stops a round). Optionally a Tool tagged `ShotgunTemplate` in
  `ServerStorage` (an Attachment with a `Muzzle` attribute marks the barrels); without one,
  rounds are shot without a gun model.
- **Clays are not physics parts.** The design said "server-owned parts"; as built, a clay is an
  anchored server part carrying its launch (origin, velocity, server time). Its flight is a closed
  form (gravity and linear drag, `ClayFlight`) that every client flies locally against
  `GetServerTimeNow`, and that the server sweeps at 20Hz for landings and resolves shots against.
  Everyone sees the same curve, and nothing streams position.
- Hit resolution: the server rewinds by half the shooter's ping (capped), follows the shot out
  at `ShotSpeed` to where each airborne clay would meet it, and breaks a clay inside the pattern:
  certain within `InnerConeDegrees`, falling to nothing at `OuterConeDegrees`, less the clay's
  apparent size, with a clear line from the head. Leading the bird is real.
- Controls while on the range: F / X call "Pull!", left mouse / R2 fires, right mouse / L2 aims
  (narrower field of view), R / Y breaks to reload two shells. A small bead at the centre of view
  is the only mark on screen; the lead indicator stays off (`Config.Shotgun.LeadIndicator`).
- Round flow follows `Config.Range.Sequence`. Walking more than `AbandonDistance` from the stand
  for `AbandonSeconds`, dying or leaving ends the round unrecorded. A finished round is
  published as `RangeRoundFinished(player, hits, card)` and kept in the player's record
  (`Profiles.Range`, the last `KeepRounds` rounds and the best), which `SaveService` stores once
  its writes are approved.
- **Laying out the range:** keep every stand at least ~20 studs from the clays' flight lines. A
  clay passing 10 studs from the gun sweeps ~7° in one frame, wider than the whole pattern, and
  becomes a matter of network luck rather than skill (seen in testing).
- **Where it is:** `studio/SetupRange.lua` lays the range out on the slope behind the manor
  (stands at z 665 facing downhill, away from the house; High tower at x 470, Low house at x 650;
  the post behind the stands facing the walk down). Because the stands sit ~7 studs above the
  houses, each house carries a steeper `LaunchElevation` (22 and 25 degrees) so the birds cross
  about 17 studs above the stands. A full round there scored 25 of 25 with a correct lead.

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

**As built (Slice 5).**

- Shared: `UITheme` (the only visual constants), `UIComponents` (screen, panel, list, text, rule,
  button, fade), `Settings` (the player's own choices, held on their client for the visit).
- `InterfaceController` hides Roblox's health bar, backpack, player list and emote wheel. Chat
  stays. Tools the estate hands over are equipped by the server.
- `PromptController` (the design's `InteractionClient`) switches every ProximityPrompt to the
  Custom style on the client and draws it in the estate's hand. Server validation is untouched.
- `PocketWatchController`: T (or d-pad up) raises a drawn pocket watch reading the one clock,
  with the day and, once those services exist, the weather and season (`EstateWeather` and
  `EstateSeason` attributes on ReplicatedStorage). The second face for needs comes with Slice 9.
- `EstateMapController` claims `EstateMap`: the map is a survey of the real grounds made once
  on each client (one downward ray per cell, inked by what it meets), so it never goes out of
  date. Within 18 studs, staff and the viewer appear as live marks. `studio/SetupInterface.lua`
  stands it on an easel at the west side of the entrance hall, turned toward the front door.
- `LedgerController` claims `EstateLedger`: the book on the study table upstairs (tagged by the
  same script). Pages: Settings (camera sway, field of view, footsteps) and The range (this
  visit's rounds, from `SkeetService` through the `RangeRecord` request). Settings and records
  are kept for the visit only until `SaveService` writes are approved.
- The ledger and map prompts are made on the client. They open local views and change nothing
  on the server, so `InteractionService` has nothing to validate.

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

**As built (Slice 7: seasons)**

- The season turns every `RealDaysPerSeason` (7) real days, so a year is four weeks. It counts
  real calendar days, not estate days. Estate hours restart with every server, so a season
  counted in estate days would reset each visit. `TimeService` therefore also publishes the UTC
  calendar day (`EstateCalendarDay`, read through `Clock.calendarDay`). It is still the one clock.
  `Config.Season.Fixed` holds a season in place.
- `SeasonService` dresses each tagged part relative to how it was built in Studio: a tint, a
  replacement colour, transparency or material, by kind. Summer restores everything exactly.
  Most of the imported trees and bushes are textured or use SurfaceAppearance, which ignores
  colour. In practice the season shows in the light (tint, saturation, haze), the lawns, the
  hedges, flowers hidden in winter, and snow on the lawns and roofs.
- `studio/SetupSeasons.lua` tagged about 20,000 parts by their imported model names: Canopy,
  Shrub, Flower and Lawn, plus 310 roof parts as `SnowSurface`. No orchard is tagged yet: tag its
  canopies `Foliage = Orchard` to have them bare in winter.
- **Hearths (as built):** `studio/SetupHearths.lua` lays three: drawing room, library and
  cellar. Each has an invisible `EstateHearth` part in the grate and an `EstateChimney` part on
  the roof above it. Hold "Strike a match" (1.2 s) to light a fire; "Add a log" extends it. The
  server stores only `BurnsUntil` (an estate hour) and publishes `HearthChanged`.
  `HearthController` draws the flames, the flickering light and the chimney smoke from that
  attribute, so a fire burns down with no network traffic. The crackle needs a licensed sound
  (`Config.Hearth.CrackleSoundId`). Staff do not light fires yet: the west wing is not on the
  waypoint graph.
- **The post (as built):** at 08:00 each estate morning `PostService` lays one or two letters
  from `src/shared/Letters.lua` on the hall table, by the front door on the east side
  (`PostTable`, placed by `studio/SetupPost.lua`). Letters are chosen by season and weather, and
  none repeats among the last six. "Read" opens them (`PostController`), one at a time; walking
  away puts them down. Not yet in the study ledger.
- **The gramophone (as built):** a walnut cabinet gramophone built by
  `studio/SetupGramophone.lua` against the drawing room's south wall, under a painting
  (`EstateGramophone`). Its records are in the cupboard below: "Choose a record" opens the
  sleeves one at a time. The server checks reach and rank before it puts one on or lifts the
  needle. What plays is two attributes, the record and its start time, so every client hears the
  same moment and the record turns at 78 rpm. All six records in `src/shared/Records.lua` have
  empty `SoundId`s until you supply licensed uploads; until then the sleeves can be browsed but
  not played.
- **The guest book and the gallery (as built):** `studio/SetupGuestBook.lua` lays the book open
  on the entrance hall's console table, at the end away from the post (`GuestBook`). It also hangs
  three gilt frames on the gallery landing's west wall (`GalleryFrame`, ordered by their `Frame`
  attribute). Holding "Sign" writes your display name and the real date into the book, once a day
  each; "Read" (F) shows the newest 14 lines. The newest signatories hang in the frames, newest
  in Frame 1: the server names the sitter, and each client draws their avatar headshot with a
  brass name plate. **Not yet persisted:** the book lives in `src/shared/GuestBook.lua` and lasts
  as long as the server. Keeping it in the DataStore is a saved-data change and waits on the
  owner's approval, together with SaveService.
- **Lights out (as built):** `ScheduleService` closes the house room by room on the hours in
  `Config.LightsOut`: the cellar at 22:00, the east wing at 22:24, the centre at 22:42, the west
  wing at 23:00, the entrance hall at 23:18, and upstairs at 23:45. It records which rooms are dark
  in `StaffState.darkRooms` and announces each on `RoomLightsChanged`. The new `LightingService`
  owns `EstateLight` and puts each room's lamps out one after another; at 06:30 they return to the
  state they were in on the map. The butler walks the east wing and then the hall as the rooms go
  dark, and retires to the pantry at 23:21, just after the hall goes dark.
  `studio/SetupLights.lua` tagged the 118 lamps under a ceiling inside the manor. Their `Room` is
  the wing and floor (Cellar, EastWing, Centre, EntranceHall, WestWing, Upstairs), cut at
  measured walls, until the zones have real bounds.
  Not built: shutters (the map has none). The gate is already shut at dusk by the groundskeeper.
- **Range records (as built):** the scoring board's last line gives the shooter's personal best
  (already kept in `Profiles`) and the best round of the season. The back of the scoring post has
  a brass plaque, "A CLEAN 25", naming everyone present whose best is a clean score. No new saved
  fields were added. **The season's best lasts only as long as the server**, and the plaque lists
  only shooters who are here, until the owner approves keeping estate-wide records in the
  DataStore.
- **The dog (as built):** Bramble (`Config.Companion.Name`) is a black Labrador, the owner's
  choice of a free Creator Store mesh (asset 140234030346127, RSG_Ukraine, no scripts) kept in
  ServerStorage as `BlackLabrador`. `studio/SetupCompanion.lua` builds `Workspace.Bramble`
  (`EstateCompanion`), home on the drawing room hearth rug.
  - **Who he follows:** the owner, or whoever last called him with G (L3 on a gamepad).
  - **Following:** he trots to within 5 studs, and runs when more than 30 studs behind.
  - **When you stop:** he sits after 3 s and lies down after 25 s. After a minute, with a fire
    lit within 60 studs, he goes and sleeps in front of it.
  - **With nobody to follow:** he goes to a lit fire, or home.
  - **Getting about:** he goes straight where the way is clear, and by Roblox pathfinding where
    it isn't. Where there's no way through, such as a shut door, he sits and waits.
  - **How he moves:** the server moves him at 10 Hz and sets his State and Speed. Each client
    draws a local copy gliding after that position with a trot bob.
  - **How he's posed:** the mesh has no rig, so he's posed whole. To sit, he pitches up about his
    front feet. To lie or sleep, he settles into the floor so his legs fold out of sight.

  Differs from §6: he doesn't route over the staff waypoint graph, because his goal is usually a
  moving person rather than a waypoint. The map's cartoon "Sleepy Dog" is left in place for the
  owner to remove; it doesn't match the house.
  Untested: waiting at a shut door (the code path is there).
- Not built: leaf fall in the hedge walk (needs a licensed leaf texture), and gradual snow
  accumulation (snow arrives with the season).

### 5.9 Service — the household at work

The staff exist to be asked for things. This is the system that makes them more than scenery, and
it is the centre of the estate rather than a side feature.

| Script | Path | Responsibility |
| --- | --- | --- |
| `Catalogue.lua` | `src/shared/` | What each staff member can provide, as data: item, where it is fetched from, how long it takes, which rank may ask |
| `RequestService.lua` | `src/server/Services/` | The request queue. Routes a request to the right staff member, reserves them, and sees it through to delivery or failure |
| `CarryService.lua` | `src/server/Services/` | Items held in hand — welds the real instance to the carrier, handles handover between two characters |
| `RapportService.lua` | `src/server/Services/` | Per-staff, per-player warmth. Raised by tips, courtesy and being served in return |
| `TipService.lua` | `src/server/Services/` | Crowns from a player to a staff member or to another player |
| `ServiceController.lua` | `src/client/Controllers/` | The asking interface — approach a staff member, see what they can offer, choose |

**How a request runs.** You approach the butler and ask for a whisky. `RequestService` checks your
rank against the catalogue entry, reserves the butler (he stops his current task and remembers
where he was), he paths to the cellar, `CarryService` puts a real decanter in his hand, he paths
back to wherever you now are — not where you were — hands it over, and returns to his routine. The
whole thing is interruptible: walk off mid-errand and he finds you, or gives up gracefully after a
while and puts it back.

**Starting catalogue**

| Staff | Provides |
| --- | --- |
| Butler | Drinks, the newspaper, your coat, draws a bath, lights a fire, announces a visitor |
| Cook | Meals by course — breakfast, lunch, dinner, something light, a pot of tea |
| Housekeeper | Fresh linen, turns down a room, fetches something you left elsewhere |
| Groundskeeper | Cut flowers, firewood, a lantern, tools |
| Stablehand | Brings a horse round, stables one |
| Gatekeeper | Opens the gate, announces who is at it |

**Serving them back.** The reciprocal direction is the part most games skip and the part that makes
this feel like a household rather than a vending machine. Pour the butler a drink when the house is
closed for the night. Carry tea out to the groundskeeper in the rain. Sit with the cook in the
kitchen. Each raises rapport, and rapport shows up as warmth in dialogue, quicker service, and
small unasked-for gestures — a fire already lit when you come down, your usual drink poured without
being asked.

**Tips.** Paid in **crowns**, the estate's household coin.

- Crowns are earned in-experience only. They are **never purchasable with Robux** and **never
  wagered** — this is a hard rule, carried for the same reason Notturno carries it.
- Tipping a staff NPC raises rapport.
- Players may tip other players. Guests arrive with a small allowance so the gesture is available
  to them.

**Guests and staff.** Real players can ask the staff for things too, limited by rank: Visitors get
nothing, Guests get drinks and meals, Residents get most of the catalogue, the Owner gets all of
it. Staff always prioritise the Owner, and queue everyone else in order of asking.

**Players as staff (optional).** Guests may clock in to a staff role and take requests themselves,
earning crowns. This turns a quiet evening into a working house when friends are on. Off by default;
the NPCs cover every role when no player holds it, exactly as they do when nobody is online.

### 5.10 Needs

Sims-style needs, built so they deepen the estate rather than turn it into a chore list.

| Script | Path | Responsibility |
| --- | --- | --- |
| `Needs.lua` | `src/shared/` | Decay rates, thresholds, what satisfies what |
| `NeedsService.lua` | `src/server/Services/` | Authoritative per-player needs state, decay, satisfaction, persistence |
| `NeedsController.lua` | `src/client/Controllers/` | Diegetic expression of need state |

**The needs**: Hunger, Thirst, Rest, Hygiene, Warmth.

**Pace.** Decay is measured against the estate clock, not real minutes, and it is generous. A full
need should take most of an in-game day to become pressing. This is a country estate, not a
survival game — the needs exist to give the day a shape and the staff a purpose, not to interrupt.

**Satisfaction routes each need to the household**, which is the whole point of having one:

| Need | Satisfied by |
| --- | --- |
| Hunger | A meal from the cook, or something from the kitchen yourself |
| Thirst | A drink from the butler, the bar, or a tap |
| Rest | The bed in your suite; dozing in a chair by a lit fire restores a little |
| Hygiene | A bath — drawn by the butler, or run yourself |
| Warmth | A lit hearth, a coat, being indoors in winter |

**Expression is diegetic first**, per pillar 3. Tired slows your gait and desaturates the screen at
the edges. Hungry is audible. Cold shows breath and a shiver. Unwashed draws a tactful remark from
the housekeeper. The numeric readout lives on the pocket watch's second face and in the study
ledger — never as a persistent HUD.

**Needs are optional.** A toggle in the ledger turns them off entirely, with a second setting for
decay rate. Some evenings the point is to walk the grounds, and a system that will not let you do
that has failed. Default: on, slow.

### 5.11 Radio

| Script | Path | Responsibility |
| --- | --- | --- |
| `Stations.lua` | `src/shared/` | Radio stations as data — name, frequency, playlist of audio asset IDs |
| `RadioService.lua` | `src/server/Services/` | Server-synced playback: everyone on a station hears the same point in the same track |
| `TunerController.lua` | `src/client/Controllers/` | Tuning, through the physical dial on each set |

Sets in the drawing room, the kitchen and the garage, plus the car radio — all tuned independently,
all server-synced per station. Stations are playlists of audio assets: Roblox's licensed libraries,
or the owner's own uploads.

The kitchen set is the detail worth building. The cook has it on while she works, hums along, and
turns it off when she leaves for the night. A radio playing in an empty kitchen is one of the
cheapest and most effective ways to make a house feel occupied.

## 6. Technical architecture

### 6.1 Tag-driven instances

No scripts parented to individual parts. Objects carry `CollectionService` tags
and a single service claims each tag:

| Tag | Claimed by |
| --- | --- |
| `EstateDoor` | `DoorService` |
| `EstateLight` | `LightingService` (lights out at night, `Room` attribute groups them) |
| `EstateSeat` | `SeatingService` |
| `EstateZone` | `AccessService` (zones); `AmbienceController` reads the zone a player is in |
| `VehiclePad` | `GarageService` |
| `TrapHouse` | `SkeetService` |
| `ShootingStand`, `RangePost` | `SkeetService` |
| `ShotgunTemplate` | `ShotgunService` |
| `EstateMap` | `EstateMapController` (client) |
| `EstateLedger` | `LedgerController` (client) |
| `EstateClay` (made at runtime) | `ClayController` |
| `NPCWaypoint` | `PathingService` |
| `SeasonalFoliage`, `SnowSurface` | `SeasonService` |
| `EstateHearth`, `EstateChimney` | `HearthService`; `HearthController` draws them (client) |
| `PostTable` | `PostService` |
| `EstateGramophone` | `GramophoneService`; `GramophoneController` plays and turns it (client) |
| `GuestBook` | `GuestBookService` |
| `EstateCompanion` | `CompanionService`; `CompanionController` draws and poses him (client) |
| `GalleryFrame` | `GuestBookService` names the sitter; `GuestBookController` draws the portrait (client) |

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
| Clay landing sweep | 20Hz, only while clays fly | Server |
| Clay flight | Every frame, only while clays exist | Client |
| Range abandon check | 1Hz | Server |
| Map marks | 4Hz, only within 18 studs of the map | Client |
| Weather blend | 1Hz; attributes written only when they change | Server |
| Rain roof check | 4Hz, while it rains | Client |
| Ambience bed choice | 2Hz | Client |
| Foot IK | Every frame, 6 nearest characters, 3 rays each | Client |
| Pocket watch hands | Every frame, only while raised | Client |
| Season check | Every 30 s; a re-dress (400 parts a frame) only when the season turns | Server |
| Hearth burn-out check | Every 2 s | Server |
| Hearth flicker | Every frame, lit fires within 90 studs; size and smoke at 4 Hz | Client |
| Gramophone | Record turns every frame, only while playing; end check 1 Hz | Client / Server |
| The dog | Server step 10 Hz, pathfinding at most every 1.5 s; client draws one model per frame | Server / Client |
| Lights out | Room check rides the 1 Hz schedule tick; one lamp per 0.12 s while a room switches | Server |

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

**Slice 8 — service**
`Catalogue`, `RequestService`, `CarryService`, `ServiceController`, then
`RapportService` and `TipService`. Build the butler's drink end to end before
adding a second staff member to the catalogue.
Outcome: ask the butler for a whisky and he brings you one.

**Slice 9 — needs**
`Needs`, `NeedsService`, `NeedsController`, the ledger toggle, and the
satisfaction routes wired into Slice 8's catalogue.
Outcome: the day has a shape, and the household is what gives it one.

**Slice 10 — radio**
`Stations`, `RadioService`, `TunerController`, and the kitchen set the cook
listens to while she works.
Outcome: a radio on somewhere in the house at all hours.

## 8. Constraints

All Lua is Lua 5.1-compatible Luau, validated by a real Lua 5.1 parser in
`scripts/check.py`. No compound assignment, no `continue`, no backtick
interpolation, no type annotations. Full rules in `CLAUDE.md`; checks fail
rather than warn.

Rojo manages only `ReplicatedStorage.Shared`, `ServerScriptService.Server` and
`StarterPlayer.StarterPlayerScripts.Client`. The manor and grounds live in the
published Studio place and are never touched by a sync; scripts are never
authored inside the place file.

### Platform constraints worth knowing before designing against them

- **Crowns are never purchasable with Robux and never wagered.** Roblox bans
  playable gambling, and a purchasable transferable currency invites problems
  that are not worth courting on a personal project.
- **Audio must be licensed.** Roblox's licensed publisher libraries, or the
  owner's own uploads. This applies to radio stations and the gramophone.
- **The map may only use assets the experience can load.** Free models carry other creators'
  private sounds and animations, which fail in a live game and show up as publish issues. The
  2026-12-03 cleanup cleared every reference that failed in play: four sounds (piano music, clock
  chime, flag in the wind, day ambience) and eight animations (the horse and armchair poses,
  whose scripts are empty Save Instance stubs). Each cleared reference keeps its old ID in an
  `UnlicensedSoundId` or `UnlicensedAnimationId` attribute, so it can be restored if access is
  granted. The Vulcan template's two broken add-on scripts (`Body.Motors`, a trunk motor for a
  trunk the model lacks, and `DriveSeat.Owner.Lockscript`, which can never find its value) are
  disabled. A-Chassis's mass-removal density is written as 0.0001, the value Roblox clamps 0 to,
  which silences about 70 warnings without changing the car.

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
