# ItemPlanner

A WoW Forever addon that finds the best gear for a class, a level and a faction under stat weights the player sets, and plans gear lists.

![The best items per slot for a level 39 mage, beside a gear list](Addon/curseforge/screenshots/1-results-and-gear-list.png)

## Download

- [CurseForge](https://www.curseforge.com/wow/addons/itemplanner) — install and update it with the CurseForge app
- [Latest release](https://github.com/TheoGibbons/item-planner/releases/latest) — the addon zip; unzip it into `World of Warcraft\_forever_\Interface\AddOns`
- [How to use it](Addon/ItemPlanner/README.md) — installing it, and what it does for players

## Repo

https://github.com/TheoGibbons/item-planner

## What's in this repo

The repo has four parts, kept apart:

| Folder | What it is |
|---|---|
| `DatabaseBuilder/` | PHP that turns game tables, an in-game harvest, QuestieDB and CMaNGOS into the item database. Rebuilding after a patch: [DatabaseBuilder/README.md](DatabaseBuilder/README.md) |
| `Addon/ItemPlanner/` | The addon |
| `Addon/ItemPlanner_Data/` | The item database, written by the builder. Do not edit it by hand |
| `Addon/tests/` | Tests that run the addon outside the game |
| `StatWeights/` | Python that collects stat weights from the WoWSims Forever simulator and turns them into the addon's built-in presets. Regenerating them after a simulator update: [StatWeights/README.md](StatWeights/README.md) |
| `Talents/` | Python that turns the simulator's talent trees into the addon's talent data. Refreshing them after a patch: [Talents/README.md](Talents/README.md) |

The game's own tables and the in-game harvest are not in the repo, because they are Blizzard's. The finished database is, so the addon works as it is. To rebuild it, download the tables and run the harvest first: [DatabaseBuilder/README.md](DatabaseBuilder/README.md), steps 1 to 6.

## Tests

Needs Python 3 with the `lupa` package (`py -m pip install lupa`), and PHP and the game's tables for the small test database.

```
py Addon/tests/run.py
```

## Making a release

1. Raise `## Version:` in `Addon/ItemPlanner/ItemPlanner.toc`, add the version to `Addon/ItemPlanner/CHANGELOG.md`, and commit.
2. Run `powershell -ExecutionPolicy Bypass -File Addon\package.ps1`.
3. Publish the same zip as a GitHub release, with the version's entry from the changelog as its notes. `gh` tags the latest commit on GitHub's `main`, so push first:

   ```
   gh release create v<version> dist\ItemPlanner-<version>.zip --title "ItemPlanner <version>" --notes "<the version's changelog entry>"
   ```

4. Follow [Addon/curseforge/README.md](Addon/curseforge/README.md), which also has the text for the project page.

`package.ps1` writes `dist\ItemPlanner-<version>.zip` with the two addon folders as they are in the last commit, and nothing else, then checks that every file the .toc files name is in it, with the licences and a changelog for the version. It stops if the addon folders have changes that are not committed.

## Licence

GNU General Public License, version 3. See [LICENSE](LICENSE).
