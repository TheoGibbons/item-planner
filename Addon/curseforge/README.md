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

## Screenshots worth having

The main window at a level in the middle of the game; the gear list window beside it; the talents window; the stat weights window; an item tooltip with its power.

## The rules

CurseForge's [moderation policies](https://support.curseforge.com/en/support/solutions/articles/9000197279) and [submission guide](https://support.curseforge.com/en/support/solutions/articles/9000199552), read on 2026-12-15: links go at the bottom of the description, every file needs a changelog, and other people's work needs credit and a licence that allows it.
