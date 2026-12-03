#!/usr/bin/env python3
"""Build Velmont Estate into a single .rbxlx place file.

Walks src/, validates every Lua file, and emits one XML place file that Roblox
Studio can open directly. No external dependencies.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
DEFAULT_OUT = os.path.join(ROOT, "out", "velmont-estate.rbxlx")

# Top-level folders in src/ map to these service paths in the place tree.
SERVICE_MAP = {
    "ReplicatedStorage": ["ReplicatedStorage"],
    "ReplicatedFirst": ["ReplicatedFirst"],
    "ServerScriptService": ["ServerScriptService"],
    "ServerStorage": ["ServerStorage"],
    "StarterGui": ["StarterGui"],
    "StarterPack": ["StarterPack"],
    "StarterPlayer": ["StarterPlayer"],
}

# Services that must exist in the place file even when src/ has nothing for them.
BASE_SERVICES = [
    "Workspace",
    "Lighting",
    "ReplicatedStorage",
    "ReplicatedFirst",
    "ServerScriptService",
    "ServerStorage",
    "StarterGui",
    "StarterPack",
    "StarterPlayer",
    "SoundService",
    "Players",
    "Teams",
]

# Patterns that are valid Luau but not Lua 5.1, so luac5.1 would reject them.
FORBIDDEN = [
    (re.compile(r"[^=~<>!+\-*/%.]\s(?:\+=|-=|\*=|/=|\.\.=)\s"), "compound assignment (write x = x + 1)"),
    (re.compile(r"(?<![\w.])continue(?![\w])"), "`continue` statement"),
    (re.compile(r"`"), "backtick string interpolation"),
    (re.compile(r"local\s+[A-Za-z_]\w*\s*:\s*[A-Za-z_{(]"), "type annotation on a local"),
    (re.compile(r"\)\s*:\s*[A-Za-z_{(][\w.<>|?{}\s,]*$", re.M), "function return type annotation"),
    (re.compile(r"(?<![\w.])goto(?![\w])"), "`goto`"),
]


def strip_comments_and_strings(text):
    """Blank out comments and string bodies so pattern checks don't false-positive."""
    out = []
    i = 0
    n = len(text)
    while i < n:
        two = text[i:i + 2]
        if two == "--":
            if text[i + 2:i + 4] == "[[":
                end = text.find("]]", i)
                end = n if end == -1 else end + 2
            else:
                end = text.find("\n", i)
                end = n if end == -1 else end
            out.append(re.sub(r"[^\n]", " ", text[i:end]))
            i = end
        elif text[i] in ("'", '"'):
            quote = text[i]
            j = i + 1
            while j < n and text[j] != quote:
                if text[j] == "\\":
                    j += 1
                if text[j:j + 1] == "\n":
                    break
                j += 1
            out.append(" " * (min(j, n - 1) - i + 1))
            i = min(j, n - 1) + 1
        elif two == "[[":
            end = text.find("]]", i)
            end = n if end == -1 else end + 2
            out.append(re.sub(r"[^\n]", " ", text[i:end]))
            i = end
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def check_style(path, source):
    """Return a list of human-readable rule violations."""
    problems = []
    scrubbed = strip_comments_and_strings(source)
    for pattern, label in FORBIDDEN:
        match = pattern.search(scrubbed)
        if match:
            line = scrubbed.count("\n", 0, match.start()) + 1
            problems.append("%s:%d: %s" % (path, line, label))
    return problems


def check_syntax(path, source, luac):
    """Compile with luac5.1 if available. Returns a list of errors."""
    if not luac:
        return []
    handle, tmp = tempfile.mkstemp(suffix=".lua")
    try:
        with os.fdopen(handle, "w", encoding="utf-8") as fh:
            fh.write(source)
        result = subprocess.run(
            [luac, "-p", tmp],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        if result.returncode != 0:
            message = result.stdout.strip().replace(tmp, path)
            return ["%s: %s" % (path, message)]
    finally:
        os.unlink(tmp)
    return []


def classify(filename):
    """Map a filename to (instance_name, class_name) or None if not a script."""
    if not filename.endswith(".lua"):
        return None
    stem = filename[:-4]
    if stem.endswith(".server"):
        return stem[:-7], "Script"
    if stem.endswith(".client"):
        return stem[:-7], "LocalScript"
    return stem, "ModuleScript"


class Node:
    """One instance in the place tree."""

    def __init__(self, name, class_name, properties=None):
        self.name = name
        self.class_name = class_name
        self.properties = properties or {}
        self.children = []

    def child(self, name, class_name="Folder"):
        for existing in self.children:
            if existing.name == name and existing.class_name == class_name:
                return existing
        node = Node(name, class_name)
        self.children.append(node)
        return node


def escape(text):
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def color_uint(r, g, b):
    return (255 << 24) | (r << 16) | (g << 8) | b


def render_properties(node, indent):
    pad = " " * indent
    lines = ['%s<string name="Name">%s</string>' % (pad, escape(node.name))]
    for key, value in node.properties.items():
        kind, payload = value
        if kind == "source":
            lines.append(
                '%s<ProtectedString name="%s"><![CDATA[\n%s\n]]></ProtectedString>'
                % (pad, key, payload)
            )
        elif kind == "bool":
            lines.append('%s<bool name="%s">%s</bool>' % (pad, key, "true" if payload else "false"))
        elif kind == "float":
            lines.append('%s<float name="%s">%s</float>' % (pad, key, payload))
        elif kind == "int":
            lines.append('%s<int name="%s">%d</int>' % (pad, key, payload))
        elif kind == "token":
            lines.append('%s<token name="%s">%d</token>' % (pad, key, payload))
        elif kind == "string":
            lines.append('%s<string name="%s">%s</string>' % (pad, key, escape(payload)))
        elif kind == "color3":
            r, g, b = payload
            lines.append('%s<Color3 name="%s">' % (pad, key))
            lines.append('%s  <R>%s</R><G>%s</G><B>%s</B>' % (pad, r, g, b))
            lines.append('%s</Color3>' % pad)
        elif kind == "color3uint8":
            lines.append(
                '%s<Color3uint8 name="%s">%d</Color3uint8>' % (pad, key, color_uint(*payload))
            )
        elif kind == "vector3":
            x, y, z = payload
            lines.append('%s<Vector3 name="%s">' % (pad, key))
            lines.append('%s  <X>%s</X><Y>%s</Y><Z>%s</Z>' % (pad, x, y, z))
            lines.append('%s</Vector3>' % pad)
        elif kind == "cframe":
            x, y, z = payload
            lines.append('%s<CoordinateFrame name="%s">' % (pad, key))
            lines.append('%s  <X>%s</X><Y>%s</Y><Z>%s</Z>' % (pad, x, y, z))
            lines.append('%s  <R00>1</R00><R01>0</R01><R02>0</R02>' % pad)
            lines.append('%s  <R10>0</R10><R11>1</R11><R12>0</R12>' % pad)
            lines.append('%s  <R20>0</R20><R21>0</R21><R22>1</R22>' % pad)
            lines.append('%s</CoordinateFrame>' % pad)
        else:
            raise ValueError("unknown property kind: %s" % kind)
    return lines


def render(node, counter, indent=2):
    pad = " " * indent
    referent = "RBX%d" % counter[0]
    counter[0] += 1
    lines = ['%s<Item class="%s" referent="%s">' % (pad, node.class_name, referent)]
    lines.append('%s  <Properties>' % pad)
    lines.extend(render_properties(node, indent + 4))
    lines.append('%s  </Properties>' % pad)
    for child in node.children:
        lines.extend(render(child, counter, indent + 2))
    lines.append('%s</Item>' % pad)
    return lines


def bootstrap_scene(workspace, lighting):
    """A minimal, on-theme starting place: charcoal baseplate, spawn, evening light."""
    baseplate = Node("Baseplate", "Part", {
        "CFrame": ("cframe", (0, -0.5, 0)),
        "size": ("vector3", (512, 1, 512)),
        "Anchored": ("bool", True),
        "Locked": ("bool", True),
        "Color3uint8": ("color3uint8", (40, 42, 46)),
        "Material": ("token", 816),
        "TopSurface": ("token", 0),
        "BottomSurface": ("token", 0),
    })
    workspace.children.append(baseplate)

    spawn = Node("EstateSpawn", "SpawnLocation", {
        "CFrame": ("cframe", (0, 0.6, 0)),
        "size": ("vector3", (12, 1, 12)),
        "Anchored": ("bool", True),
        "Locked": ("bool", True),
        "Color3uint8": ("color3uint8", (198, 170, 118)),
        "Material": ("token", 784),
        "TopSurface": ("token", 0),
        "BottomSurface": ("token", 0),
        "Enabled": ("bool", True),
    })
    workspace.children.append(spawn)

    lighting.properties.update({
        "Ambient": ("color3", (0.09, 0.09, 0.1)),
        "OutdoorAmbient": ("color3", (0.16, 0.16, 0.18)),
        "Brightness": ("float", 2),
        "ClockTime": ("float", 18.5),
        "GeographicLatitude": ("float", 45),
        "GlobalShadows": ("bool", True),
        "FogEnd": ("float", 900),
        "FogStart": ("float", 120),
        "FogColor": ("color3uint8", (34, 36, 40)),
    })


def build_tree(problems, luac):
    root = Node("__root", "__root")
    services = {}
    for name in BASE_SERVICES:
        node = Node(name, name)
        services[name] = node
        root.children.append(node)

    bootstrap_scene(services["Workspace"], services["Lighting"])

    if not os.path.isdir(SRC):
        problems.append("src/ does not exist")
        return root, 0

    script_count = 0
    for top in sorted(os.listdir(SRC)):
        top_path = os.path.join(SRC, top)
        if not os.path.isdir(top_path):
            continue
        if top not in SERVICE_MAP:
            problems.append("src/%s: not a recognised service folder" % top)
            continue
        service = services[SERVICE_MAP[top][0]]

        for dirpath, dirnames, filenames in os.walk(top_path):
            dirnames.sort()
            relative = os.path.relpath(dirpath, top_path)
            parent = service
            if relative != ".":
                for part in relative.split(os.sep):
                    # StarterPlayerScripts and friends are real classes, not Folders.
                    class_name = part if part in (
                        "StarterPlayerScripts",
                        "StarterCharacterScripts",
                    ) else "Folder"
                    parent = parent.child(part, class_name)

            for filename in sorted(filenames):
                info = classify(filename)
                if info is None:
                    continue
                instance_name, class_name = info
                path = os.path.join(dirpath, filename)
                display = os.path.relpath(path, ROOT)
                with open(path, "r", encoding="utf-8") as fh:
                    source = fh.read()
                problems.extend(check_style(display, source))
                problems.extend(check_syntax(display, source, luac))
                node = Node(instance_name, class_name, {
                    "Source": ("source", source.rstrip("\n")),
                    "Disabled": ("bool", False),
                })
                parent.children.append(node)
                script_count += 1

    return root, script_count


def main():
    parser = argparse.ArgumentParser(description="Build the Velmont Estate place file.")
    parser.add_argument("--out", default=DEFAULT_OUT, help="output .rbxlx path")
    parser.add_argument("--check-only", action="store_true", help="validate without writing")
    args = parser.parse_args()

    luac = shutil.which("luac5.1") or shutil.which("luac")
    if not luac:
        print("warning: luac5.1 not found — syntax validation skipped", file=sys.stderr)

    problems = []
    root, script_count = build_tree(problems, luac)

    if problems:
        print("build failed — %d problem(s):" % len(problems), file=sys.stderr)
        for problem in problems:
            print("  " + problem, file=sys.stderr)
        return 1

    print("validated %d script(s)" % script_count)
    if args.check_only:
        return 0

    counter = [0]
    body = []
    for service in root.children:
        body.extend(render(service, counter))

    xml = "\n".join([
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime"'
        ' xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
        ' xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        "\n".join(body),
        "</roblox>",
        "",
    ])

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as fh:
        fh.write(xml)

    size = os.path.getsize(args.out)
    print("wrote %s (%.1f KB)" % (os.path.relpath(args.out, ROOT), size / 1024.0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
