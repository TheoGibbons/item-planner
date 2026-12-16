# Putting a version on CurseForge

| What CurseForge asks for | What to give it |
|---|---|
| Name | ItemPlanner |
| Summary | `summary.txt` |
| Description | `description.md`, with the editor set to Markdown |
| Logo | `logo.png`, 400 x 400. Original artwork, as CurseForge asks; `logo.svg` is its drawing, and `Addon/tools/make_logo.py` makes the icon in the game from it |
| Licence | GNU General Public License, version 3 |
| File | `dist\ItemPlanner-<version>.zip`, made by `Addon\package.ps1` |
| Game version | WoW Forever 1.60.1 |
| Release type | Release. Beta and alpha files are not offered to everyone |
| Changelog | The version's part of `Addon/ItemPlanner/CHANGELOG.md` |

## Before the upload

If the two folders in `Interface\AddOns` are links to this repo, move them away first: unzipping onto them overwrites the repo's own files.

- [ ] Close the game. Rename the `ItemPlanner` and `ItemPlanner_Data` links in `Interface\AddOns`, or move them out of it, and unzip the release there instead.
- [ ] Move `WTF\Account\<account>\SavedVariables\ItemPlanner.lua` out of the way too, so the addon starts as it does for a new player. Keep it: your gear lists are in it.
- [ ] Start the game. `/ip` opens the window with items in it, and Esc > Options > AddOns > ItemPlanner shows the new version.
- [ ] Make a gear list, put an item on it, reload, and see that it is still there.
- [ ] Close the game, delete the unzipped folders, and put the links and the saved file back.

## Screenshots

For the project's gallery (Media), in this order, with shot 0 as the primary image. CurseForge shows the gallery above the description, so the description has no images. Taken in the game on 2026-12-16 with `/console screenshotQuality 10`, cropped to the addon's windows. CurseForge takes images up to 2 MB, so shots 1, 5 and 6 are scaled to 65%, all by the same amount so their text is the same size. The talents window's title shows the name of the list, which is named after the author's character; the author is happy for it to show.

| File | Title | Description |
|---|---|---|
| `screenshots/0-main-window.png` | Best gear for every slot | The best three items per slot for a level 39 mage, each with its power, the change from your pick and where it comes from. The primary image. |
| `screenshots/1-results-and-gear-list.png` | Plan a gear list | The results beside a gear list made with Fill with best, with its total power and stats. |
| `screenshots/2-character-view.png` | Character view | Your slots laid out like the character screen, each with its best item. Click a slot to list every item for it. |
| `screenshots/3-tooltip.png` | Power in tooltips | Items in your bags, at vendors, in loot and in chat links show their power against what you are wearing. |
| `screenshots/4-talents.png` | Talent plans | Plan talents in the order you will take them and see the build at any level. Links from Wowhead's talent calculator can be imported. |
| `screenshots/5-stat-weights.png` | Stat weights | Built-in presets for every class and spec. Change any number, save your own, or import and export Pawn scales. |
| `screenshots/6-every-level.png` | Every level, and two-hander or a pair | The slot window with every level ticked, and the main window weighing the best two-hander against the best pair. |

To take more: `/console screenshotQuality 10`, then Print Screen; the files land in `_forever_\Screenshots`. Use a built-in preset and a list with a plain name, and keep the windows clear of other frames.

## The rules

CurseForge's [moderation policies](https://support.curseforge.com/en/support/solutions/articles/9000197279) and [submission guide](https://support.curseforge.com/en/support/solutions/articles/9000199552), read on 2026-12-15: links go at the bottom of the description, every file needs a changelog, and other people's work needs credit and a licence that allows it.
