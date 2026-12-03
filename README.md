# Velmont Estate

A private country estate on Roblox. See `docs/design.md` for the full design.

## Setup (one time, on the computer that runs Roblox Studio)

1. Install [Git](https://git-scm.com), [Roblox Studio](https://create.roblox.com), [Rokit](https://github.com/rojo-rbx/rokit) and [Claude Code](https://claude.com/claude-code).
2. Clone the repo and install the pinned tools:
   ```
   git clone https://github.com/VitalTheGreat/Velmont-Estate.git
   cd Velmont-Estate
   rokit install
   rojo plugin install
   ```
3. Create (or open) the **Velmont Estate** place in Studio — it holds the manor and grounds; this
   repo holds only the code.
4. In Game Settings → Security, turn on **Enable Studio Access to API Services** (needed for saving
   player data later).
5. Start live sync, in the repo folder:
   ```
   rojo serve
   ```
   Then open the Rojo plugin in Studio and click **Connect**. Rojo only manages
   `ReplicatedStorage.Shared`, `ServerScriptService.Server` and
   `StarterPlayer.StarterPlayerScripts.Client` — the manor, grounds and every other instance you
   build in Studio are never touched.
6. Run `claude` in the repo folder.

## Checks

```
pip install lupa
python3 scripts/check.py
```

Parses every script as real Lua 5.1 (so Luau-only syntax like `continue`, backticks, `+=`, and type
annotations are rejected), scans for banned patterns, and runs StyLua, selene and a Rojo build when
those tools are installed.

## Layout

See `CLAUDE.md` for the full project layout and rules.
