# ItemPlanner

An addon for WoW Forever. It finds the best gear for a class, a level and a faction, scored by stat weights you set, and tells you where each item comes from. Plan gear lists for any character, including one you have not made yet, and share them as text.

## Installing

Unzip the download into `World of Warcraft\_forever_\Interface\AddOns`. You should then have two folders there:

- `ItemPlanner`: the addon.
- `ItemPlanner_Data`: the item database. It loads the first time you open the window or point at a piece of gear, not when you log in.

Both are needed. The database was made for game build 1.60.1.71346; `/ip info` says which build it was made for, and warns you when the game has been patched since.

## Getting started

1. Type `/ip`, or click the ItemPlanner button on the edge of the minimap. Right-click the button for a menu that goes straight to the gear list window, to your gear list's talents or to the options.
2. The window starts with your character's class, faction and level, and weights for your class. Each slot shows the best 3 items you can use at that level.
3. Change the class, faction or level to plan for another character or for a later level. Click your character's portrait to put them back.

Each row shows:

- the item's **power** (its stats times your weights), and below it the difference from what you are wearing in that slot;
- the level it is available from: "lvl 13", or "~lvl 13" when that level is an estimate. For a quest reward it is the level you need to get the quest, if that is higher. For an item that needs a profession skill and no level (engineering goggles, say), it is the earliest level that skill can be reached: 5 for a skill up to 75, 10 up to 150, 20 up to 225 and 35 above that;
- whether it binds on pickup or on equip, and where it comes from. The tooltip has the detail. With the Auctionator addon installed, an item that binds on equip also shows its auction price ("AH 12g 34s") once Auctionator has seen it;
- in red, "the game's stats differ" if the game's own numbers for the item no longer match the database (after a patch, say). The tooltip lists the differences. The power still uses the database's numbers until the database is rebuilt;
- a tick when you have the item: green when you wear it or it is in your bags or bank, gold when you marked it "I have this", grey when you have it with another suffix. The game shows the bank only while it is open, so ItemPlanner notes what is in it each time you visit; until your first visit, the bank does not count.

## The main window

The row at the top, from the left:

- **Faction**: your faction's crest. The menu names them.
- **Class** and **level**. Type a level, click - and +, or turn the mouse wheel over it.
- **Weights**: the preset the search ranks with. The pencil next to it opens the stat weights window.
- **Sort** (the three bars): the order of the slots in the By slot tab. **Default order** is head to feet, then weapons. **Biggest upgrade first** puts the slot whose best item gains the most on what you are wearing at the top, and the slots that show no difference (trinkets and relics, which are listed by item level) at the bottom. The choice is kept for all your characters.
- **Filter** (the funnel): which kinds of item to show (quest rewards, drops, chests, containers, vendors, crafted, world drops, PvP rewards). **Raids** has a tick for each raid: untick Naxxramas, say, while it is not open yet, and the items that come only from there are left out. An item you can also get outside the raids always stays. Items that need a PvP rank, a reputation or a profession can be shown or hidden. **Items with no known source** are hidden at first; the line at the bottom of the window says how many. **Ignored items** shows the items you ignored, greyed out.
- **Your portrait**: back to your character's class, faction and level. It is greyed out when they are already yours.

The line at the bottom says how many items fit and how many are hidden.

The main window is always for your character's own search; a gear list has its own class, level, faction and weights, set in the gear list window. While the gear list window is open, the main window marks the items on its list in blue, and compares each slot with the list's pick instead of what you are wearing.

Below the window are two tabs and, at the right, the **Gear list** button, which opens and closes the gear list window. That window sits against the main window's right side and moves with it; drag either one to move both.

The tabs:

- **By slot**: the best few items for each slot. **Show all** on a slot's header lists every item for that slot, with a box to filter them by name. Tick the small box to the right of it to list the items of every level, not only those you can use at the chosen level; a level above the chosen one shows in red. Use it to find an item you know by name.
- **Character**: your slots laid out like the character screen, each with its best item. Click a slot to list all of its items in the middle.

What you can do with a row:

| Action | What it does |
|---|---|
| Point at it | The item's tooltip, with its power and where it comes from |
| Shift-click | Links it in chat |
| Ctrl-click | Tries it on in the dressing room |
| Right-click | A menu: **Show every suffix**, **I have this**, **Ignore**, and adding it to a gear list |
| Drag it | Drop it on the gear list window to put it on the list |

An ignored item drops out of the list and the next one moves up. **Ignored items** in the filter menu brings them back, greyed out; the menu says how many there are.

Outside the window too, every gear tooltip in the game (your bags, vendors, loot, chat links) shows the item's power under the main window's weights, against what you wear in that slot: "ItemPlanner: power 45.5 (+3.2 than worn)". It shows only on gear the main window's class can use. For a random-suffix item seen without its suffix, such as in a loot list, it shows the best suffix: "power up to 48.1". The options page can turn it off.

## Stat weights

The weights window has one box per stat. Start from a preset and change any number. **Save** keeps your weights as a preset of your own under the name you type; **Rename** and **Delete** work on your presets. **Undo changes** goes back to the preset. **Show every stat** shows the stats that have no weight yet.

There is a built-in preset for each class, or for each way a class is played. A class starts with the one marked "start":

| Class | Preset | What it weighs most |
|---|---|---|
| Druid | Balance | Spell damage, then hit, haste and crit; Arcane damage counts about two-thirds and Nature a third; little Intellect |
| | Feral Cat (start) | Agility and Strength, then crit, hit and expertise; the weapon's damage, whatever kind of weapon it is |
| | Feral Bear | Stamina, the armor on the gear, Defense and expertise, then Agility and dodge; no parry or block |
| | Restoration | Intellect, healing, mana every 5 seconds, then Spirit; little crit |
| Hunter | Hunter | Agility, crit and the ranged weapon's damage, then haste and Intellect; melee weapons count for little, and hit for almost nothing (see below) |
| Mage | Mage | Spell damage and hit, then haste, crit and Intellect; Fire, Frost and Arcane damage each count in full or nearly |
| Paladin | Holy | Intellect, healing, mana every 5 seconds and crit; hardly any Spirit |
| | Protection | Stamina, Defense and expertise, then Agility, dodge, parry and block; some spell damage for threat; a one-hander |
| | Retribution (start) | Strength, expertise, crit and haste; spell damage nearly as much as Strength, then Intellect; a slow two-hander |
| Priest | DPS (start) | Spell damage (Shadow in full), hit and crit; little Intellect, no Spirit |
| | Healer | Intellect, healing, Spirit and mana every 5 seconds |
| Rogue | Rogue | Agility, then hit, crit and expertise, Strength and attack power; the main hand's damage, the off hand's a third of it |
| Shaman | Elemental | Spell damage and hit, then haste and crit; Nature damage far ahead of Fire; little Intellect |
| | Enhancement (start) | Strength and Intellect alike, spell damage nearly as much; expertise, haste and crit; a slow two-hander; hit counts for nothing (see below) |
| | Restoration | Intellect, healing and mana every 5 seconds; little Spirit |
| Warlock | Warlock | Spell damage and hit, then crit and haste; Shadow damage in full, Fire three-quarters; some Intellect |
| Warrior | DPS (start) | Strength, crit and Agility, then expertise and haste; the weapon's damage, a slow weapon ahead of a fast one |
| | Protection | Stamina, expertise and Defense, then Agility, dodge, parry and block value; a one-hander, whose damage counts a little |

The weights menu lists the presets of the class the search is for, then **Other classes** with everyone else's, then your own. A preset you pick stays when you change the class; if you never picked one, the weights follow the class to the preset it starts with.

Where the numbers come from:

- The presets for dealing damage and for tanking are stat weights calculated with the [WoWSims Forever](https://github.com/wowsims/forever) simulator: how much one more point of each stat added in a simulated fight. For a tank that is staying alive first (damage taken, and the worst burst of it), then threat.
- **They describe a level 60 character in pre-raid gear fighting a raid boss.** One set has to do for every level, so treat them as a start and change what you disagree with.
- Each number is the worth of the *next* point. The simulated hunters and Enhancement shamans already had all the hit they can use, so hit counts for next to nothing in those presets, and for little in the warriors'. If your own gear is short of hit, raise it: a weight near your main stat's is a fair start.
- The healing presets are ItemPlanner's own, since the simulator does not simulate healing. So are Stamina and armor for everyone who does not tank (Stamina at a quarter of the main stat), and weapon speed.
- If you use Pawn, **Import Pawn** brings one of its scales in instead.

Some things to know about them:

- For a warrior or rogue, a bow, gun or thrown weapon counts only for its stats. So does a two-hander for a warrior or paladin tanking, and a one-hander for Retribution and Enhancement, which are simulated with a two-hander.
- In cat and bear form a weapon's damage counts, whatever kind of weapon it is.
- A Frost mage and a Fire mage share one preset, so damage of one school counts as it does for the mage who casts that school most. The same goes for a warlock's Shadow and Fire.
- Spell penetration counts for about twice as much as spell damage for most casters: in the simulator, penetration beyond the target's resistance adds damage.

Weights are per point of the stat in the game's item data. For crit, hit and the other ratings that is per rating point, not per percent, although the game's tooltips show those as a percent. 1% is 14 points of crit, 10 of hit, 12 of dodge, 15 of parry, 5 of block, and 10 of haste or expertise.

**Import Pawn** and **Export Pawn** read and write Pawn's scale strings, such as `( Pawn: v1: "Feral": Strength=1.3, Agility=1, CritRating=8.4 )`. Pawn counts the ratings per percent, so they are converted both ways. An imported string's weights go into use as unsaved weights, with the string's name ready in the Name box, so **Save** keeps them. Stats in the string that ItemPlanner does not have, such as Pawn's rules for kinds of item ("IsPlate=X"), are listed and not used. On export, weights Pawn has no stat for, such as melee hit rating, are listed and left out.

Weapon damage per second and weapon speed count on every weapon. Under **One kind of weapon** are the same two again for two-hand, one-hand, main hand, off hand, melee or ranged weapons only. They add to the weapon weights: with Weapon damage per second at 3 and Two-hand damage per second at 1, each point of a two-hander's damage per second counts 4. Melee is every weapon that is not ranged; wands and thrown weapons are ranged.

A shield's own block (the "40 Block" under its armor) counts under **Block value**, together with any "Increases the block value of your shield" the item has.

Some things are not counted in an item's power:

- Trinkets and relics are listed but not ranked, because their value is in their effects.
- An effect that is not a plain stat ("Chance on hit: ...") is not scored. The row says "effect not scored".
- Weapons are ranked only against their own kind (two-hand, one-hand, main hand, off hand, shield, ranged and so on), not against each other. Above the weapons, "Two-hander or a pair?" compares the best two-hander with the best one-hander or main-hand weapon and the best off hand together: its heading says which has more power, and a row for each shows the items and their power, with "better" under the stronger. One-handers are not counted as off hands there, since dual wielding depends on class and level.

## Gear lists

A gear list holds a class, a level, a faction, stat weights and items for each slot. A slot can hold several items: the first is the pick (the first two for rings and trinkets), and the others are alternatives. Lists belong to your account, so you can plan on one character for another.

- The menu at the top of the gear list window chooses a list, makes a new one or imports one. **New** makes a list for the class, level, faction and weights of the main window, and asks for its name. **Copy**, **Rename** and **Delete** work on the list shown. To rename, type the name and press Enter; Escape keeps the old one.
- Under them are the list's own faction, class, level and weights, with a pencil for its weights. Changing them changes only the list, never the main window's search.
- An item the list's class can never use cannot go on it.
- To add items: right-click a row; drag a row onto the gear list window; or type part of a name in **Find an item by name** in the gear list window. **Fill with best** puts the best item for the list's class, level, faction and weights into every slot that has none yet, from the sources the main window's filter shows.
- In the gear list window, drag items up and down to reorder them, or right-click one to make it the pick, move it or remove it.
- **Enchants:** right-click an item in the gear list window and choose **Enchant**. The menu lists every enchant that can go on that item, strongest first for the list's weights, with its power: Enchanting's recipes, Engineering's tinkers, and items such as Arcanums, armour kits, scopes and the Zul'Gurub, Argent Dawn and Naxxramas enchants. Items that need a level or a class are offered only to lists that have them, and an armour kit only on gear of its item level. Point at an enchant to see where it comes from. The enchant shows in green on the item's row and moves with the item. The last entry, **The strongest enchant on every pick that has none**, enchants the whole list at once. Some enchants do something the power cannot count, such as Crusader's proc or a percent chance; the menu says so.
- The bottom of the window adds up the power and the stats of the picks and their enchants.
- Every item tooltip in the game (your bags, vendors, chat links) says "ItemPlanner: on <list>" for an item on one of your lists.

## Talents

A gear list can hold a talent plan: which talents to take and in what order, one point a level from level 10. **Talents**, at the bottom of the gear list window, opens it. So does **Talents** in the minimap button's right-click menu, which opens the talents on their own, without the other windows: it names the gear list whose plan it opens (the one the gear list window shows), and is greyed while you have no gear list. The words beside the gear list window's button say what the plan comes to at the list's level, such as "31/10/0 at level 50, Beast Mastery".

- The window shows the class's three trees. **Left-click** a talent to give it the next level's point; **right-click** to take its last point back. The order you click in is the order of the plan.
- A talent takes a point only when the game's rules allow it at that level: 5 points in the rows above for each row down, and a talent that needs another needs it at full rank. A point that a later talent needs cannot be taken back until that talent is.
- A talent that can take a point is in colour, and one that cannot yet is grey, as in the game's own talent window.
- **The level slider** under the trees shows the build at any level. Drag it, click **-** and **+**, or turn the mouse wheel. The talent taken at that level has a gold ring, and a talent with a point still to come shows that point's level in its top corner. The window opens at the list's level.
- A click while the slider is before the end of the plan puts the point in at that level, and the talents after it move one level on.
- Under the slider is the whole plan in order, ranks taken in a row folded into one line ("10-14 Deadly Aspects 1-5"). Click a line to move the slider there.
- **Import** takes a link from Wowhead's talent calculator: copy the link there, paste it in the box and click **Import**. The plan gets the link's talents in the link's talent order. A plain talent string (a digit for each talent and a `-` between the trees, as the WoWSims simulator writes them) works too; it has no order, so the order is made up: the biggest tree first, from the top row down.
- **Use my talents** makes your character's own talents the plan, for a list of your character's class. The game does not say what order they were taken in, so the order is made up the same way.
- **Clear** empties the plan.

The plan is only a plan: ItemPlanner never changes your character's talents.

## Sharing a list

- **Export**, in the gear list window, shows the list as text. Press Ctrl+C to copy it, then send it any way you like.
- **Import** opens a box: click in it, press Ctrl+V and click **Import**. If you already have a list with that name, it asks whether to replace it or keep both.

The text holds the list's name, class, level, faction, weights, items, enchants and talent plan, and nothing about your character or account. Items and enchants the other player's database does not know stay on the list, greyed out. A version of ItemPlanner from before enchants or talent plans reads the list without them.

## Options

Esc > Options > AddOns > ItemPlanner, or `/ip options`, or right-click the minimap button:

- Show the minimap button. When another addon you have brings the LibDBIcon library (Questie and Leatrix Plus do), the button is made with it, so addons that gather the minimap's buttons treat it like any other. Without one, ItemPlanner makes the button itself.
- How many items each slot shows in the By slot tab.
- The item's power in item tooltips, and the "ItemPlanner: on <list>" line.
- Clear this character's "I have this" marks or ignored items.

## Commands

| Command | What it does |
|---|---|
| `/ip` | Opens or closes the window |
| `/ip options` | The options page |
| `/ip minimap` | Shows or hides the minimap button |
| `/ip top <slot> [level]` | The best items for a slot, in chat. For example `/ip top wrist 19`, `/ip top neck 40 mage all` or `/ip top chest 60 druid bear`. A class brings the preset it starts with, and a spec after it (bear, cat, balance, resto, holy, prot, ret, dps, healer, ele, enh) picks another. `/ip help` lists every option |
| `/ip info` | What is in the item database |
| `/ip selftest` | Checks the addon's numbers for random-suffix items against the game's |

`/itemplanner` works too.

## What is saved

Everything is in `WTF\Account\<account>\SavedVariables\ItemPlanner.lua`. Gear lists, your presets and the options are shared by all your characters; "I have this" marks, ignored items, the source filters and what was in the bank at your last visit are kept for each character.

## Credits

- Where items come from is drawn from the data of the QuestieDB addon, by the Questie team, and from the [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db), by the CMaNGOS and Classic-DB contributors (GPL version 3), read when the database is built. A few items' sources come from [pfQuest](https://github.com/shagu/pfQuest), by Eric Mauser (MIT licence).
- The game's item tables come from wago.tools.
- The built-in presets for dealing damage and tanking are calculated with the [WoWSims Forever](https://github.com/wowsims/forever) simulator, by the WoWSims contributors (MIT licence). The talent trees come from the same project.
- `THIRD-PARTY.txt`, next to this file, has the licence notices of these projects.
- World of Warcraft and its item data belong to Blizzard Entertainment. ItemPlanner is not made or endorsed by Blizzard.

## Licence

ItemPlanner is free software under the GNU General Public License, version 3. See `LICENSE.txt`.
