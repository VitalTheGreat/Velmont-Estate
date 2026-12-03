# Velmont Estate

Private estate place for Roblox. Scripts live in `src/`, the place file is built by
`tools/build.py` into `out/velmont-estate.rbxlx`.

## Build

```bash
python3 tools/build.py
```

Output: `out/velmont-estate.rbxlx` — open it directly in Roblox Studio.

Options:

```bash
python3 tools/build.py --check-only   # validate scripts, don't emit a place
python3 tools/build.py --out PATH     # custom output path
```

## Layout

```
src/
  ReplicatedStorage/      -> ReplicatedStorage
  ServerScriptService/    -> ServerScriptService
  StarterPlayer/
    StarterPlayerScripts/ -> StarterPlayer.StarterPlayerScripts
```

Folders under those map 1:1 to Roblox `Folder` instances. File suffix decides class:

| File                | Instance    |
| ------------------- | ----------- |
| `Name.server.lua`   | Script      |
| `Name.client.lua`   | LocalScript |
| `Name.lua`          | ModuleScript|

## Rules enforced by the build

Scripts must be Lua 5.1-compatible Luau. The build fails on:

- compound assignment (`+=`, `-=`, `*=`, `/=`, `..=`)
- `continue`
- backtick string interpolation
- type annotations (`local x: number`, `-> ReturnType`)
- `luac5.1 -p` syntax errors (skipped with a warning if `luac5.1` isn't installed)

## One-time Studio setup

The generated place sets lighting colours and time of day, but not the lighting
engine. In Studio set `Lighting.Technology` to **Future** once, then save your own
copy if you want it persisted.
