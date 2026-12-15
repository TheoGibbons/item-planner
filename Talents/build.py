"""Turns the WoWSims Forever simulator's talent trees into the addon's talent data.

    py Talents/build.py            check raw/ and say what would be written
    py Talents/build.py --write    write Addon/ItemPlanner/Core/TalentData.lua
    py Talents/build.py --fetch    download the trees again from the simulator's repository into raw/ first
                                   (--fetch=<branch, tag or commit> for one other than the newest)

Needs Python 3.11 or newer and nothing else. The trees are ui/sim/talents/trees/<class>.json in
https://github.com/wowsims/forever (MIT licence, kept in raw/LICENSE). README.md says more.
"""

import json
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / "raw"
OUT = HERE.parent / "Addon" / "ItemPlanner" / "Core" / "TalentData.lua"
REPO = "wowsims/forever"
# The addon's class tokens, in the order the file is written.
CLASSES = ["DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR"]
MAX_ROWS, MAX_COLUMNS, MAX_RANKS = 7, 4, 5


def download(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "talent-data-build"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def fetch(ref: str) -> None:
    """Downloads the nine trees and the licence at one commit, and notes which commit."""
    commit = json.loads(download(f"https://api.github.com/repos/{REPO}/commits/{ref}"))
    sha, date = commit["sha"], commit["commit"]["committer"]["date"]
    base = f"https://raw.githubusercontent.com/{REPO}/{sha}/"
    files = {f"{c.lower()}.json": download(f"{base}ui/sim/talents/trees/{c.lower()}.json") for c in CLASSES}
    files["LICENSE"] = download(base + "LICENSE")
    for name, body in files.items():
        if name.endswith(".json"):
            json.loads(body)  # refuse a page that is not the file
    RAW.mkdir(exist_ok=True)
    for name, body in files.items():
        (RAW / name).write_bytes(body)
    (RAW / "SOURCE.txt").write_text(
        f"https://github.com/{REPO}\ncommit {sha}\ndate {date}\n", encoding="utf-8", newline="\n")
    print(f"fetched {len(files) - 1} trees at {sha[:7]} ({date[:10]})")


def source() -> str:
    lines = dict(line.split(" ", 1) for line in (RAW / "SOURCE.txt").read_text(encoding="utf-8").splitlines()[1:])
    return f"commit {lines['commit'][:7]} of {lines['date'][:10]}"


def read_class(token: str) -> list[dict]:
    """A class's three trees, checked: [{name, talents: [{name, row, column, ranks, spell, definition, needs}]}]."""
    trees = json.loads((RAW / f"{token.lower()}.json").read_text(encoding="utf-8"))
    if len(trees) != 3:
        raise SystemExit(f"{token}: {len(trees)} trees, not 3")
    out, spells = [], set()
    for tree in trees:
        talents, places = [], {}
        for t in tree["talents"]:
            row, column = t["location"]["rowIdx"] + 1, t["location"]["colIdx"] + 1
            where = f"{token} {tree['name']} {t['fancyName']}"
            if not (1 <= row <= MAX_ROWS and 1 <= column <= MAX_COLUMNS):
                raise SystemExit(f"{where}: row {row}, column {column} is outside the {MAX_ROWS} by {MAX_COLUMNS} tree")
            if not 1 <= t["maxPoints"] <= MAX_RANKS:
                raise SystemExit(f"{where}: {t['maxPoints']} ranks")
            if (row, column) in places:
                raise SystemExit(f"{where}: two talents in one place")
            if talents and (row, column) < (talents[-1]["row"], talents[-1]["column"]):
                raise SystemExit(f"{where}: the talents are not row by row, left to right")
            if t["spellId"] in spells:
                raise SystemExit(f"{where}: spell {t['spellId']} is on two talents of the class")
            spells.add(t["spellId"])
            places[(row, column)] = len(talents) + 1
            talents.append({
                "name": t["fancyName"], "row": row, "column": column, "ranks": t["maxPoints"],
                "spell": t["spellId"], "definition": t.get("definitionId", 0), "needs": t.get("prereqLocation"),
            })
        for t in talents:
            if t["needs"]:
                place = (t["needs"]["rowIdx"] + 1, t["needs"]["colIdx"] + 1)
                if place not in places:
                    raise SystemExit(f"{token} {tree['name']} {t['name']}: it needs a talent that is not there")
                t["needs"] = places[place]
        out.append({"name": tree["name"], "talents": talents})
    return out


def quote(text: str) -> str:
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def lua(data: dict[str, list[dict]]) -> str:
    lines = [
        "-- The talent trees of every class. Written by Talents/build.py from the WoWSims Forever simulator's trees",
        f"-- (https://github.com/wowsims/forever, MIT licence), {source()}. Do not edit by hand:",
        "-- run the script again (Talents/README.md).",
        "--",
        "-- A talent: name, row, column, ranks, its spell, the game's talent definition and, when it needs another",
        "-- talent at full rank first, that talent's place in the same tree's list.",
        "",
        "local _, ns = ...",
        "",
        "ns.TalentData = {",
    ]
    for token in CLASSES:
        lines.append(f"    {token} = {{")
        for tree in data[token]:
            lines.append(f"        {{ name = {quote(tree['name'])}, talents = {{")
            for t in tree["talents"]:
                fields = [quote(t["name"]), t["row"], t["column"], t["ranks"], t["spell"], t["definition"]]
                if t["needs"]:
                    fields.append(t["needs"])
                lines.append("            { " + ", ".join(str(f) for f in fields) + " },")
            lines.append("        } },")
        lines.append("    },")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main() -> int:
    args = sys.argv[1:]
    for arg in args:
        if arg == "--fetch" or arg.startswith("--fetch="):
            fetch(arg.partition("=")[2] or "HEAD")
        elif arg != "--write":
            raise SystemExit(__doc__)
    data = {token: read_class(token) for token in CLASSES}
    for token in CLASSES:
        print(f"{token:8}", " | ".join(
            f"{tree['name']} {len(tree['talents'])} talents, {sum(t['ranks'] for t in tree['talents'])} points"
            for tree in data[token]))
    text = lua(data)
    changed = not OUT.exists() or OUT.read_text(encoding="utf-8") != text
    if "--write" in args:
        OUT.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {OUT.relative_to(HERE.parent)} ({source()})" + ("" if changed else ", unchanged"))
    else:
        print("the data file " + ("would change" if changed else "is up to date") + "; --write writes it")
    return 0


if __name__ == "__main__":
    sys.exit(main())
