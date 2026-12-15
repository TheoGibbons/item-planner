# Talent trees

The addon's talent window needs every class's talent trees: each talent's name, place, ranks, spell and the talent it needs first. They come from the [WoWSims Forever](https://github.com/wowsims/forever) simulator, which reads them from the game's files and keeps them as one JSON file per class (`ui/sim/talents/trees/<class>.json`, MIT licence).

`build.py` turns those nine files into `Addon/ItemPlanner/Core/TalentData.lua`. Do not edit that file by hand.

| Path | What it is |
|---|---|
| `build.py` | Checks the trees and writes the addon's data file |
| `raw/*.json` | The simulator's trees, as downloaded |
| `raw/SOURCE.txt` | The repository and the commit they were downloaded at |
| `raw/LICENSE` | The simulator's licence, which has to stay with its files |

## Refreshing the trees after a patch

Needs Python 3.11 or newer; nothing to install. From the repository's top folder:

1. Download the newest trees and write the data file:

   ```
   py Talents/build.py --fetch --write
   ```

   `--fetch=<branch, tag or commit>` downloads another version than the newest. Without `--fetch` the script uses the files already in `raw/`, and without `--write` it only checks them and says whether the data file would change.

2. Look at what changed: `git diff Addon/ItemPlanner/Core/TalentData.lua`.
3. Run the tests: `py Addon/tests/run.py`. `Addon/tests/talents_test.lua` follows one hunter plan from level 10 to 60, so a change to the hunter's trees can fail it with a plan that no longer fits. Correct the plan in the test (`PLAN`) if so.
4. Commit `Talents/raw/` and the data file together.

## What the script checks

It stops with a message when a class does not have three trees, a talent is outside the 7 by 4 grid, has no ranks or more than 5, shares its place or its spell with another talent of the class, or needs a talent that is not in its tree. The talents window draws the line from a needed talent straight down or to the right, and the tests check that every class's trees fit that.

## What a patch does to saved plans

A saved plan names each talent by its spell, so talents that move or are added leave plans alone. A talent that is removed, or a rule that no longer holds for a saved plan, drops only the points that no longer fit: the talents window says how many when it opens the plan.
