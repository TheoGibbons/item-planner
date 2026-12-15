"""Shows what the new preset numbers do to the addon's lists of best items.

    python compare.py                          the standard questions, for every preset
    python compare.py "legs 40 paladin prot"   your own: what follows "/ip top" in the game
    python compare.py --changed                only the questions whose first three items differ

Runs the addon outside the game (as Addon/tests/run.py does) against the real item database: once with
the presets the addon has now, once with the ones build.py makes from presets.toml and the raw data.
Prints the first three items of each, with their power. Changes nothing.

Needs the lupa package (requirements.txt).
"""

import argparse
import re
import sys
from pathlib import Path

import build

HERE = Path(__file__).resolve().parent
TESTS = HERE.parent / "Addon" / "tests"
# Asked for every preset; weapons are added by what the preset weighs.
SLOTS = ["chest 60", "legs 40", "finger 60", "neck 60"]
WEAPONS = {"dps_twohand": "twohand 60", "dps_onehand": "onehand 60", "dps_ranged": "ranged 60", "dps_melee": "twohand 60",
           "blockvalue": "shield 60"}


def spec_words():
    """{preset key: the words /ip top takes for it}, from the addon's own list: "druid cat", "hunter"."""
    text = (build.ADDON / "Core" / "Weights.lua").read_text(encoding="utf-8")
    lines = text[text.index("local BUILT_IN = {"):text.index("-- From the lines above")]
    out = {}
    for key, cls, rest in re.findall(r'\{ "(\w+)", "[A-Z]+", "(\w+)"((?:, "[^"]+")*) \}', lines):
        words = re.findall(r'"([^"]+)"', rest)
        out[key] = cls.lower() + (" " + words[1] if len(words) > 1 else "")
    return out


def main():
    parser = argparse.ArgumentParser(description="Compare the addon's best-item lists under its presets now and the new ones.")
    parser.add_argument("questions", nargs="*", help='what follows "/ip top", e.g. "legs 40 paladin prot"')
    parser.add_argument("--raw", action="append", type=Path, help="as for build.py")
    parser.add_argument("--recipe", type=Path, default=HERE / "presets.toml", help="as for build.py")
    parser.add_argument("--changed", action="store_true", help="only the questions whose first three items differ")
    args = parser.parse_args()

    presets, versions, _, _, _ = build.make_all(args.recipe, args.raw)
    new = {key: value[0] for key, value in presets.items()}
    questions = args.questions
    if not questions:
        for key, words in spec_words().items():
            slots = SLOTS + sorted({slot for stat, slot in WEAPONS.items() if stat in new[key]})
            questions += [f"{slot} {words}" for slot in slots]

    sys.path.insert(0, str(TESTS))
    try:
        import run as harness
    except ModuleNotFoundError as problem:
        raise build.Stop(f"{problem}. Install what requirements.txt lists: python -m pip install -r requirements.txt") from None
    data = harness.ROOT / "Addon" / "ItemPlanner_Data"
    if not (data / "Data").exists():
        raise build.Stop(f"{data} has no item database: build it first (DatabaseBuilder/README.md).")
    lua, ns, stubs = harness.game(data)
    slash = lua.globals().SlashCmdList.ITEMPLANNER
    table = ns.Weights.PRESETS
    now = {key: table[key] for key in new}

    def top(question):
        start = len(stubs.printed)
        slash("top " + question)
        lines = [re.sub(r"\|c\w{8}|\|r|\|H[^|]*\|h|\|h", "", stubs.printed[i]) for i in range(start + 1, len(stubs.printed) + 1)]
        items = [re.sub(r"^\s*\d+\. \[(.*?)\]\s+power ([\d.]+).*", r"\1 \2", line) for line in lines if re.match(r"\s*\d+\. \[", line)]
        return items or [lines[0] if lines else "(nothing printed)"]

    print("Simulator data: " + "; ".join(versions) + ".")
    differ = first = 0
    for question in questions:
        for key in new:
            table[key] = now[key]
        before = top(question)
        for key, weights in new.items():
            table[key] = lua.table_from(weights)
        after = top(question)
        names = [[re.sub(r" [\d.]+$", "", item) for item in items] for items in (before, after)]
        differ += names[0] != names[1]
        first += names[0][:1] != names[1][:1]
        if args.changed and names[0] == names[1]:
            continue
        print(f"\n/ip top {question}" + ("" if names[0] != names[1] else "   (same items, same order)"))
        print("   now: " + " | ".join(before))
        print("   new: " + " | ".join(after))
    print(f"\n{len(questions)} questions: the first three items differ in {differ}, the first item in {first}.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except build.Stop as problem:
        print(f"STOPPED: {problem}", file=sys.stderr)
        sys.exit(2)
