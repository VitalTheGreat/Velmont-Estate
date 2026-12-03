# Velmont Estate — project rules

A private country estate on Roblox, built for the owner's own enjoyment. Mature audience, no
childish elements. Owner: Phillip (VitalTheGreat).

The design lives in `docs/design.md` — zones, services, staff roster, the four locked-in decisions
(R15 rig, constraint-based vehicles, private-by-default access, 2048-stud grounds) and the build
slices. Read it before adding a system, and update it when a decision changes.

## Rules that must never break

- **The server is the only authority.** Clients send requests through `Net.call`; handlers validate
  every argument (rank, distance, cost) before acting. Never trust a client-sent value.
- **One clock.** `TimeService` (once built) is the only source of estate time. Lighting, staff
  schedules and the pocket watch all read from it.
- **Map connections go through CollectionService tags**, listed in `src/shared/Tags.lua`. Never look
  up map parts by name or position in code, and never script a part directly — one service claims
  each tag.
- **No remote code.** Never `require` an asset ID, never `loadstring`, never `getfenv`/`setfenv`.
  `scripts/check.py` fails on these.

## Code standards

- **Lua 5.1-compatible Luau.** No `+=` or other compound assignment, no `continue`, no backtick
  strings, no type annotations, no `//`, no bitwise operators, no `goto`. `scripts/check.py` parses
  every file with a real Lua 5.1 interpreter and fails on any of these.
- Format with StyLua (tabs, 120 columns, `Lua51` syntax target). Lint with selene.
- One module per file, returning a single table. A service or controller exposes `start()` and
  nothing else; `init.server.lua` / `init.client.lua` require and start everything under
  `Services/` / `Controllers/` automatically — dropping a new module in that folder is enough.
- No service requires another service directly; shared state goes through `src/shared` data
  modules (`EstateData`, `Tags`, `Config`).
- PascalCase for modules and instances, camelCase for locals.
- Comments explain why, not what.

## Layout

```
default.project.json   Rojo project. Manages only the three code folders below; the manor and
                       grounds stay in the published Studio place (ignoreUnknownInstances keeps
                       Rojo away from everything else -- a sync never touches your geometry).
rokit.toml             Pinned tool versions (rojo, selene, stylua). Run `rokit install` after clone.
src/shared/            ReplicatedStorage.Shared -- EstateData, Tags, Config, Net (request router)
src/server/             ServerScriptService.Server -- init.server.lua boots Services/
src/client/             StarterPlayer.StarterPlayerScripts.Client -- init.client.lua boots Controllers/
studio/                 One-off Luau scripts run in Studio (map cleanup, marker placement)
scripts/check.py        Syntax, banned patterns, StyLua, selene, Rojo build
docs/design.md          The system map -- read before adding a system
```

## Workflow

1. Make the change.
2. Run `python3 scripts/check.py`. Fix everything it reports before going further.
3. With `rojo serve` running and the Rojo Studio plugin connected, test in Studio. Repeat until
   clean.
4. Commit with a message that says what changed and why. Never commit built place files
   (`.rbxl`/`.rbxlx`) — Rojo generates those, Git should not track them.

Ask before changing anything under "Rules that must never break", and before any change that could
affect saved player data.
