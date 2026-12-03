#!/usr/bin/env python3
"""
Velmont Estate checks. Run before every commit:

    python3 scripts/check.py

1. Parses every .lua file with a real Lua 5.1 parser (the project's syntax standard) -- this alone
   rejects Luau-only syntax such as `continue`, backtick strings, type annotations and `+=`, since
   none of that is valid Lua 5.1.
2. Scans src/ for patterns this project additionally bans (remote requires, loadstring, getfenv).
3. Runs StyLua, selene and a Rojo build when those tools are installed.

Needs: pip install lupa
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def lua_files(*folders):
    found = []
    for folder in folders:
        base = os.path.join(ROOT, folder)
        if not os.path.isdir(base):
            continue
        for dirpath, _, filenames in os.walk(base):
            for name in sorted(filenames):
                if name.endswith(".lua"):
                    found.append(os.path.join(dirpath, name))
    return sorted(found)


def check_syntax(lua):
    parse = lua.eval(
        "function(source, name) local fn, err = loadstring(source, name) "
        "if fn then return true, '' end return false, err end"
    )
    failures = []
    for path in lua_files("src", "studio"):
        with open(path, "r", encoding="utf-8") as handle:
            source = handle.read()
        ok, err = parse(source, "@" + os.path.relpath(path, ROOT))
        if not ok:
            failures.append(err)
    return failures


BANNED = [
    (r"require\s*\(\s*\d", "require by asset ID (remote code)"),
    (r"\bgetfenv\b|\bsetfenv\b", "getfenv/setfenv"),
    (r"\bloadstring\b", "loadstring"),
    (r"\+=|-=|\*=|/=|\.\.=", "compound assignment (Lua 5.1 has none)"),
]


def check_banned():
    failures = []
    for path in lua_files("src"):
        with open(path, "r", encoding="utf-8") as handle:
            for number, line in enumerate(handle, 1):
                code = line.split("--", 1)[0]
                for pattern, label in BANNED:
                    if re.search(pattern, code):
                        failures.append("%s:%d: %s" % (os.path.relpath(path, ROOT), number, label))
    return failures


def run_tool(label, command):
    if shutil.which(command[0]) is None:
        print("  skip  %s (%s not installed)" % (label, command[0]))
        return True
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    if result.returncode == 0:
        print("  ok    %s" % label)
        return True
    output = result.stdout + result.stderr
    if "Could not collect standard library" in output:
        # selene downloads Roblox's API list on first run; without internet it cannot lint.
        print("  skip  %s (no internet to download the Roblox API list)" % label)
        return True
    print("  FAIL  %s" % label)
    print(output.strip())
    return False


def main():
    try:
        from lupa import lua51
    except ImportError:
        print("lupa is not installed. Run: pip install lupa")
        return 1

    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    ok = True

    syntax_failures = check_syntax(lua)
    if syntax_failures:
        ok = False
        print("  FAIL  Lua 5.1 syntax")
        for failure in syntax_failures:
            print("        " + failure)
    else:
        print("  ok    Lua 5.1 syntax (%d files)" % len(lua_files("src", "studio")))

    banned = check_banned()
    if banned:
        ok = False
        print("  FAIL  banned patterns")
        for failure in banned:
            print("        " + failure)
    else:
        print("  ok    no banned patterns")

    ok = run_tool("StyLua formatting", ["stylua", "--check", "src"]) and ok
    ok = run_tool("selene lint", ["selene", "src"]) and ok

    with tempfile.TemporaryDirectory() as tmp:
        ok = run_tool(
            "Rojo build",
            ["rojo", "build", "default.project.json", "-o", os.path.join(tmp, "VelmontEstate.rbxlx")],
        ) and ok

    print("All checks passed." if ok else "Checks failed.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
