# ItemPlanner database builder

Builds `Addon/ItemPlanner_Data`, the item database the ItemPlanner addon reads. Work down this page each time the game is patched. Every command runs from this folder (`DatabaseBuilder/`).

## When to rebuild

- The game build number has changed. `/ip info` in game warns when the database was made for a different build.
- Or QuestieDB has had a big update and you want its newer source data.

## What you need

- The game, logged in on any character.
- A web browser, for wago.tools. It refuses automated downloads, so step 2 is by hand.
- PHP 8.5. The builder needs no other packages.
- Questie and QuestieDB installed in the game's AddOns folder. The builder reads their data files from there.
- For the addon's own tests only: Python 3 with the `lupa` package (`py -m pip install lupa`).

## One-time setup

The game loads the addons through folder links (junctions), so edits here show up in game after a `/reload`. To make them, in PowerShell, with your own two folders:

```powershell
$repo = 'C:\path\to\ItemPlanner'
$addons = 'C:\World of Warcraft\_forever_\Interface\AddOns'
New-Item -ItemType Junction -Path "$addons\ItemPlanner" -Target "$repo\Addon\ItemPlanner"
New-Item -ItemType Junction -Path "$addons\ItemPlanner_Data" -Target "$repo\Addon\ItemPlanner_Data"
New-Item -ItemType Junction -Path "$addons\ItemPlannerHarvest" -Target "$repo\DatabaseBuilder\HarvestAddon\ItemPlannerHarvest"
```

The game only notices new addon folders when it starts, so restart it after making the links.

## Steps

### 1. Find the build number

- [ ] Read it from the login screen, or type `/run print(GetBuildInfo())` in game. It looks like `1.60.1.71309`: version, then build number.

### 2. Download the game tables

- [ ] Make the folder `Source/<build>/`, for example `Source/1.60.1.71309/`.
- [ ] In your browser, download each table below into that folder from `https://wago.tools/db2/<Table>/csv?build=<build>`. Keep the names they arrive with, like `Item.1.60.1.71309.csv`.

| Table | Used for |
|---|---|
| `Item` | The list of every item and its slot |
| `ItemSparse` | Cross-checks and the offline sources report |
| `ItemXBonusTree` | Which items have random suffixes |
| `ItemBonusTreeNode` | Which suffixes each one can roll |
| `ItemBonus` | What each suffix gives |
| `ItemNameDescription` | Suffix names |
| `RandPropPoints` | Stat budgets |
| `SpellItemEnchantment` | Enchants: their text and effects |
| `SpellEffect` | Which spell puts on which enchant, and the numbers behind it; which item a recipe makes |
| `SpellEquippedItems` | What each enchant can go on |
| `SpellName` | Enchanting recipe names |
| `SkillLineAbility` | Which spells are a profession's recipes: enchants, and crafted gear (Forever's own recipes are known only from here) |
| `ItemEffect` | Which spell an item casts |
| `ItemXItemEffect` | Which item has which of those. Without it, enchants from items (Arcanums, armour kits, scopes, Zul'Gurub and Argent Dawn enchants) are left out and the build report says so |

The builder uses the newest folder in `Source/` unless you pass `--build=<build>`.

### 3. Update the source addons

- [ ] Update Questie and QuestieDB with your addon manager. The build report records which version it read.

### 4. Write the harvest list

- [ ] `php build.php harvest-list`

It writes `HarvestAddon/ItemPlannerHarvest/HarvestList.lua`: a short "slice" list (wrist and two-hand items) for testing, the "full" list of every piece of gear, and the suffix variants used to check the stat formula.

### 5. Harvest the items in game

The harvest addon asks the game for every item on the list and saves what comes back. Items you have never seen load fine: the game fetches them from the server when asked.

- [ ] Enable `ItemPlanner Harvest` in the AddOns list on the character select screen, and log in.
- [ ] Check the login message: if the harvest addon says the list was made for another build, the game has been patched since step 2. Go back to step 1.
- [ ] Type `/iph start full`. A progress line appears in chat every 10 seconds with the rate and the time left. The slice took 2 minutes for 2,696 IDs on build 71346, so expect roughly 15 minutes for the full list (the full list took 15 minutes on build 71346). Near the end the line says it is asking again for IDs the server had no data for, then that it is reading tooltips again while their spell text loads; both are normal.
- [ ] Wait for "finished the full list".
- [ ] Type `/reload`. The game only writes the saved file on a reload or logout.
- [ ] Disable `ItemPlanner Harvest` again. It is not needed for play.

Other commands: `/iph status` shows progress; `/iph stop` pauses; `/iph start` carries on with the last list after a pause, a disconnect or a crash; `/iph retry` asks again for items that never answered; `/iph speed <n>` changes how many requests are in flight (default 40).

The saved file is `C:\World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\ItemPlannerHarvest.lua`.

### 6. Copy the harvest here

- [ ] `php build.php import-harvest`

It copies the saved file to `Harvest/<build>/ItemPlannerHarvest.lua` and prints a summary per character. If there is more than one account folder, pass `--from=<path to the file>`.

### 7. Build the database

- [ ] `php build.php test` (the builder's tests; they read the tables in `Source/`)
- [ ] `php build.php build`

The build reads the tables, the harvest, QuestieDB and CMaNGOS's loot, writes `../Addon/ItemPlanner_Data/`, prints a report and saves it to `Reports/build-<build>.txt`. Before writing, it reads the item data already there, so the report can say what changed since the last build.

### 8. Check the report

- [ ] The build did not stop on an unknown stat name. If it did, the message names the stat: add it to `GAME_KEYS` in `src/Stats.php` and build again. Look at a few items with it first (their tooltips are in the harvest file). A missing tooltip line is not proof the stat does nothing: spell text loads late, and on 71346 both feral attack power and mana per 5 were missing on some tooltips. Put a name in `IGNORED_GAME_KEYS` only when no item shows what it does.
- [ ] The formula check passed for every variant. A failure means the suffix tables and the game disagree: check the build number in step 2.
- [ ] The item counts per slot are close to the last build's report.
- [ ] The share of items with a known source has not dropped.
- [ ] "Changes since the last build" makes sense: after a game patch, look at the items added and removed, and at any that lost their known source. Each change lists its best items first.
- [ ] The list of effect lines not turned into stats has nothing important at the top. A common one is worth a pattern in `src/TooltipParser.php`.

### 9. Check in game

- [ ] Type `/reload`.
- [ ] `/ip info` shows the new build and item count.
- [ ] `/ip selftest` compares the addon's numbers for 30 random suffix variants with the game's own. All should match.
- [ ] `/ip top wrist 19` and a slot or two at your own level look sensible.

### 10. Save the result

- [ ] Commit the generated database, with the build number in the message.

Git ignores `Source/`, `Harvest/` and `Reports/`. The tables and the harvest are the game's own data, which is not ours to publish, and the harvest and the report hold your character's name.

## Other commands

| Command | What it does |
|---|---|
| `php build.php check-formula` | Only the formula check, on the imported harvest |
| `php build.php import-cmangos --from=<file>` | Reads what gives each Classic item, and each item a quest asks for, from a CMaNGOS dump into `Cmangos/sources.csv`. Not needed for a game patch: it is Classic data. To take a newer one, download `ClassicDB_*.sql.gz` from [their repo](https://github.com/cmangos/classic-db/tree/master/Full_DB) and pass its path. The dump itself is not kept |
| `php build.php sources-report` | How much gear has a known source, per slot, from QuestieDB and CMaNGOS's loot. Needs no harvest. Saved to `Reports/sources-<build>.txt` |
| `py ../Addon/tests/run.py` | The addon's tests, in Lua 5.1 outside the game. Builds a small database from `tests/fixtures/` in a temporary folder |

Options: `--build=<build>`, `--addons=<AddOns folder>`, `--wtf=<WTF\Account folder>`, `--from=<harvest file>`, `--out=<folder>` (write the data and report there instead), `--allow-unknown-stats` (skip unknown stat names instead of stopping).

## If something goes wrong

| Problem | What to do |
|---|---|
| wago.tools says "Table not found" | The build number is wrong, or the table is not published for that build yet. Check the number; try again later |
| The harvest says the list was made for another build | Run step 4 again with the current tables |
| The harvest stalls | `/iph status` shows the count. `/iph stop`, then `/iph start` restarts the queue without losing what is saved. `/iph speed 20` asks less at once |
| Many items "never answered" | Expected: the client tables list item IDs the server does not have, and the server answers "no such item" for them. On build 71346 that was 800 of the 2,696 slice IDs (30%), including some Molten Core, Zul'Gurub, Ahn'Qiraj and Naxxramas gear. An Auction House scan does not help: anything listed there exists and loads anyway. Only if nearly every item fails, run it again (`/iph retry`, then `/iph start`) |
| The build says the harvest was made on another build | The game was patched between step 2 and step 5. Do steps 2 to 4 again for the new build, then harvest again. For a quick test only, `php build.php build --from=Harvest/<new build>/ItemPlannerHarvest.lua` builds with the old tables |
| The build stops on an unknown stat name | The game added a stat. Add it to `src/Stats.php`, then build again |
| `/ip selftest` finds differences | The suffix tables are out of step with the game. Download the tables again for the current build |

## What comes from where

| Source | Gives | How it is read |
|---|---|---|
| wago.tools tables | Item list, suffix rules, stat budgets | By hand, step 2 |
| Harvest addon | Names, levels, stats, bind type, tooltip lines | In game, step 5 |
| QuestieDB | Quest rewards, drops, vendors, quest levels and factions | From its data file, `QuestieDB_Forever.toc` |
| CMaNGOS Classic-DB | World drops, raid and dungeon loot, and which raid a quest's tokens drop in | From `Cmangos/sources.csv`, made by `import-cmangos`. IDs only: names, zones and factions come from QuestieDB |
| pfQuest | Seven items CMaNGOS has no source for | By hand, in `Cmangos/more.csv` |

## Folders

| Folder | Holds |
|---|---|
| `build.php`, `src/`, `tests/` | The builder |
| `Source/<build>/` | The downloaded tables |
| `Harvest/<build>/` | The imported harvest |
| `HarvestAddon/ItemPlannerHarvest/` | The in-game harvest addon and its generated list |
| `Reports/` | Build and sources reports |
| `Cmangos/` | What gives each Classic item, from the CMaNGOS Classic-DB and pfQuest (see `NOTICE.md` there for both licences) |
