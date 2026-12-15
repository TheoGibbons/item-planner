"""Tests for the ItemPlanner addon, run outside the game with a real Lua 5.1.

Needs Python 3 and the lupa package (it bundles Lua 5.1):  py -m pip install lupa
Run from anywhere:  py Addon/tests/run.py

1. Compiles every Lua file of the addon, the data addon (if built) and the harvest addon.
2. Builds a small database from DatabaseBuilder/tests/fixtures/ItemPlannerHarvest.lua into a
   temporary folder (php build.php build --from=... --out=...), so the real data is not touched.
3. Loads the addon's Core files with that data and runs core_test.lua.
4. Runs /ip top with the game's functions replaced by stand-ins (ui_stubs.lua) and checks what it prints.
5. Opens the windows with the same stand-ins and drives them (ui_test.lua).
6. Does the same for gear lists, in a fresh game of their own (lists_test.lua).
7. Exports and imports gear lists, in another fresh game (share_test.lua).
8. Drives the options page, in another fresh game (options_test.lua).
9. Checks talent plans and drives the talents window, in another fresh game (talents_test.lua).
10. Runs the harvest addon against a pretend game server (harvest_sim.lua).
Exit code 0 when everything passes.
"""

import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import lupa.lua51 as lupa

ROOT = Path(__file__).resolve().parents[2]
ADDON = ROOT / "Addon" / "ItemPlanner"
BUILDER = ROOT / "DatabaseBuilder"

failures = []
passes = 0


def toc_files(toc: Path) -> list[Path]:
    out = []
    for line in toc.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            out.append(toc.parent / line.replace("\\", "/"))
    return out


def new_lua():
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    return lua


def compile_all() -> None:
    global passes
    lua = new_lua()
    compile_file = lua.eval("function(p) local f, err = loadfile(p) return err end")
    folders = [ADDON, ROOT / "Addon" / "ItemPlanner_Data", BUILDER / "HarvestAddon"]
    count = 0
    for folder in folders:
        if not folder.exists():
            continue
        for path in sorted(folder.rglob("*.lua")):
            err = compile_file(str(path).replace("\\", "/"))
            count += 1
            if err is not None:
                failures.append(f"compile {path.relative_to(ROOT)}: {err}")
            else:
                passes += 1
    print(f"compiled {count} Lua files")


def build_sample(out: Path) -> Path:
    cmd = ["php", str(BUILDER / "build.php"), "build",
           "--from=" + str(BUILDER / "tests" / "fixtures" / "ItemPlannerHarvest.lua"), "--out=" + str(out)]
    run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8")
    if run.returncode != 0:
        print(run.stdout)
        print(run.stderr)
        raise SystemExit("building the sample database failed")
    return out / "ItemPlanner_Data"


def load_addon(lua, data_dir: Path, core_only: bool):
    """Loads the data and the addon's files into lua; returns the namespace table."""
    for path in toc_files(data_dir / "ItemPlanner_Data.toc"):
        lua.execute(f'assert(loadfile([[{path.as_posix()}]]))("ItemPlanner_Data", {{}})')
    ns = lua.table()
    pure = {"Constants.lua", "Format.lua", "Stats.lua", "Score.lua", "Classes.lua", "PresetData.lua", "Weights.lua", "Pawn.lua", "Search.lua",
            "Equipped.lua"}
    loader = lua.eval('function(p, ns) assert(loadfile(p))("ItemPlanner", ns) end')
    for path in toc_files(ADDON / "ItemPlanner.toc"):
        if core_only and path.name not in pure:
            continue
        loader(path.as_posix(), ns)
    return ns


DEEP_EQUAL = """
local function eq(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not eq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function show(v, depth)
    depth = depth or 0
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    if depth > 3 then return "{...}" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k], depth + 1) end
    return "{" .. table.concat(parts, ", ") .. "}"
end
return function(report)
    return function(name, actual, expected)
        if eq(actual, expected) then report(name, nil) else
            report(name, "expected " .. show(expected) .. ", got " .. show(actual))
        end
    end
end
"""


def make_check(lua):
    def report(name, problem):
        global passes
        if problem is None:
            passes += 1
        else:
            failures.append(f"{name}: {problem}")
    return lua.execute(DEEP_EQUAL)(report)


def core_tests(data_dir: Path) -> None:
    lua = new_lua()
    ns = load_addon(lua, data_dir, core_only=True)
    data = lua.globals().ItemPlannerData
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "core_test.lua").as_posix()}]]))')
    test(ns, data, make_check(lua))


def game(data_dir: Path):
    """A Lua runtime with the game's stand-ins, the sample data and the whole addon loaded and started."""
    lua = new_lua()
    stubs = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "ui_stubs.lua").as_posix()}]]))')()
    ns = load_addon(lua, data_dir, core_only=False)
    stubs.fire("ADDON_LOADED", "ItemPlanner")
    return lua, ns, stubs


def command_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    printed = stubs.printed
    check = make_check(lua)
    slash = lua.globals().SlashCmdList.ITEMPLANNER
    check("saved variables made", lua.globals().ItemPlannerDB.version, 1)

    def run(msg):
        start = len(printed)
        slash(msg)
        return [re.sub(r"\|c\w{8}|\|r|\|H[^|]*\|h|\|h", "", printed[i]) for i in range(start + 1, len(printed) + 1)]

    out = run("top wrist")
    check("top wrist: header", bool(out) and "best wrist for a level 19 Warrior (Alliance), DPS weights: 1 items fit" in out[0], True)
    check("top wrist: first row", len(out) > 1 and out[1].strip().startswith("1. [Wrangler's Wristbands of the "), True)
    check("top wrist: row tags", len(out) > 1 and "lvl 18 | BoE | World drop" in out[1], True)
    out = run("top bracers 17")
    check("alias and level", bool(out) and "0 items fit" in out[0] and any("1 by level" in line for line in out), True)
    out = run("top 2h 60 mage")
    check("a class word is the class, with its preset", bool(out) and "level 60 Mage" in out[0] and ", Mage weights" in out[0], True)
    out = run("top wrist 19 rogue")
    check("a class with one preset", bool(out) and "level 19 Rogue" in out[0] and ", Rogue weights" in out[0], True)
    out = run("top chest 60 druid bear")
    check("a spec word picks that preset of the class", bool(out) and "level 60 Druid" in out[0] and ", Feral Bear weights" in out[0], True)
    out = run("top chest 60 resto shaman")
    check("spec and class in either order", bool(out) and "level 60 Shaman" in out[0] and ", Restoration weights" in out[0], True)
    out = run("top wrist prot")
    check("a spec word alone is for the character's class", bool(out) and "level 19 Warrior" in out[0] and ", Protection weights" in out[0], True)
    out = run("top wrist 19 druid prot")
    check("a spec the class does not have", len(out) == 1 and out[0],
          'ItemPlanner: a Druid has no "prot" preset. Its presets: balance, cat, bear, restoration.')
    out = run("top wrist 19 mage caster")
    check("a spec word for a class with one preset", len(out) == 1 and out[0], 'ItemPlanner: a Mage has one preset, so leave out "caster".')
    out = run("top head 60 horde")
    check("faction word", bool(out) and "(Horde)" in out[0] and "Lionheart Helm" in "".join(out) and "*effect not scored" in "".join(out), True)
    out = run("top nonsense")
    check("unknown word", bool(out) and "I don't know" in out[0], True)
    out = run("info")
    check("info", bool(out) and re.search(r"database for game build 1\.60\.1\.\d+, made", out[0]) is not None and "5 items" in out[0], True)
    check("info: no build warning when the builds match", any("out of date" in line for line in out), False)
    check("info memory: kept after cleanup, and while loading", bool(out) and "2.0 MB kept (3.0 MB while loading)" in out[0], True)
    out = run("help")
    check("help", bool(out) and "commands:" in out[0], True)
    check("help lists the window", any("open or close the window" in line for line in out), True)
    ns.Profile.SetWeight("int", 5)
    out = run("top wrist")
    check("top uses the window's weights", bool(out) and ", DPS, changed weights" in out[0], True)
    out = run("top wrist tank")
    check("a spec word still wins", bool(out) and ", Protection weights" in out[0], True)


def ui_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "ui_test.lua").as_posix()}]]))')
    test(ns, stubs, make_check(lua))


def lists_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "lists_test.lua").as_posix()}]]))')
    test(ns, stubs, make_check(lua))


def share_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "share_test.lua").as_posix()}]]))')
    test(ns, stubs, make_check(lua))


def options_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "options_test.lua").as_posix()}]]))')
    test(ns, stubs, make_check(lua))


def talents_tests(data_dir: Path) -> None:
    lua, ns, stubs = game(data_dir)
    test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "talents_test.lua").as_posix()}]]))')
    test(ns, stubs, make_check(lua))


def minimap_tests(data_dir: Path) -> None:
    for mode in ("library", "broken", "half"):
        lua, ns, stubs = game(data_dir)
        test = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "minimap_test.lua").as_posix()}]]))')
        test(ns, stubs, make_check(lua), mode)


def harvest_tests() -> None:
    lua = new_lua()
    sim = lua.eval(f'assert(loadfile([[{(Path(__file__).parent / "harvest_sim.lua").as_posix()}]]))')
    addon = BUILDER / "HarvestAddon" / "ItemPlannerHarvest" / "ItemPlannerHarvest.lua"
    sim(addon.as_posix(), make_check(lua))


def main() -> int:
    compile_all()
    harvest_tests()
    tmp = Path(tempfile.mkdtemp(prefix="itemplanner-lua-"))
    try:
        data_dir = build_sample(tmp)
        core_tests(data_dir)
        command_tests(data_dir)
        ui_tests(data_dir)
        lists_tests(data_dir)
        share_tests(data_dir)
        options_tests(data_dir)
        talents_tests(data_dir)
        minimap_tests(data_dir)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    for f in failures:
        print("FAIL " + f)
    print(f"{passes} passed, {len(failures)} failed")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
