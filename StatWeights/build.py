"""Turns the collected simulator weights into ItemPlanner's built-in presets.

    python build.py                    read raw/<newest version>, write report.md
    python build.py --raw raw/v1.0.38  a named folder; give several to average them
    python build.py --write            also write Addon/ItemPlanner/Core/PresetData.lua

presets.toml says, for each preset, which simulator builds feed it and the numbers the simulator
has none for. Nothing is guessed: a build the recipe does not name, or a simulated stat this
script does not know, stops it with a message. See README.md.

How a preset's numbers are made:

1. Each weight is divided by the build's own number from its plain simulation, which gives the
   share of the measure one point adds. A share smaller than its own 90% range counts as nothing.
2. A damage preset uses the damage shares. A tank preset adds three, each counted as presets.toml
   says: threat, damage taken, and the worst burst. The burst is first scaled so that armor counts
   the same there as under damage taken.
3. Each build's shares are divided by its anchor stat's share, so the anchor is 1.
4. The builds of a preset are averaged, stat by stat. Two kinds of stat are not plain averages:
   a weapon's damage is averaged over the builds that hold that kind of weapon, and damage of one
   spell school counts as it does for the build that uses the school most.
5. The recipe's hand-set numbers and copies fill in what the simulator has no number for.
"""

import argparse
import csv
import math
import re
import sys
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ADDON = HERE.parent / "Addon" / "ItemPlanner"
LUA_OUT = ADDON / "Core" / "PresetData.lua"
DATA = HERE.parent / "Addon" / "ItemPlanner_Data" / "Data"

# The simulator's stat names and ItemPlanner's. Ratings are per rating point on both sides.
# "Attack power" on an item is attack power for melee and for ranged in the simulator's item list,
# so ItemPlanner's ap is worth both.
STATS = {
    "StatStrength": ["str"], "StatAgility": ["agi"], "StatStamina": ["sta"], "StatIntellect": ["int"],
    "StatSpirit": ["spi"], "StatHealingPower": ["heal"], "StatSpellDamage": ["spelldmg"],
    "StatSpellPiercing": ["spellpen"], "StatAttackPower": ["ap"], "StatRangedAttackPower": ["rap", "ap"],
    "StatFeralAttackPower": ["feral_ap"], "StatHitRating": ["hit"], "StatCritRating": ["crit"],
    "StatHasteRating": ["haste"], "StatArmorPenetration": ["armorpen"], "StatExpertiseRating": ["expertise"],
    "StatDefenseRating": ["def"], "StatBlockRating": ["block"], "StatBlockValue": ["blockvalue"],
    "StatDodgeRating": ["dodge"], "StatParryRating": ["parry"], "StatArmor": ["armor"],
    "StatBonusArmor": ["armor_bonus"], "StatHealth": ["health"], "StatMana": ["mana"], "StatMP5": ["mp5"],
    "StatHP5": ["hp5"], "StatPhysicalDamage": ["weapondmg"], "StatArcaneResistance": ["res_arcane"],
    "StatFireResistance": ["res_fire"], "StatFrostResistance": ["res_frost"],
    "StatNatureResistance": ["res_nature"], "StatShadowResistance": ["res_shadow"],
}
# Damage of one spell school, set against damage of every school (step 4 above).
SCHOOLS = {
    "StatArcaneDamage": "sd_arcane", "StatFireDamage": "sd_fire", "StatFrostDamage": "sd_frost",
    "StatHolyDamage": "sd_holy", "StatNatureDamage": "sd_nature", "StatShadowDamage": "sd_shadow",
}
# Left out on purpose:
# - armor before the character's multipliers: an item's armor is StatArmor;
# - weapon skill, which the simulator weighs per hand and an item gives per kind of weapon;
# - crit and hit of one kind, per percent (see ignored below): no item has them, and the recipes copy
#   crit and hit.
IGNORED = {"StatArmorNoMods", "PseudoStatMainHandWeaponSkill", "PseudoStatOffHandWeaponSkill",
           "PseudoStatFeralCombatSkill"}


def ignored(stat):
    return stat in IGNORED or (stat.startswith("PseudoStat") and stat.endswith("Percent")) \
        or stat.startswith("PseudoStatSchoolHitPercent")

# A weapon's damage per second goes to the kind of weapon the build holds, which its gear tells:
# a two-hander, a pair of weapons, or one weapon with a shield or held item.
WEAPONS = {
    "PseudoStatMainHandDps": {"pair": ["dps_mainhand", "dps_onehand"], "single": ["dps_mainhand", "dps_onehand"],
                              "twohand": ["dps_twohand"]},
    "PseudoStatOffHandDps": {"pair": ["dps_offhand"]},
    "PseudoStatRangedDps": {"pair": ["dps_ranged"], "single": ["dps_ranged"], "twohand": ["dps_ranged"],
                            "none": ["dps_ranged"]},
}
HOLDS = {"pair", "twohand", "single", "none"}
TWO_HAND, ONE_HAND, MAIN_HAND, OFF_HAND = 17, 13, 21, 22  # The game's inventory types.

SIGN = {"DPS": 1, "TPS": 1, "DTPS": -1, "TMI": -1}
BASE = {"DPS": "base_dps", "TPS": "base_tps", "DTPS": "base_dtps", "TMI": "base_tmi", "HPS": "base_hps"}
# presets.toml's names for a tank's three measures.
TANK = {"threat": "TPS", "damage_taken": "DTPS", "burst": "TMI"}
ROLES = ("damage", "tank")


class Stop(Exception):
    pass


def read_raw(folders):
    """{(class, spec, build): {"run": row, "weights": {(stat, metric): (weight, 90% range)}}}, averaged over the folders."""
    seen = {}
    versions = []
    for folder in folders:
        runs_path, weights_path = folder / "runs.csv", folder / "weights.csv"
        if not runs_path.exists() or not weights_path.exists():
            raise Stop(f"{folder} has no runs.csv and weights.csv. Run collect.py first.")
        with open(runs_path, newline="", encoding="utf-8") as f:
            for run in csv.DictReader(f):
                if run["status"] != "ok":
                    continue
                key = (run["class"], run["spec"], run["build"])
                seen.setdefault(key, {"runs": [], "weights": {}})["runs"].append(run)
                label = f"{run['sim_version']} (commit {run['sim_commit'][:7]}), collected {run['collected_utc'][:10]}"
                if label not in versions:
                    versions.append(label)
        with open(weights_path, newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                key = (row["class"], row["spec"], row["build"])
                if key in seen:
                    seen[key]["weights"].setdefault((row["stat"], row["metric"]), []).append(
                        (float(row["weight"]), float(row["weight_stdev"]), max(int(row["samples"]), 1)))
    out = {}
    for key, data in seen.items():
        runs = data["runs"]
        run = dict(runs[0])
        for column in BASE.values():
            run[column] = sum(float(r[column] or 0) for r in runs) / len(runs)
        weights = {}
        for stat_metric, samples in data["weights"].items():
            mean = sum(w for w, _, _ in samples) / len(samples)
            # Each run's 90% range is 1.645 * stdev / sqrt(n); independent runs combine in quadrature.
            spread = math.sqrt(sum((1.645 * sd / math.sqrt(n)) ** 2 for _, sd, n in samples)) / len(samples)
            weights[stat_metric] = (mean, spread)
        out[key] = {"run": run, "weights": weights}
    return out, versions


def weapon_types():
    """{item ID: inventory type} for every weapon, shield and held item in ItemPlanner's database."""
    out = {}
    for name in ("twohand", "onehand", "mainhand", "offhand", "shield", "holdable", "ranged"):
        path = DATA / f"Items_{name}.lua"
        if not path.exists():
            raise Stop(f"{path} is missing: build the item database first (DatabaseBuilder/README.md).")
        for match in re.finditer(r'^I\[(\d+)\]=\{"(?:[^"\\]|\\.)*",\d+,\d+,\d+,\d+,(\d+),', path.read_text(encoding="utf-8"), re.M):
            out[int(match.group(1))] = int(match.group(2))
    return out


def holds(key, build, run, types):
    """What a build has in its hands, from the gear collect.py saved: twohand, pair, single or none."""
    gear = dict(part.split(":") for part in (run.get("gear") or "").split())
    if not gear:
        raise Stop(f"{key}: runs.csv has no gear for build {build!r}. Collect it again with the current collect.py, "
                   f"or say what it holds under [preset.{key}.holds] in presets.toml.")
    main, off = int(gear.get("MainHand", 0)), int(gear.get("OffHand", 0))
    for item in (main, off):
        if item and item not in types:
            raise Stop(f"{key}: build {build!r} holds item {item}, which ItemPlanner's database does not have. Say what "
                       f"the build holds under [preset.{key}.holds] in presets.toml ({', '.join(sorted(HOLDS))}).")
    if not main:
        return "none"
    if types[main] == TWO_HAND:
        return "twohand"
    return "pair" if off and types[off] in (ONE_HAND, OFF_HAND, MAIN_HAND) else "single"


def shares(build, counts):
    """{simulator stat: (share in % of the build's output per point, its 90% range)} for one build.

    counts is {metric: how much it counts}. A metric's share smaller than its own range adds nothing."""
    out = {}
    for (stat, metric), (weight, spread) in build["weights"].items():
        base = build["run"][BASE[metric]] if metric in BASE else 0
        if not counts.get(metric) or not base:
            continue
        value, rng = 100 * SIGN[metric] * weight / base, 100 * spread / base
        total, spread_sum = out.get(stat, (0.0, 0.0))
        out[stat] = (total + (counts[metric] * value if abs(value) > rng else 0), spread_sum + (counts[metric] * rng) ** 2)
    return {stat: (total, math.sqrt(spread_sum)) for stat, (total, spread_sum) in out.items()}


def burst_scale(recipes, raw):
    """How much of the worst-burst measure's share to count, worked out over every tank build.

    The measure moves about three times as much as the damage behind it. Armor takes the same share
    off every hit, so its share of the burst should equal its share of the damage taken: this is the
    factor that makes the two equal."""
    taken = burst = 0.0
    for key, recipe in recipes.items():
        if recipe.get("role") != "tank":
            continue
        cls, spec = recipe["sim"].split("/")
        for name in recipe.get("builds", []):
            build = raw.get((cls, spec, name))
            if build:
                taken += shares(build, {"DTPS": 1}).get("StatArmor", (0, 0))[0]
                burst += shares(build, {"TMI": 1}).get("StatArmor", (0, 0))[0]
    if taken <= 0 or burst <= 0:
        raise Stop("The tank builds give armor no damage-taken or worst-burst weight, so the burst cannot be scaled.")
    return taken / burst


def one_build(key, name, build, recipe, counts, held):
    """One build's numbers with its anchor at 1: ({ItemPlanner stat: (value, range)}, {school stat: part of spelldmg})."""
    table, simulated = {}, shares(build, counts)
    for stat, (value, rng) in simulated.items():
        if ignored(stat) or stat in SCHOOLS:
            continue
        if stat in STATS:
            targets = STATS[stat]
        elif stat in WEAPONS:
            targets = WEAPONS[stat].get(held, [])
            if stat == "PseudoStatMainHandDps" and recipe.get("mainhand"):
                targets = recipe["mainhand"]  # A druid's form, where any weapon counts alike.
        else:
            raise Stop(f"{key}: the simulator weighed a stat build.py does not know: {stat}. Add it to STATS or IGNORED.")
        for target in targets:
            old = table.get(target, (0.0, 0.0))
            table[target] = (old[0] + value, math.hypot(old[1], rng))
    unit = table.get(recipe["anchor"], (0,))[0]
    if unit <= 0:
        raise Stop(f"{key}: build {name!r} gives the anchor stat {recipe['anchor']!r} no positive weight.")
    spell = simulated.get("StatSpellDamage", (0,))[0]
    schools = {SCHOOLS[stat]: value / spell for stat, (value, _) in simulated.items() if stat in SCHOOLS and spell > 0}
    return {stat: (value / unit, rng / unit) for stat, (value, rng) in table.items()}, schools


def weapon_holders(stat, used, recipe):
    """The builds whose weapon the ItemPlanner stat is about: every build for a stat that is not a weapon's."""
    if not stat.startswith("dps_"):
        return list(used)
    if stat in recipe.get("mainhand", []):
        return list(used)
    kinds = {kind for by_kind in WEAPONS.values() for kind, targets in by_kind.items() if stat in targets}
    return [name for name, held in used.items() if held in kinds]


def make_preset(key, recipe, raw, types, shared, tank):
    """Returns (weights, rows for the report, notes, the names of the builds used)."""
    hand, copies = {}, {}
    for name in recipe.get("use", []):
        if name not in shared:
            raise Stop(f"{key}: use names {name!r}, and presets.toml has no [shared.{name}].")
        hand.update(shared[name].get("hand", {}))
        copies.update(shared[name].get("copy", {}))
    hand.update(recipe.get("hand", {}))
    copies.update(recipe.get("copy", {}))
    notes, result, rows, used = [], {}, [], {}
    if recipe.get("sim"):
        cls, spec = recipe["sim"].split("/")
        role = recipe.get("role")
        if role not in ROLES:
            raise Stop(f"{key}: role is {role!r}; it must be one of {list(ROLES)}.")
        collected = {b: d for (c, s, b), d in raw.items() if (c, s) == (cls, spec)}
        if not collected:
            raise Stop(f"{key}: the raw data has no builds for {recipe['sim']}. Run collect.py for it.")
        named, skipped = recipe.get("builds", []), recipe.get("skip", [])
        missing = [b for b in collected if b not in named and b not in skipped]
        if missing:
            raise Stop(f"{key}: {recipe['sim']} has builds the recipe does not name: {missing}.\n"
                       f"Add each to builds (to use it) or to skip (to leave it out) under [preset.{key}] in presets.toml.")
        gone = [b for b in [*named, *skipped] if b not in collected]
        if gone:
            raise Stop(f"{key}: the recipe names builds the raw data does not have: {gone}. "
                       "Remove them from presets.toml, or collect them.")
        if not named:
            raise Stop(f"{key}: the recipe uses no builds.")
        said = recipe.get("holds", {})
        bad = {b: h for b, h in said.items() if h not in HOLDS or b not in named}
        if bad:
            raise Stop(f"{key}: [preset.{key}.holds] has an unknown build or value: {bad}. Values: {sorted(HOLDS)}.")
        used = {b: said.get(b) or holds(key, b, collected[b]["run"], types) for b in named}
        counts = {"DPS": 1} if role == "damage" else {TANK[name]: value for name, value in tank["counts"].items()}
        if role == "tank":
            counts["TMI"] *= tank["scale"]
            notes.append("Counted: " + ", ".join(f"{name.replace('_', ' ')} {value:g}" for name, value in tank["counts"].items())
                         + f"; the burst first scaled by {tank['scale']:.2f}.")

        tables, schools = {}, {}
        for name, held in used.items():
            tables[name], schools[name] = one_build(key, name, collected[name], recipe, counts, held)
        merged = {}
        if any(stat.startswith("dps_") for table in tables.values() for stat in table):
            notes.insert(0, "In hand: " + "; ".join(f"{b}: {h}" for b, h in used.items()) + ".")
        for stat in sorted({stat for table in tables.values() for stat in table}):
            holders = weapon_holders(stat, used, recipe)
            if not holders:
                continue
            values = [tables[name].get(stat, (0.0, 0.0)) for name in holders]
            per_build = [tables[name][stat][0] if name in holders and stat in tables[name] else None for name in used]
            where = "sim" if len(holders) == len(used) else f"sim, the {len(holders)} of {len(used)} builds holding one"
            merged[stat] = (sum(v for v, _ in values) / len(values), math.sqrt(sum(r * r for _, r in values)) / len(values),
                            where, per_build)
        spell = merged.get("spelldmg", (0,))[0]
        for stat in sorted({stat for parts in schools.values() for stat in parts}):
            best = max(parts.get(stat, 0) for parts in schools.values())
            if spell > 0:
                per_build = [parts[stat] * spell if stat in parts else None for parts in schools.values()]
                merged[stat] = (best * spell, None, "sim, the build that uses it most" if len(used) > 1 else "sim", per_build)
        for stat, (value, rng, where, per_build) in merged.items():
            if stat in hand:
                notes.append(f"{stat}: the recipe's {hand[stat]:g} replaces the simulated {value:.2f}.")
            elif tidy(value) > 0:
                result[stat] = value
                rows.append((stat, value, rng, where, per_build))
            else:
                rows.append((stat, 0, rng, "sim: nothing" if value >= 0 else "sim: negative, left out", per_build))
    for stat, value in hand.items():
        result[stat] = float(value)
        rows.append((stat, float(value), None, "hand", None))
    for stat, rule in copies.items():
        source, times = (rule, 1) if isinstance(rule, str) else (rule["from"], rule.get("times", 1))
        if stat in result:
            raise Stop(f"{key}: copy.{stat} would overwrite a number that is already there.")
        if source not in result:
            continue  # Nothing to copy: the simulator gave the source stat no weight for this preset.
        result[stat] = result[source] * times
        rows = [r for r in rows if r[0] != stat]
        rows.append((stat, result[stat], None, f"= {source}" + (f" x {times:g}" if times != 1 else ""), None))
    # "Damage and healing" on an item counts under both, so sp must be their sum (Weights.lua).
    result["sp"] = result.get("spelldmg", 0) + result.get("heal", 0)
    result = {stat: tidy(value) for stat, value in result.items() if tidy(value)}
    return result, rows, notes, list(used)


def tidy(value):
    """Two significant figures and at most three decimals, which is what the weights window shows; nothing under 0.005."""
    if abs(value) < 0.00499:
        return 0
    return round(float(f"{value:.2g}"), 3)


# ---------------------------------------------------------------------------------------------

def current_presets():
    """The presets as the addon has them now, read from PresetData.lua or Weights.lua, for the report."""
    for path in (LUA_OUT, ADDON / "Core" / "Weights.lua"):
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        found = {}
        for match in re.finditer(r"^    (\w+) = \{\n(.*?)^    \},", text, re.S | re.M):
            pairs = re.findall(r"(\w+) = (-?[\d.]+)", match.group(2))
            if pairs:
                found[match.group(1)] = {k: float(v) for k, v in pairs}
        if found:
            return found
    return {}


def addon_lists():
    """From Weights.lua: ItemPlanner's stats in its own order, and the built-in presets' keys and names in menu order."""
    text = (ADDON / "Core" / "Weights.lua").read_text(encoding="utf-8")
    groups = text[text.index("Weights.GROUPS = {"):text.index("Weights.STAT_LABELS")]
    order = re.findall(r'"(\w+)"', "".join(re.findall(r"stats = \{(.*?)\}", groups, re.S)))
    built_in = text[text.index("local BUILT_IN = {"):text.index("-- From the lines above")]
    names = {}
    for key, cls, spec in re.findall(r'\{ "(\w+)", "[A-Z]+", "(\w+)"(?:, "([^"]+)")?', built_in):
        names[key] = f"{cls}: {spec}" if spec else cls
    return order + ["sp"], names


def write_report(path, presets, versions, order, before, names, tank):
    lines = ["# Preset numbers: before and after", "",
             "Written by `build.py` from `presets.toml`. Simulator data: " + "; ".join(versions) + ".", "",
             "The simulated numbers describe a level 60 character in pre-raid gear fighting a raid boss, and each",
             "is the worth of the next point: hit, for one, counts for little where the build's gear already has",
             "all the hit it can use.", "",
             "- **now**: the preset in the addon today.",
             "- **new**: what `build.py` makes of the simulator's weights and `presets.toml`.",
             "- **±**: the 90% range of a simulated number.",
             "- **from**: `sim` simulated, `hand` set by hand in `presets.toml`, `= x` copied from another stat.",
             "- **each build**: the simulated number of each build, in the order named above the table; `-` where a",
             "  build has none.", "",
             f"Tanks: threat counts {tank['counts']['threat']:g}, damage taken {tank['counts']['damage_taken']:g} and the worst "
             f"burst {tank['counts']['burst']:g}, the burst first scaled by {tank['scale']:.2f} (the factor that makes armor "
             "count the same there as under damage taken, over every tank build).", ""]
    for key, (weights, rows, notes, used, recipe) in presets.items():
        lines += [f"## {names[key]} (`{key}`)", ""]
        if recipe.get("sim"):
            lines += [f"Simulated as `{recipe['sim']}`. Builds: {', '.join(used)}. Anchor: `{recipe['anchor']}` = 1.", ""]
            if recipe.get("skip"):
                lines += [f"Left out: {', '.join(recipe['skip'])}.", ""]
        else:
            lines += ["Not simulated: every number is set by hand.", ""]
        if recipe.get("note"):
            lines += [" ".join(recipe["note"].split()), ""]
        lines += [f"- {n}" for n in notes] + ([""] if notes else [])
        several = len(used) > 1
        lines += ["| Stat | now | new | ± | from |" + (" each build |" if several else ""),
                  "|---|---|---|---|---|" + ("---|" if several else "")]
        old = before.get(key, {})
        by_stat = {r[0]: r for r in rows}
        for stat in sorted(set(old) | set(weights) | set(by_stat), key=lambda s: order.index(s) if s in order else 999):
            row = by_stat.get(stat)
            new = weights.get(stat)
            source = row[3] if row else ("= spelldmg + heal" if stat == "sp" else "")
            if new is None and stat in old and not row:
                source = "gone: not simulated, not in the recipe"
            rng = f"{row[2]:.2f}" if row and row[2] is not None else ""
            each = ""
            if several:
                each = " " + (" / ".join("-" if v is None else f"{v:.2f}" for v in row[4]) if row and row[4] else "") + " |"
            lines.append(f"| {stat} | {fmt(old.get(stat))} | {fmt(new)} | {rng} | {source} |{each}")
        lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")


def fmt(value):
    return "" if value is None else f"{value:g}"


def write_lua(path, presets, versions, order):
    lines = ["-- The built-in presets' numbers. Generated by StatWeights/build.py: do not edit this file.",
             "-- To change a number, edit StatWeights/presets.toml and run build.py --write (StatWeights/README.md).",
             "--",
             "-- Simulated numbers come from WoWSims Forever (https://github.com/wowsims/forever, MIT licence),",
             "-- " + "; ".join(versions) + ".",
             "-- They describe a level 60 character in pre-raid gear fighting a raid boss.",
             "",
             "local _, ns = ...",
             "",
             "ns.PresetData = {"]
    for key, (weights, _, _, _, recipe) in presets.items():
        for comment in wrap(recipe.get("note", ""), 100):
            lines.append("    -- " + comment)
        lines.append(f"    {key} = {{")
        pairs = [f"{stat} = {weights[stat]:g}" for stat in sorted(weights, key=lambda s: order.index(s) if s in order else 999)]
        line = "       "
        for pair in pairs:
            if len(line) + len(pair) + 2 > 116:
                lines.append(line.rstrip())
                line = "       "
            line += " " + pair + ","
        lines.append(line.rstrip())
        lines.append("    },")
    lines += ["}", ""]
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")


def wrap(text, width):
    out, line = [], ""
    for word in text.split():
        if line and len(line) + len(word) + 1 > width:
            out.append(line)
            line = word
        else:
            line = (line + " " + word).strip()
    return out + ([line] if line else [])


def newest_raw():
    folders = sorted((p for p in (HERE / "raw").glob("*") if (p / "runs.csv").exists()), key=lambda p: p.stat().st_mtime)
    if not folders:
        raise Stop("No collected data in raw/. Run collect.py first.")
    return folders[-1]


def check_names(key, recipe, shared, order):
    """Stops on a stat name ItemPlanner does not have, wherever the recipe can name one."""
    blocks = [recipe] + [shared[name] for name in recipe.get("use", []) if name in shared]
    named = [stat for block in blocks for table in ("hand", "copy") for stat in block.get(table, {})]
    named += [rule if isinstance(rule, str) else rule["from"] for block in blocks for rule in block.get("copy", {}).values()]
    named += recipe.get("mainhand", []) + ([recipe["anchor"]] if recipe.get("anchor") else [])
    unknown = sorted(set(named) - set(order))
    if unknown:
        raise Stop(f"{key}: presets.toml names stats ItemPlanner does not have: {unknown}.")


def make_all(recipe_path, raw_folders, only=()):
    """Every preset from a recipe file and raw folders: (presets, the data's versions, the tank settings, stat order, names)."""
    recipe_file = tomllib.loads(recipe_path.read_text(encoding="utf-8"))
    recipes, shared = recipe_file.get("preset", {}), recipe_file.get("shared", {})
    counts = recipe_file.get("tank", {})
    if set(counts) != set(TANK) or not all(isinstance(v, (int, float)) and v >= 0 for v in counts.values()):
        raise Stop(f"presets.toml needs a [tank] table with a number for each of {sorted(TANK)}.")
    order, names = addon_lists()
    if set(recipes) != set(names):
        raise Stop(f"presets.toml and the addon's presets differ. Only in presets.toml: {sorted(set(recipes) - set(names))}; "
                   f"only in the addon (Core/Weights.lua): {sorted(set(names) - set(recipes))}.")
    raw, versions = read_raw(raw_folders or [newest_raw()])
    types = weapon_types()
    tank = {"counts": counts, "scale": burst_scale(recipes, raw)}
    presets = {}
    for key in names:
        if only and key not in only:
            continue
        check_names(key, recipes[key], shared, order)
        weights, rows, notes, used = make_preset(key, recipes[key], raw, types, shared, tank)
        unknown = sorted(set(weights) - set(order))
        if unknown:
            raise Stop(f"{key}: ItemPlanner has no stats named {unknown}.")
        presets[key] = (weights, rows, notes, used, recipes[key])
    claimed = {recipe["sim"] for recipe in recipes.values() if recipe.get("sim")}
    unclaimed = sorted({f"{c}/{s}" for c, s, _ in raw} - claimed)
    if unclaimed:
        raise Stop(f"The raw data has spec pages no preset uses: {unclaimed}. Add a preset for each to presets.toml.")
    return presets, versions, tank, order, names


def main():
    parser = argparse.ArgumentParser(description="Turn the collected simulator weights into ItemPlanner's presets.")
    parser.add_argument("--raw", action="append", type=Path, help="a folder with runs.csv and weights.csv; several are averaged")
    parser.add_argument("--recipe", type=Path, default=HERE / "presets.toml", help="the recipe file (default presets.toml)")
    parser.add_argument("--report", type=Path, default=HERE / "report.md", help="where to write the report (default report.md)")
    parser.add_argument("--only", action="append", default=[], metavar="PRESET", help="only this preset, e.g. paladin_prot")
    parser.add_argument("--write", action="store_true", help=f"also write {LUA_OUT.relative_to(HERE.parent)}")
    args = parser.parse_args()

    presets, versions, tank, order, names = make_all(args.recipe, args.raw, args.only)
    write_report(args.report, presets, versions, order, current_presets(), names, tank)
    print(f"Wrote {args.report.name}: {len(presets)} presets.")
    if args.write:
        if args.only:
            raise Stop("--write needs every preset: leave out --only.")
        write_lua(LUA_OUT, presets, versions, order)
        print(f"Wrote {LUA_OUT}.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Stop as problem:
        print(f"STOPPED: {problem}", file=sys.stderr)
        sys.exit(2)
