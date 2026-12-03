# Velmont Estate — project rules

A private estate place for Roblox. Mature audience, no childish elements.

## Hard constraints on all Lua

Code must be **Lua 5.1-compatible Luau**. The build validates with `luac5.1 -p`,
so the following are forbidden and will fail CI:

- compound assignment: `+=`, `-=`, `*=`, `/=`, `..=` — write `x = x + 1`
- `continue` — restructure with `if`/`else`
- backtick string interpolation — use `..` or `string.format`
- type annotations: `local x: number`, `function f(a: string): number`
- `//` integer division, bitwise operators, goto

Use `while true do ... task.wait() end` loops, `task.spawn`/`task.wait` over
`spawn`/`wait`, and `:GetService()` for every service reference.

## Design

`docs/design.md` is the authoritative system map — zones, services, staff
roster, build slices, and the four locked-in decisions (R15 rig,
constraint-based vehicles, private-by-default access, 2048-stud grounds).
Read it before adding a system, and update it when a decision changes.

Non-negotiables from it: server authority on every state change, one clock
(`TimeService`), tag-driven instances via `CollectionService` with one service
per tag, and no scripts parented to individual parts.

## Structure

- `src/<Service>/...` mirrors the Roblox instance tree; folders become `Folder`s
- `Name.server.lua` → `Script`, `Name.client.lua` → `LocalScript`, `Name.lua` → `ModuleScript`
- Shared config and modules go in `src/ReplicatedStorage/Modules/`
- Never hand-edit `out/*.rbxlx` — it is generated

## Build

`python3 tools/build.py` produces a single `out/velmont-estate.rbxlx`.
Run it after any script change; it must exit 0 before committing.

## Aesthetic

Charcoal and champagne-gold palette. Sophisticated, restrained, grounded.
No neon, no cartoon proportions, no meme assets.

## Conventions

- Tabs for indentation in Lua, 4 spaces in Python
- PascalCase for instances and modules, camelCase for locals
- One module per file, returning a single table
- Keep server authority: never trust a client-sent value without validation
