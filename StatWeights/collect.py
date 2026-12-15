"""Collects stat weights from a running WoWSims Forever simulator.

For every spec page and every build ("Preset Configurations" chip) it does what a person would:
open the page, click the build, open Stat Weights, click Calculate, and wait. The numbers are
read from the simulator's own answer, at full precision, and written to CSV files:

    raw/<sim version>/weights.csv   one row per build, stat and metric
    raw/<sim version>/runs.csv      one row per build: when, how long, which simulator, and the
                                    build's plain simulation result (damage, threat, damage taken)

It saves after every build and skips builds already saved, so it can be stopped and restarted.
See README.md for the whole procedure.

    python collect.py                       every spec and build not yet saved
    python collect.py --list                show the specs and builds, calculate nothing
    python collect.py --only paladin/protection
    python collect.py --redo                calculate again, replacing saved rows
"""

import argparse
import csv
import datetime
import hashlib
import json
import re
import struct
import sys
import time
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROTO_URL = "https://raw.githubusercontent.com/wowsims/forever/{commit}/proto/{name}"
PROTO_FILES = ("api.proto", "common.proto")

WEIGHT_COLUMNS = ["class", "spec", "build", "stat", "metric", "weight", "weight_stdev", "samples"]
RUN_COLUMNS = ["class", "spec", "build", "status", "collected_utc", "seconds", "sim_version", "sim_commit",
               "ep_reference", "hps_reference", "target_ep_ci", "fixed_iterations", "player_sha1",
               "base_dps", "base_tps", "base_dtps", "base_tmi", "base_hps", "base_death", "base_oom_seconds",
               "base_iterations", "base_seconds", "gear"]

# A plain simulation's numbers for the player, saved as runs.csv's base_ columns. They turn a
# weight into a share: a stat that adds 2 threat a second matters more at 400 than at 2000.
BASELINE = [("dps", "base_dps"), ("threat", "base_tps"), ("dtps", "base_dtps"), ("tmi", "base_tmi"), ("hps", "base_hps")]

# The simulator's result fields, in the order the metrics are written.
METRICS = [("dps", "DPS"), ("tps", "TPS"), ("dtps", "DTPS"), ("tmi", "TMI"), ("p_death", "Death"), ("hps", "HPS")]


class Stop(Exception):
    """A problem the person running this has to look at. The message says what and where."""


# ---------------------------------------------------------------------------------------------
# The simulator's message definitions: field numbers and stat names, read from its .proto files.

def parse_proto(text):
    """Returns (messages, enums): {message: {field: number}} and {enum: {number: name}}."""
    messages, enums, stack = {}, {}, []
    for raw in text.splitlines():
        line = raw.split("//")[0].strip()
        if not line:
            continue
        opened = re.match(r"(message|enum|oneof)\s+(\w+)\s*\{", line)
        if opened:
            kind, name = opened.groups()
            if kind == "oneof":  # Its fields belong to the message around it.
                stack.append(stack[-1] if stack else None)
            else:
                stack.append((kind, name))
                (messages if kind == "message" else enums).setdefault(name, {})
            if line.endswith("}"):
                stack.pop()
            continue
        if line.startswith("}"):
            if stack:
                stack.pop()
            continue
        if not stack or stack[-1] is None:
            continue
        kind, name = stack[-1]
        if kind == "enum":
            m = re.match(r"(\w+)\s*=\s*(-?\d+)", line)
            if m:
                enums[name][int(m.group(2))] = m.group(1)
        else:
            m = re.match(r"(?:repeated\s+|optional\s+)?[\w.<>, ]+?\s+(\w+)\s*=\s*(\d+)", line)
            if m and not line.startswith(("reserved", "option")):
                messages[name][m.group(1)] = int(m.group(2))
    return messages, enums


class Definitions:
    def __init__(self, texts):
        self.messages, self.enums = {}, {}
        for text in texts:
            messages, enums = parse_proto(text)
            self.messages.update(messages)
            self.enums.update(enums)

    def field(self, message, name):
        try:
            return self.messages[message][name]
        except KeyError:
            raise Stop(f"The simulator's definitions have no field {message}.{name}. "
                       "Its message layout changed: collect.py needs updating.") from None

    def enum(self, name):
        if name not in self.enums:
            raise Stop(f"The simulator's definitions have no list named {name}. collect.py needs updating.")
        return self.enums[name]


def load_definitions(commit, cache_dir):
    folder = cache_dir / commit
    folder.mkdir(parents=True, exist_ok=True)
    texts = []
    for name in PROTO_FILES:
        path = folder / name
        if not path.exists():
            url = PROTO_URL.format(commit=commit, name=name)
            try:
                with urllib.request.urlopen(url, timeout=30) as response:
                    path.write_bytes(response.read())
            except Exception as error:
                raise Stop(f"Could not download {url} ({error}).\n"
                           f"Save that file as {path} by hand and run this again.") from None
        texts.append(path.read_text(encoding="utf-8"))
    return Definitions(texts)


# ---------------------------------------------------------------------------------------------
# Reading the simulator's answers (protobuf wire format).

def _varint(buf, i):
    value = shift = 0
    while True:
        byte = buf[i]
        i += 1
        value |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return value, i
        shift += 7


def wire_fields(buf):
    """Yields (field number, wire type, value) for one message."""
    i = 0
    while i < len(buf):
        key, i = _varint(buf, i)
        number, kind = key >> 3, key & 7
        if kind == 0:
            value, i = _varint(buf, i)
        elif kind == 1:
            value, i = buf[i:i + 8], i + 8
        elif kind == 2:
            size, i = _varint(buf, i)
            value, i = buf[i:i + size], i + size
        elif kind == 5:
            value, i = buf[i:i + 4], i + 4
        else:
            raise ValueError(f"unknown wire type {kind}")
        yield number, kind, value


def subs(buf, number):
    """Every value of a field holding messages."""
    return [value for n, kind, value in wire_fields(buf) if n == number and kind == 2]


def sub(buf, number):
    """The last value of a field holding a message, or None."""
    found = subs(buf, number)
    return found[-1] if found else None


def doubles(buf, number):
    out = []
    for n, kind, value in wire_fields(buf):
        if n != number:
            continue
        if kind == 2:
            out.extend(struct.unpack(f"<{len(value) // 8}d", value))
        elif kind == 1:
            out.append(struct.unpack("<d", value)[0])
    return out


def scalar(buf, number, as_double=False):
    for n, kind, value in wire_fields(buf):
        if n == number:
            if kind == 1:
                return struct.unpack("<d", value)[0]
            return float(value) if as_double else value
    return 0


def strings_in(buf, depth=0):
    """Readable text anywhere in a message, for showing an error the simulator returned."""
    out = []
    try:
        for _, kind, value in wire_fields(buf):
            if kind != 2 or not value:
                continue
            try:
                text = bytes(value).decode("utf-8")
                if text.isprintable() and len(text) > 3:
                    out.append(text)
                    continue
            except UnicodeDecodeError:
                pass
            if depth < 3:
                out.extend(strings_in(value, depth + 1))
    except (ValueError, IndexError):
        pass
    return out


def unit_stats(defs, buf):
    """{stat name: value} for one UnitStats message; names are the simulator's own."""
    if buf is None:
        return {}
    out = {}
    for field, enum in (("stats", "Stat"), ("pseudo_stats", "PseudoStat")):
        names = defs.enum(enum)
        for index, value in enumerate(doubles(buf, defs.field("UnitStats", field))):
            out[names.get(index, f"{enum}{index}")] = value
    return out


def decode_result(defs, result):
    """Rows for weights.csv (without the class, spec and build) from a StatWeightsResult."""
    samples = unit_stats(defs, sub(result, defs.field("StatWeightsResult", "sample_counts")))
    # How far the simulator moved each stat it tried. A stat it tried and found to change nothing, such
    # as hit at its cap, has a step and no samples: it is saved with a weight of 0, so that "adds
    # nothing" can be told from "not weighed".
    steps = unit_stats(defs, sub(result, defs.field("StatWeightsResult", "step_above")))
    tables = {}
    for field, label in METRICS:
        values = sub(result, defs.field("StatWeightsResult", field))
        if values is None:
            continue
        # The answer's own EP values are left out: the page works EP out again from the weights
        # (weight / the reference stat's weight), and so can anyone reading the CSV.
        tables[label] = {part: unit_stats(defs, sub(values, defs.field("StatWeightValues", part)))
                         for part in ("weights", "weights_stdev")}
    rows = []
    for label, parts in tables.items():
        if not any(parts["weights"].values()):
            continue  # A metric this spec does not have, such as healing for a warrior.
        for stat, weight in parts["weights"].items():
            if steps:
                weighed = steps.get(stat, 0) != 0
            elif samples:
                weighed = samples.get(stat, 0) > 0
            else:
                weighed = any(t["weights"].get(stat) for t in tables.values())
            if not weighed:
                continue
            rows.append({
                "stat": stat, "metric": label,
                "weight": fmt(weight), "weight_stdev": fmt(parts["weights_stdev"].get(stat, 0)),
                "samples": int(samples.get(stat, 0)),
            })
    return rows


def decode_baseline(defs, result):
    """The base_ columns of runs.csv from a plain simulation's RaidSimResult."""
    error = sub(result, defs.field("RaidSimResult", "error"))
    if error is not None:
        raise Stop("The plain simulation answered with an error: " + (" | ".join(strings_in(error)) or "(no text)"))
    raid = sub(result, defs.field("RaidSimResult", "raid_metrics"))
    parties = subs(raid, defs.field("RaidMetrics", "parties")) if raid else []
    players = subs(parties[0], defs.field("PartyMetrics", "players")) if parties else []
    if not players:
        raise Stop("The plain simulation's answer held no player.")
    player = players[0]
    average = defs.field("DistributionMetrics", "avg")
    out = {}
    for field, column in BASELINE:
        metric = sub(player, defs.field("UnitMetrics", field))
        out[column] = fmt(scalar(metric, average, as_double=True)) if metric else "0"
    out["base_death"] = fmt(scalar(player, defs.field("UnitMetrics", "chance_of_death"), as_double=True))
    out["base_oom_seconds"] = fmt(scalar(player, defs.field("UnitMetrics", "seconds_oom_avg"), as_double=True))
    out["base_iterations"] = int(scalar(result, defs.field("RaidSimResult", "iterations_done")))
    return out


def fmt(value):
    return format(value, ".6g")


# ---------------------------------------------------------------------------------------------
# The saved files.

class Store:
    def __init__(self, folder):
        self.folder = folder
        self.weights_path = folder / "weights.csv"
        self.runs_path = folder / "runs.csv"
        self.weights = self._read(self.weights_path)
        self.runs = self._read(self.runs_path)

    @staticmethod
    def _read(path):
        if not path.exists():
            return []
        with open(path, newline="", encoding="utf-8") as f:
            return list(csv.DictReader(f))

    @staticmethod
    def _write(path, columns, rows):
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = path.with_suffix(".tmp")
        with open(temp, "w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=columns, lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
        temp.replace(path)

    def done(self, key):
        return any((r["class"], r["spec"], r["build"]) == key and r["status"] == "ok" for r in self.runs)

    def fingerprints(self, spec):
        """{fingerprint: build} of a spec's saved builds."""
        return {r["player_sha1"]: r["build"] for r in self.runs
                if (r["class"], r["spec"]) == spec and r.get("player_sha1")}

    def save(self, key, run, weight_rows):
        """Replaces whatever was saved for this build."""
        same = lambda r: (r["class"], r["spec"], r["build"]) == key
        ident = dict(zip(("class", "spec", "build"), key))
        self.weights = [r for r in self.weights if not same(r)] + [{**ident, **r} for r in weight_rows]
        self.runs = [r for r in self.runs if not same(r)] + [{**ident, **run}]
        self._write(self.weights_path, WEIGHT_COLUMNS, self.weights)
        self._write(self.runs_path, RUN_COLUMNS, self.runs)


# ---------------------------------------------------------------------------------------------
# Driving the page.

FIND_SPECS = r"""() => [...document.querySelectorAll('a[href]')].map(a => a.getAttribute('href'))"""

FIND_COMMIT = r"""() => {
    const a = [...document.querySelectorAll('a[href*="/commit/"]')][0];
    return a ? a.getAttribute('href').split('/commit/')[1] : null;
}"""

# The builds are the chips of the first "Preset Configurations" block on the page. A chip may sit
# under a group label ("Fury", "Balanced"); the build is then named "Fury / Pre-BiS".
FIND_BUILDS = r"""(click) => {
    const text = el => (el.textContent || '').trim().replace(/\s+/g, ' ');
    const blocks = [...document.querySelectorAll('[data-testid="content-block"]')];
    if (!blocks.length) return {layout: false};
    const block = blocks.find(b => {
        const title = b.querySelector('[data-testid="content-block-title"]');
        return title && text(title).startsWith('Preset Configurations');
    });
    if (!block) return {layout: true, builds: []};
    const chips = [...block.querySelectorAll('[data-testid="saved-data-set-chip"]')];
    const builds = chips.map(chip => {
        const group = chip.closest('[data-testid="saved-data-presets"]');
        const label = group && group.parentElement
            ? [...group.parentElement.children].find(c => c.matches('[data-testid="preset-group-label"]')) : null;
        return {name: (label ? text(label) + ' / ' : '') + text(chip), active: chip.hasAttribute('data-active')};
    });
    // The chip's name is what takes the click; a click on the chip around it does nothing.
    if (click !== null) (chips[click].querySelector('[data-testid="saved-data-set-name"]') || chips[click]).click();
    return {layout: true, builds};
}"""

READ_DIALOG = r"""() => {
    const dialog = [...document.querySelectorAll('[role="dialog"]')].find(d => d.querySelector('table'));
    if (!dialog) return null;
    const text = el => (el.textContent || '').trim().replace(/\s+/g, ' ');
    const table = dialog.querySelector('table');
    const pick = id => { const el = dialog.querySelector('#' + id); return el ? text(el) : ''; };
    return {
        head: [...table.querySelectorAll('thead th')].map(text),
        rows: [...table.querySelectorAll('tbody tr')].map(tr => [...tr.children].map(text)),
        damageReference: pick('ep-ref-stat-damage'),
        mitigationReference: pick('ep-ref-stat-threat'),
    };
}"""


NOTICES_SEEN = set()


def close_notices(page):
    """Closes the page's pop-up notices, which sit over the buttons in a corner of the page.

    One appears when a newer simulator is out. Its "Update simulator" button is never clicked: the
    simulator that is running is the one being measured."""
    closers = page.locator('[data-testid="sim-toast"] [data-testid="sim-toast-close"]')
    for _ in range(closers.count()):
        notice = page.locator('[data-testid="sim-toast"]').first
        text = " ".join(notice.inner_text().split())
        if text not in NOTICES_SEEN:
            NOTICES_SEEN.add(text)
            print(f"      (closed the page's notice: {text[:120]})", flush=True)
        notice.locator('[data-testid="sim-toast-close"]').click()
        page.wait_for_timeout(300)


def show_power_tools(page):
    """Turns on the page's "Show power tools" switch, which adds the precision choice to the Stat Weights dialog."""
    page.locator('button[aria-label="Sim Options"]').first.click()
    box = page.locator("#simui-show-power-tools")
    box.wait_for(state="attached", timeout=15000)
    if not box.is_checked():
        page.locator('label[for="simui-show-power-tools"]').first.click()
        page.wait_for_timeout(400)
    if not box.is_checked():
        raise Stop('The "Show power tools" switch under Sim Options did not turn on. The page changed: collect.py needs updating.')
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)


def set_fixed_iterations(page, count):
    """In the open Stat Weights dialog: a set number of iterations for every stat, in place of the page's own rule."""
    dialog = page.get_by_role("dialog").filter(has=page.get_by_role("button", name="Calculate", exact=True)).first
    choice = dialog.locator('[role="group"][aria-label="Precision"]').get_by_role("button", name="Iterations", exact=True)
    choice.wait_for(timeout=15000)
    choice.click()
    field = dialog.locator("#ep-precision-iterations")
    field.wait_for(timeout=15000)
    field.fill(str(count))
    field.press("Tab")
    page.wait_for_timeout(400)


def open_page(context, url):
    page = context.new_page()
    page.goto(url, wait_until="networkidle", timeout=120000)
    page.wait_for_timeout(1500)
    skip = page.get_by_text("Skip tour", exact=True)
    if skip.count():
        skip.first.click()
        page.wait_for_timeout(400)
    close_notices(page)
    return page


def discover_specs(browser, base):
    context = browser.new_context(viewport={"width": 1600, "height": 1200})
    try:
        page = open_page(context, base + "/forever/")
        links = page.evaluate(FIND_SPECS)
        commit = page.evaluate(FIND_COMMIT)
    finally:
        context.close()
    specs = []
    for href in links:
        m = re.fullmatch(r"/forever/([a-z]+)/([a-z]+)/", href or "")
        if m and m.groups() not in specs:
            specs.append(m.groups())
    if not specs:
        raise Stop(f"No spec pages are linked from {base}/forever/. The front page changed: collect.py needs updating.")
    if not commit or not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise Stop(f"Could not find the simulator's commit on {base}/forever/ (got {commit!r}). "
                   "The front page changed: collect.py needs updating.")
    return specs, commit


def discover_builds(browser, base, spec):
    """A spec page's builds, or None for a page that cannot simulate (a gear planner only)."""
    context = browser.new_context(viewport={"width": 1600, "height": 1200})
    try:
        page = open_page(context, f"{base}/forever/{spec[0]}/{spec[1]}/")
        found = page.evaluate(FIND_BUILDS, None)
        simulates = page.get_by_role("button", name="Simulate", exact=True).count() > 0
    finally:
        context.close()
    builds = builds_from(found, spec)
    return builds if simulates else None


def builds_from(found, spec):
    if not found["layout"]:
        raise Stop(f"The {spec[0]}/{spec[1]} page has no blocks this script knows. "
                   "The page layout changed: collect.py needs updating.")
    names = [b["name"] for b in found["builds"]]
    if len(set(names)) != len(names):
        raise Stop(f"{spec[0]}/{spec[1]} has two builds with the same name: {names}.")
    # A page with no preset configurations is simulated as it opens.
    return names or ["Default"]


def run_build(browser, base, defs, spec, build, timeout, taken, dump=None, weights=True, tank_iterations=0):
    """One build: click it, run a plain simulation, then calculate the stat weights.

    taken: {fingerprint: build} for this spec's other builds, to catch a click that did not take.
    weights=False stops after the plain simulation. Returns (run fields, weight rows).
    """
    state = {"request": None, "final": None, "plain": None, "plain_request": None, "progress": ""}
    final_field = defs.field("ProgressMetrics", "final_weight_result")
    plain_field = defs.field("ProgressMetrics", "final_raid_result")
    done_field = defs.field("ProgressMetrics", "completed_iterations")
    total_field = defs.field("ProgressMetrics", "total_iterations")

    def keep(name):
        def handler(route):
            state[name] = route.request.post_data_buffer
            route.continue_()
        return handler

    def on_progress(route):
        response = route.fetch()
        body = response.body()
        try:
            final, plain = sub(body, final_field), sub(body, plain_field)
            if final is not None:
                state["final"] = final
            elif plain is not None:
                state["plain"] = plain
            else:
                total = scalar(body, total_field)
                if total:
                    state["progress"] = f"{100 * scalar(body, done_field) // total}%"
        except (ValueError, IndexError):
            pass
        route.fulfill(response=response)

    context = browser.new_context(viewport={"width": 1700, "height": 1400})
    try:
        page = open_page(context, f"{base}/forever/{spec[0]}/{spec[1]}/")
        page.route("**/raidSimAsync*", keep("plain_request"))
        page.route("**/statWeightsAsync*", keep("request"))
        page.route("**/asyncProgress*", on_progress)

        found = page.evaluate(FIND_BUILDS, None)
        names = builds_from(found, spec)
        if found["builds"]:
            if build not in names:
                raise Stop(f"{spec[0]}/{spec[1]} has no build named {build!r} now; it has {names}.")
            index = names.index(build)
            page.evaluate(FIND_BUILDS, index)
            for _ in range(40):  # The chip lights up once the page has taken the build.
                page.wait_for_timeout(250)
                if page.evaluate(FIND_BUILDS, None)["builds"][index]["active"]:
                    break
            else:
                raise Stop("The build's chip did not light up after the click, so the page did not take the build.")
            page.wait_for_timeout(1500)

        # A plain simulation first, for the build's own damage, threat and damage taken.
        close_notices(page)
        page.get_by_role("button", name="Simulate", exact=True).first.click()
        started = time.time()
        while state["plain"] is None:
            page.wait_for_timeout(500)
            if time.time() - started > timeout:
                raise Stop(f"The plain simulation gave no result after {timeout} seconds.")
        baseline = decode_baseline(defs, state["plain"])
        baseline["base_seconds"] = round(time.time() - started)
        fingerprint = player_fingerprint(defs, state["plain_request"])
        if taken.get(fingerprint, build) != build:
            raise Stop(f"This build sent the simulator the same character as {taken[fingerprint]!r}. "
                       "The click on one of them did not take; run with --headed to watch.")
        run = {
            "status": "ok",
            "collected_utc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M"),
            "player_sha1": fingerprint,
            **baseline,
            "gear": player_gear(defs, state["plain_request"]),
        }
        if not weights:
            return run, []
        page.wait_for_timeout(1000)

        # A tank's build. The page's own rule keeps simulating until the damage and threat weights are
        # precise, and stops there: Stamina and armor, which add no damage or threat, are left with a
        # thousand or two samples and weights that swing from run to run. A set count for every stat
        # gives them as many samples as the rest.
        fixed = tank_iterations if float(baseline.get("base_tmi") or 0) > 0 else 0
        close_notices(page)
        if fixed:
            show_power_tools(page)
        page.locator('button[aria-label="Stat Weights"], button[title="Stat Weights"]').first.click()
        calculate = page.get_by_role("dialog").get_by_role("button", name="Calculate", exact=True)
        calculate.wait_for(timeout=15000)
        if fixed:
            set_fixed_iterations(page, fixed)
        close_notices(page)
        calculate.click()

        started = time.time()
        shown = 0
        while state["final"] is None:
            page.wait_for_timeout(500)
            elapsed = time.time() - started
            if elapsed > timeout:
                raise Stop(f"No result after {timeout} seconds (last progress {state['progress'] or 'none'}).")
            if elapsed - shown >= 60:
                shown = elapsed
                print(f"      {elapsed / 60:4.0f} min  {state['progress']}", flush=True)
        run["seconds"] = round(time.time() - started)

        result = state["final"]
        error = sub(result, defs.field("StatWeightsResult", "error"))
        if error is not None:
            raise Stop("The simulator answered with an error: " + (" | ".join(strings_in(error)) or "(no text)"))
        rows = decode_result(defs, result)
        if not rows:
            raise Stop("The simulator's answer held no weights.")

        page.wait_for_timeout(1500)
        table = page.evaluate(READ_DIALOG)
        if dump:  # The simulator's answer and the page's table as they came, for working out a disagreement.
            dump.mkdir(parents=True, exist_ok=True)
            name = re.sub(r"[^A-Za-z0-9]+", "_", "_".join((*spec, build))).strip("_")
            (dump / f"{name}.result.bin").write_bytes(bytes(result))
            (dump / f"{name}.page.json").write_text(json.dumps(table, indent=1), encoding="utf-8")
        problem = compare_with_page(rows, table)
        if problem:
            raise Stop(problem)

        request = state["request"] or b""
        target = sub(request, defs.field("StatWeightsRequest", "target")) if request else None
        stat_names = defs.enum("Stat")
        if request:
            run["ep_reference"] = stat_names.get(scalar(request, defs.field("StatWeightsRequest", "ep_reference_stat")), "")
            run["hps_reference"] = stat_names.get(scalar(request, defs.field("StatWeightsRequest", "hps_reference_stat")), "")
        if target:
            run["target_ep_ci"] = fmt(scalar(target, defs.field("StatWeightsTarget", "ep_ci"), as_double=True))
        elif request:
            options = sub(request, defs.field("StatWeightsRequest", "sim_options"))
            run["fixed_iterations"] = scalar(options, defs.field("SimOptions", "iterations")) if options else ""
        if fixed and (target or run.get("fixed_iterations") != fixed):
            raise Stop(f"Asked the page for {fixed} iterations per stat, but its request "
                       + ("still used its own stopping rule." if target else f"says {run.get('fixed_iterations')}.")
                       + " The precision controls changed: collect.py needs updating.")
        return run, rows
    finally:
        context.close()


def player_of(defs, request):
    """The character a plain simulation was asked to run."""
    raid = sub(request, defs.field("RaidSimRequest", "raid")) if request else None
    parties = subs(raid, defs.field("Raid", "parties")) if raid else []
    players = subs(parties[0], defs.field("Party", "players")) if parties else []
    if not players:
        raise Stop("The plain simulation's request held no player, so the build could not be told apart from others.")
    return players[0]


def player_fingerprint(defs, request):
    """A short hash of that character: gear, talents, rotation."""
    return hashlib.sha1(bytes(player_of(defs, request))).hexdigest()[:12]


def player_gear(defs, request):
    """What the character wears, as "Head:16963 Neck:18814 ... MainHand:18831": item IDs by slot."""
    equipment = sub(player_of(defs, request), defs.field("Player", "equipment"))
    items = subs(equipment, defs.field("EquipmentSpec", "items")) if equipment else []
    slots = defs.enum("ItemSlot")
    item_id = defs.field("ItemSpec", "id")
    worn = []
    for index, item in enumerate(items):
        if scalar(item, item_id):
            worn.append(f"{slots.get(index, f'Slot{index}').removeprefix('ItemSlot')}:{scalar(item, item_id)}")
    return " ".join(worn)


def spaced(name):
    """StatAttackPower -> "Attack Power", the way the page labels a plain stat."""
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", " ", re.sub(r"^(PseudoStat|Stat)", "", name))


def compare_with_page(rows, dialog):
    """Checks the decoded numbers against the table the page shows. Returns a problem, or None.

    This catches stat names that have drifted from the simulator's numbering. For every plain stat
    the page lists under the same name, the weight must match to the two decimals the page prints,
    and so must the EP, worked out the page's way: the weight over the reference stat's weight.
    """
    if not dialog or not dialog.get("rows"):
        return "The result table was not on the page, so the decoded numbers could not be checked against it."
    head = dialog["head"]
    references = {"DPS": dialog.get("damageReference"), "TPS": dialog.get("damageReference"),
                  "DTPS": dialog.get("mitigationReference"), "TMI": dialog.get("mitigationReference")}
    checked = 0

    def shown(cells, title):
        if title not in head or head.index(title) >= len(cells):
            return None
        m = re.match(r"(-?[\d.]+)", cells[head.index(title)])
        return float(m.group(1)) if m else None

    for metric in ("DPS", "TPS", "DTPS", "TMI", "HPS"):
        decoded = {spaced(r["stat"]): float(r["weight"]) for r in rows if r["metric"] == metric and r["stat"].startswith("Stat")}
        reference = decoded.get(references.get(metric))
        for cells in dialog["rows"]:
            name = cells[0]
            if name not in decoded:
                continue
            pairs = [("Weight", shown(cells, f"{metric} Weight"), decoded[name])]
            if reference:
                pairs.append(("EP", shown(cells, f"{metric} EP"), decoded[name] / reference))
            for kind, on_page, ours in pairs:
                if on_page is None:
                    continue
                if abs(on_page - ours) > 0.0051:
                    return (f"The page shows {metric} {kind} {on_page} for {name} but the decoded answer says {ours:.4f}. "
                            "The stat names no longer line up: collect.py needs updating.")
                if abs(on_page) >= 0.05:
                    checked += 1
    if checked < 5:
        return (f"Only {checked} numbers could be checked against the page's table (columns: {head}). "
                "The table changed: collect.py needs updating.")
    return None


# ---------------------------------------------------------------------------------------------

def sim_version(base):
    try:
        with urllib.request.urlopen(base + "/version", timeout=10) as response:
            return json.load(response)["version"]
    except Exception as error:
        raise Stop(f"No simulator is answering at {base} ({error}).\n"
                   "Start wowsimforever.exe first; see README.md.") from None


def check_builds(browser, base, defs, plan, timeout):
    """--check: every build's click and plain simulation, nothing saved."""
    taken, failed = {}, 0
    for spec, build in plan:
        label = f"{spec[0]}/{spec[1]} - {build}"
        try:
            run, _ = run_build(browser, base, defs, spec, build, timeout, taken.setdefault(spec, {}), weights=False)
        except Stop as problem:
            failed += 1
            print(f"  FAILED {label}: {problem}", flush=True)
            continue
        except Exception as error:
            failed += 1
            print(f"  FAILED {label}: {type(error).__name__}: {str(error).splitlines()[0]}", flush=True)
            continue
        taken[spec][run["player_sha1"]] = build
        numbers = ", ".join(f"{name[5:].upper()} {float(run[name]):.0f}" for name in ("base_dps", "base_tps", "base_dtps", "base_hps")
                            if float(run[name]))
        weapons = " ".join(part for part in run["gear"].split() if part.split(":")[0] in ("MainHand", "OffHand", "Ranged"))
        print(f"  ok {label}: {numbers} ({run['base_seconds']} s, character {run['player_sha1']}; {weapons})", flush=True)
    print(f"{len(plan) - failed} of {len(plan)} builds are ready to calculate." if failed else f"All {len(plan)} builds are ready to calculate.")
    return 1 if failed else 0


def main():
    parser = argparse.ArgumentParser(description="Collect stat weights from a running WoWSims Forever simulator.")
    parser.add_argument("--sim", default="http://localhost:3333", help="where the simulator is running")
    parser.add_argument("--out", help="folder for the CSV files (default: raw/<sim version>)")
    parser.add_argument("--only", action="append", default=[], metavar="CLASS/SPEC",
                        help="only this spec page, e.g. paladin/protection; may be repeated")
    parser.add_argument("--build", action="append", default=[], metavar="NAME",
                        help='only the build with this name, e.g. "Fury / Pre-BiS"; may be repeated')
    parser.add_argument("--list", action="store_true", help="show the specs and builds and stop")
    parser.add_argument("--check", action="store_true",
                        help="click every build and run a plain simulation of it, but calculate no weights and save nothing")
    parser.add_argument("--redo", action="store_true", help="calculate builds again even when saved")
    parser.add_argument("--timeout", type=int, default=2400, help="seconds to wait for one calculation")
    parser.add_argument("--tank-iterations", type=int, default=20000, metavar="N",
                        help="iterations per stat for a tank's build (default 20000); 0 leaves the page's own rule")
    parser.add_argument("--headed", action="store_true", help="show the browser window")
    parser.add_argument("--dump", metavar="FOLDER", help="also save each raw answer and the page's table there")
    args = parser.parse_args()

    from playwright.sync_api import sync_playwright

    base = args.sim.rstrip("/")
    version = sim_version(base)
    out = Path(args.out) if args.out else HERE / "raw" / version
    with sync_playwright() as p:
        try:
            browser = p.chromium.launch(channel="chrome", headless=not args.headed)
        except Exception:
            browser = p.chromium.launch(headless=not args.headed)  # Playwright's own browser, if installed.
        try:
            specs, commit = discover_specs(browser, base)
            wanted = [tuple(o.strip("/").split("/")) for o in args.only]
            unknown = [w for w in wanted if w not in specs]
            if unknown:
                raise Stop(f"No such spec page: {unknown}. The simulator has: {['/'.join(s) for s in specs]}")
            specs = [s for s in specs if not wanted or s in wanted]
            print(f"Simulator {version} (commit {commit[:7]}) at {base}; {len(specs)} spec pages.", flush=True)

            plan, planners = [], []
            for spec in specs:
                builds = discover_builds(browser, base, spec)
                if builds is None:
                    planners.append(spec)
                    print(f"  {spec[0]}/{spec[1]}: no Simulate button (a gear planner only), left out", flush=True)
                    continue
                print(f"  {spec[0]}/{spec[1]}: {', '.join(builds)}", flush=True)
                plan.extend((spec, build) for build in builds if not args.build or build in args.build)
            if not plan:
                raise Stop("Nothing to calculate: no spec page has a Simulate button"
                           + (f" and a build named {args.build}." if args.build else ". The page changed: collect.py needs updating."))
            if args.list:
                print(f"{len(plan)} builds on {len(specs) - len(planners)} spec pages; {len(planners)} pages cannot simulate.")
                return 0

            defs = load_definitions(commit, HERE / ".cache")
            if args.check:
                return check_builds(browser, base, defs, plan, args.timeout)

            store = Store(out)
            todo = [(spec, build) for spec, build in plan if args.redo or not store.done((*spec, build))]
            print(f"{len(plan)} builds, {len(plan) - len(todo)} already saved in {out}; {len(todo)} to calculate.", flush=True)

            failed, spent = [], []
            for number, (spec, build) in enumerate(todo, 1):
                key = (*spec, build)
                left = f", about {sum(spent) / len(spent) * (len(todo) - number + 1) / 60:.0f} min left" if spent else ""
                print(f"[{number}/{len(todo)}] {spec[0]}/{spec[1]} - {build}{left}", flush=True)
                began = time.time()
                try:
                    run, rows = run_build(browser, base, defs, spec, build, args.timeout, store.fingerprints(spec),
                                          Path(args.dump) if args.dump else None, tank_iterations=args.tank_iterations)
                except Stop as problem:
                    failed.append((key, str(problem)))
                    print(f"      FAILED: {problem}", flush=True)
                    continue
                except Exception as error:  # A click or a wait the page did not answer.
                    failed.append((key, f"{type(error).__name__}: {str(error).splitlines()[0]}"))
                    print(f"      FAILED: {failed[-1][1]}", flush=True)
                    continue
                run.update(sim_version=version, sim_commit=commit)
                store.save(key, run, rows)
                spent.append(time.time() - began)
                metrics = sorted({r["metric"] for r in rows})
                print(f"      saved: {run['seconds']} s, {len({r['stat'] for r in rows})} stats, {'/'.join(metrics)}", flush=True)

            if failed:
                print(f"{len(failed)} of {len(todo)} builds failed. Run this again to retry them:")
                for key, problem in failed:
                    print(f"  {key[0]}/{key[1]} - {key[2]}: {problem}")
                return 1
            print(f"Done. Results are in {out}.")
            return 0
        finally:
            browser.close()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Stop as problem:
        print(f"STOPPED: {problem}", file=sys.stderr)
        sys.exit(2)
    except KeyboardInterrupt:
        print("Stopped. Run it again to carry on where it left off.", file=sys.stderr)
        sys.exit(130)
