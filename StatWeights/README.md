# Stat weights from the simulator

ItemPlanner's built-in presets are made from stat weights calculated by
[WoWSims Forever](https://github.com/wowsims/forever) (MIT licence), the simulator at
<https://www.wowsims.com/forever/>. This folder holds the scripts that get those numbers, the
numbers themselves, and the recipe that turns them into presets.

It works in two steps:

1. `collect.py` runs every build the simulator offers and saves the weights as CSV, untouched.
2. `build.py` turns the CSV into presets, following `presets.toml`: which builds feed which preset,
   and the numbers the simulator has none for.

Redo this when the simulator has changed enough to matter: a game patch, a new phase, or a class
it has reworked. Collecting takes about an hour and a half, unattended; the rest takes minutes.

The numbers describe a level 60 character in pre-raid gear fighting a raid boss. They are the
worth of the next point for that character, so a stat the simulator's gear already has enough of
(hit at its cap) comes out low or at nothing.

The simulator cannot simulate healers: its four healer pages (Restoration Druid, Holy Paladin,
Healer Priest, Restoration Shaman) are gear planners only. `collect.py` leaves them out, and those
presets are set by hand in `presets.toml`.

## What is here

| File | What it is |
|---|---|
| `collect.py` | Drives a running simulator: for every spec and build it clicks Stat Weights and Calculate, and saves the result. |
| `raw/<sim version>/weights.csv` | The saved weights: one row per build, stat and metric. |
| `raw/<sim version>/runs.csv` | One row per build: when it ran, how long it took, the simulator's version, what the character wore, and its own damage, threat and damage taken. |
| `presets.toml` | The recipe: for each preset, the builds that feed it and the numbers set by hand, with the reasons. This is the file to edit. |
| `build.py` | Makes the presets from the raw data and the recipe. Writes `report.md`, and with `--write` the addon's `Core/PresetData.lua`. |
| `report.md` | Every preset before and after, stat by stat, with where each number comes from. Written by `build.py`. |
| `compare.py` | Shows what the new numbers do to the addon's lists of best items. |
| `requirements.txt` | The Python packages the scripts need. |

Not in git: `.venv/` (the Python environment) and `.cache/` (the simulator's message definitions,
downloaded when needed).

## Regenerating the numbers

Commands are for PowerShell, run from this folder.

### 1. Download the latest simulator

1. Open <https://github.com/wowsims/forever/releases/latest>.
2. Download `wowsimforever_windows_amd64.zip`. This is the built simulator, so nothing has to be
   compiled. (`wowsimcli` is a different program and cannot calculate stat weights.)
3. Unzip it into a new, empty folder.

### 2. Start the simulator

Run `wowsimforever.exe` from that folder and leave it running. It opens
<http://localhost:3333/forever/> in your browser; you can close that tab.

Start it yourself: the scripts never start a downloaded program, they only talk to the page it
serves.

### 3. Set up Python (first time only)

```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

`collect.py` uses the Chrome that is already installed. Without Chrome, also run
`.\.venv\Scripts\python.exe -m playwright install chromium`.

### 4. See what the simulator offers

```powershell
.\.venv\Scripts\python.exe collect.py --list
```

This prints every spec page and its builds and calculates nothing. Compare it with the last run's
`runs.csv`: a new, renamed or removed build shows up here first.

### 5. Check that every build can be clicked

```powershell
.\.venv\Scripts\python.exe collect.py --check
```

This clicks every build and runs one plain simulation of it, which takes about ten minutes in all.
It saves nothing. Every line should start with `ok`, and the builds of one spec should show
different numbers. Fix whatever fails here before the long run.

### 6. Collect

```powershell
.\.venv\Scripts\python.exe collect.py
```

- It works through every build, one at a time, in a hidden Chrome window: it clicks the build,
  runs a plain simulation, then opens Stat Weights and clicks Calculate. A build takes from a few
  seconds (casters) to eight minutes (some melee and tank builds), about an hour and a half in
  all, and uses every processor core, so the PC is slow while it runs.
- For a tank's build it asks the page for a set 20,000 iterations per stat (see "Tanks" below).
- It saves after every build. Stop it with Ctrl+C whenever you like; run the same command again
  and it carries on with the builds not yet saved.
- Results go to `raw/<sim version>/`, so an older version's numbers stay beside the new ones for
  comparison.
- At the end it lists any builds that failed. Running it again retries just those.

Useful options:

| Option | What it does |
|---|---|
| `--only paladin/protection` | Only that spec page. May be given more than once. |
| `--build "Fury / Pre-BiS"` | Only the build with that name. May be given more than once. |
| `--redo` | Calculate again and replace the saved rows. |
| `--out raw/v1.0.38-second` | Save somewhere else, for example a second run to average with the first. |
| `--headed` | Show the Chrome window, to watch what it does. |
| `--timeout 3600` | Wait longer for one calculation (seconds; default 2400). |
| `--tank-iterations 50000` | Iterations per stat for a tank's build (default 20000). More is steadier and slower: the time grows in step. 0 leaves the page's own rule. |
| `--dump some\folder` | Also save each raw answer and the page's table there, to work out a disagreement. |

### 7. Check the collection

- The last line should be "Done." A build that failed is listed with the reason and is not saved.
- `runs.csv` should have one row per build listed in step 4.
- Within one spec the `base_` numbers should differ from build to build.

### 8. Make the presets

```powershell
.\.venv\Scripts\python.exe build.py
```

This reads the newest folder in `raw/` and `presets.toml`, and writes `report.md`. It changes
nothing in the addon. It stops with a message when the recipe and the data do not fit:

- a build the recipe does not name: add it to the preset's `builds`, or to `skip`;
- a build the recipe names that the simulator no longer has: remove it;
- a stat the simulator weighs that `build.py` does not know: add it to `STATS` or `IGNORED` at the
  top of `build.py`;
- a spec page no preset uses.

Read `report.md`: each preset has a table of the numbers now and new. Look for stats whose number
moved a lot, and for rows marked "gone". "Now" is what `Core/PresetData.lua` holds at that moment.

### 9. See what the numbers do to the lists

```powershell
.\.venv\Scripts\python.exe compare.py --changed
```

This runs the addon outside the game against the real item database, and prints the best three
items for a set of slots and levels under the presets the addon has now and under the new ones.
A plate wearer's list should still be plate, a tank's list should still be tank gear, and a
caster's should not be led by an item whose only merit is one stat. Ask your own question with
`compare.py "legs 40 paladin prot"`.

To change a number, edit `presets.toml` and repeat steps 8 and 9.

### 10. Put the presets in the addon

```powershell
.\.venv\Scripts\python.exe build.py --write
py ..\Addon\tests\run.py
```

`--write` also writes `Addon/ItemPlanner/Core/PresetData.lua`, which the addon loads. Run the
addon's tests, `/reload` in the game, and commit `raw/`, `presets.toml`, `report.md` and
`PresetData.lua` together, so the numbers in the addon can always be traced to their data.

- `report.md` is written before `PresetData.lua`, so it still shows the change. Run `build.py`
  again after that and both columns are the new numbers: commit `report.md` first if you want the
  record.
- The addon's tests check what the recipe sets (the main stat at 1, Stamina at a quarter for those
  who do not tank, and so on), not what a simulation gave. They fail when `presets.toml` changes
  one of those on purpose; change the test (`Addon/tests/core_test.lua`) with it.
- If a preset now weighs most what it did not before, update the table in
  `Addon/ItemPlanner/README.md` ("Stat weights").

## How build.py makes a preset

1. **Shares.** Each weight is divided by the build's own number from its plain simulation
   (`base_dps` and the like), which gives the share of the measure one point adds. Shares can be
   added up and compared between builds; raw weights cannot. A share smaller than its own 90%
   range counts as nothing.
2. **One number per stat.** A damage preset uses the damage shares. A tank preset adds three:
   threat, damage taken, and the worst burst of damage, each counted as `[tank]` in `presets.toml`
   says. The burst measure moves about three times as much as the damage behind it, so it is first
   scaled by the factor that makes armor (which takes the same share off every hit) count the same
   there as under damage taken. That factor is worked out over every tank build.
3. **The anchor.** Each build's numbers are divided by its anchor stat's, so the anchor is 1.
4. **Averaging the builds.** A preset's builds are averaged stat by stat; a build with no weight
   for a stat counts as 0. Two kinds of stat are not plain averages:
   - A weapon's damage per second is averaged over the builds that hold that kind of weapon (a
     two-hander, a pair, or one weapon with a shield or held item), which `build.py` reads from the
     gear in `runs.csv` and the item database.
   - Damage of one spell school counts as it does for the build that uses that school most. A
     Frost Mage's and a Fire Mage's numbers share one preset, and each should see their own school
     at its full worth.
5. **By hand.** The recipe's `hand` numbers and `copy` rules fill in what the simulator has no
   number for. `presets.toml` gives the reason beside each.
6. **Rounding.** Two significant figures and at most three decimals, which is what the addon's
   weights window shows. A number under 0.005 is left out.

Left out on purpose: weapon skill (the simulator weighs it per hand, an item gives it per kind of
weapon), and crit and hit of one kind of attack only, which no item has.

"Attack power" on an item counts for melee and for ranged attacks, so ItemPlanner's `ap` gets both
of the simulator's weights.

## How collect.py reads the numbers

The page shows weights rounded to two decimals. `collect.py` reads the simulator's answer to the
page instead, which has every digit, and names each stat with the simulator's own name
(`StatStrength`, `PseudoStatMeleeHitPercent`). To do that it downloads two definition files for the
exact simulator commit from GitHub into `.cache/`.

### Tanks

The page keeps simulating until the damage and threat weights are known to ± 0.1 of the reference
stat's, and then stops. That rule does not look at damage taken or the worst burst. Stamina and
armor add no damage or threat, so it stops them at a thousand or two samples, and their weights,
which a tank's preset rests on, swing by 15% to 35% from one run to the next.

So for a build whose plain simulation has a worst-burst number (a tank), `collect.py` turns on the
page's "Show power tools" switch and sets the Stat Weights dialog's precision to a set number of
iterations for every stat. 20,000 gives Stamina and armor about ± 3%. `runs.csv` records the
count in `fixed_iterations`.

### Safeguards

- It compares its numbers with the table on the page and refuses to save a build where they
  disagree.
- It refuses to save a build whose chip did not light up after the click, or that sent the
  simulator the same character as another build of the spec. Either means the click did not take,
  and the numbers would belong to another build.

## What the columns mean

`weights.csv`:

| Column | Meaning |
|---|---|
| `class`, `spec`, `build` | The spec page and the build chip, for example `warrior`, `dps`, `Fury / Pre-BiS`. A page with no builds has one row set named `Default`. |
| `stat` | The simulator's name for the stat. `Stat...` are per point (ratings per rating point). `PseudoStat...Percent` are per 1%. `PseudoStat...Dps` are per point of weapon damage per second. |
| `metric` | What was measured: `DPS` damage, `TPS` threat, `DTPS` damage taken, `TMI` the size of the worst burst of damage taken, `Death` chance of dying, `HPS` healing. |
| `weight` | How much one point of the stat changes the metric. For `DTPS`, `TMI` and `Death`, negative is good. |
| `weight_stdev` | The spread of `weight` from one simulation to the next. |
| `samples` | How many paired simulations are behind the number. 0, with a weight of 0, for a stat the simulator tried and found to change nothing: hit at its cap, or Strength for a hunter at range. |

The ± the page shows in brackets is the 90% range: 1.645 × `weight_stdev` ÷ √`samples`.

The page's "EP" columns are not saved. EP is a weight divided by the reference stat's weight
(Strength for a warrior's damage, Armor for damage taken), so it can be worked out from the weights.

`runs.csv`, per build:

| Column | Meaning |
|---|---|
| `seconds` | How long the calculation took. |
| `sim_version`, `sim_commit` | Which simulator. |
| `ep_reference`, `hps_reference`, `target_ep_ci` | The simulator keeps simulating until the damage (and threat) weights are known to within ± `target_ep_ci` of the reference stat's weight. The other metrics get whatever precision that gives them, which for `TMI` is rough. Empty for a build run with a set count. |
| `fixed_iterations` | The set number of iterations per stat, for a tank's build. Empty where the simulator's own rule was used. |
| `player_sha1` | A fingerprint of the character simulated: gear, talents, rotation. |
| `gear` | What the character wore, as item IDs by slot: `Head:16963 ... MainHand:18831`. |
| `base_dps`, `base_tps`, `base_dtps`, `base_tmi`, `base_hps`, `base_death` | The build's own damage, threat, damage taken, burst size, healing and chance of death from the plain simulation. A weight divided by its base number is the share of the metric one point adds. |
| `base_oom_seconds`, `base_iterations`, `base_seconds` | Seconds spent out of mana, and the size and duration of the plain simulation. |

## When something has changed

`collect.py` stops with a message that says what it could not find. The usual causes (for
`build.py`'s messages see step 8):

| Message | What to do |
|---|---|
| "No simulator is answering" | Start `wowsimforever.exe` (step 2). |
| "Could not download ... .proto" | No internet, or GitHub is unreachable. The message names the file and where to save it by hand. |
| "The page layout changed" or "needs updating" | The simulator's page was redesigned. The selectors are at the top of the "Driving the page" part of `collect.py`: `FIND_BUILDS`, `READ_DIALOG`, and the buttons named `Simulate`, `Stat Weights` and `Calculate`. Run with `--headed --only <one spec>` to see where it stops. |
| "has no build named ..." | A build was renamed between listing and running. Run it again. |
| "The build's chip did not light up" or "the same character as ..." | The click on a build did not take. Run that spec with `--check --headed --only <spec>` to watch. The click is in `FIND_BUILDS`. |
| "The page shows ... but the decoded answer says ..." | The page's table and the decoded answer disagree. Run the build with `--dump <folder>` and compare the two files it writes. |
| "The stat names no longer line up" | The simulator renumbered its stats and the cached definitions are stale. Delete `.cache/` and run again. |
| "The "Show power tools" switch ... did not turn on" or "The precision controls changed" | The page's way of setting the iterations changed. The clicks are in `show_power_tools` and `set_fixed_iterations`. Until they are fixed, `--tank-iterations 0` collects tanks with the page's own rule. |

If a newer simulator comes out while a collection runs, the page shows a "New version" notice over
its buttons. `collect.py` closes the notice and carries on with the simulator that is running: one
collection should come from one version. Do not update halfway; finish, then start again from
step 1 if the new version matters.

## Credit

The numbers come from WoWSims Forever, © its contributors, MIT licence:
<https://github.com/wowsims/forever>. Its authors mark every Forever spec as alpha, so expect the
numbers to move between versions.
