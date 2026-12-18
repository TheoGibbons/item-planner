-- Tests for gear lists (Core/Lists.lua, the list window, list entries in menus, the tooltip line), run outside
-- the game by Addon/tests/run.py with ui_stubs.lua. Called with (ns, T, check) like ui_test.lua, in a fresh
-- game of its own. The pretend character is Iva, a level 19 Alliance warrior.

local ns, T, check = ...
local UI, F, FLAG, Lists, Profile = ns.UI, ns.F, ns.FLAG, ns.Lists, ns.Profile

local function plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H[^|]*|h", ""):gsub("|h", ""))
end
local function find(t, test)
    for i, e in ipairs(t or {}) do
        if test(e) then return e, i end
    end
end
local function itemRow(rows, id)
    return find(rows, function(r) return r.element.kind == "item" and r.element.result.id == id end)
end

T.fire("PLAYER_LOGIN")
SlashCmdList.ITEMPLANNER("")
local main = _G.ItemPlannerFrame
local data = ns.data
check("lists: window open, data loaded", main:IsShown() and data ~= nil, true)

-- Made-up items for the rules the sample database has no example of, built on Lionheart Helm's row.
local function fake(id, name, invType, flags, stats)
    local row = {}
    for k, v in pairs(data.items[12640]) do row[k] = v end
    row[F.NAME], row[F.INVTYPE], row[F.FLAGS], row[F.STATS] = name, invType, FLAG.KNOWN + (flags or 0), stats
    row[F.POOL] = 0
    data.items[id] = row
    return row
end
fake(900001, "Unique Band", 11, FLAG.UNIQUE_EQUIPPED, { sta = 4 })
fake(900002, "Plain Band", 11, 0, { str = 3 })
fake(900003, "Big Sword", 17, 0, { str = 10, dps = 20, speed = 3.6 })
fake(900004, "Unique Dagger", 13, FLAG.UNIQUE_EQUIPPED, { agi = 2 })
fake(900005, "Wall", 14, 0, { sta = 6, armor = 500 })
fake(900006, "Lionheart Helm Copy", 1, 0, { str = 1 })

-- ------------------------------------------------------------------ making lists
local ALLIANCE, HORDE = ns.FACTION.ALLIANCE, ns.FACTION.HORDE
check("no list at first", { Lists.Active(), Profile.Query().list }, { nil, nil })
check("a list needs a name", { Lists.Create("  ") }, { nil, "Type a name for the list first." })
check("a name has a limit", select(2, Lists.Create(("x"):rep(41))), "Keep the name under 40 letters.")

Profile.Set("level", 21)
local twinkID = Lists.Create(" 19 Twink ")
local twink = Lists.Get(twinkID)
check("made from the main window's search", { twink.name, twink.class, twink.level, twink.faction, twink.v },
    { "19 Twink", "WARRIOR", 21, ALLIANCE, 1 })
check("a new list is chosen for the gear list window", { Lists.Active() == twinkID, Profile.Query(twinkID).listName }, { true, "19 Twink" })
check("the main window's search stays the character's", { Profile.Query().list, Profile.Query().listName }, { nil, nil })
check("names are unique, any case", select(2, Lists.Create("19 TWINK")), "There is already a list called 19 Twink.")

-- A list's class, level, faction and weights are its own: changing them leaves the character's search alone,
-- and the other way round (the user, 2026-12-10: "They can be separate").
local search = ns.db.chars.Iva.search
Profile.Set("level", 30, twinkID)
Profile.Set("faction", HORDE, twinkID)
check("level and faction go on the list", { twink.level, twink.faction, search.level, search.faction }, { 30, HORDE, 21, nil })
Profile.Set("level", nil, twinkID)
check("a list keeps a level, never 'follow the character'", twink.level, 19)
Profile.SetWeight("int", 5, twinkID)
check("weights go on the list", { twink.weights and twink.weights.int, search.weights }, { 5, nil })
check("weights label from the list: beside the class, and where no class is shown",
    { Profile.Query(twinkID).weightsLabel, Profile.Query(twinkID).weightsName }, { "DPS, changed", "Warrior: DPS, changed" })
check("the character's search keeps its weights", { Profile.Query().weightsLabel, Profile.Query().weightsName }, { "DPS", "Warrior: DPS" })
check("the list is not the character yet", Profile.IsCharacter(twinkID), false)
Profile.ResetToCharacter(twinkID)
check("reset sets the list to the character", { twink.class, twink.level, twink.faction, Profile.IsCharacter(twinkID) },
    { "WARRIOR", 19, ALLIANCE, true })
check("and leaves the character's search alone", search.level, 21)
Profile.Set("level", 25, twinkID)
check("the main window's query: the character's", { Profile.Query().level, Profile.Query().weights.int }, { 21, nil })
check("the list's query: the list's", { Profile.Query(twinkID).level, Profile.Query(twinkID).weights.int }, { 25, 5 })
Profile.Set("level", 23)
check("the character's level leaves the list's alone", { twink.level, search.level }, { 25, 23 })
Profile.Set("level", 21)
Profile.Set("showIgnored", true)
check("a list's query never shows ignored items", { Profile.Query().showIgnored, Profile.Query(twinkID).showIgnored }, { true, false })
Profile.Set("showIgnored", false)

-- Lists saved for "either faction" (before 2026-12-10) are read as the character's faction.
twink.faction = ns.FACTION.BOTH
check("either faction on a list becomes the character's", { Profile.Query(twinkID).faction, twink.faction }, { ALLIANCE, ALLIANCE })

-- Presets used by a list follow renames and deletes, as the characters' settings do.
Profile.SavePreset("Twinky", twinkID)
check("preset saved from the list", { twink.preset, twink.weights }, { "Twinky", nil })
Profile.RenamePreset("Twinkier", twinkID)
check("renaming a preset renames it on the list", twink.preset, "Twinkier")
Profile.DeletePreset(twinkID)
check("deleting it keeps its weights on the list", { twink.preset, twink.weights and twink.weights.int }, { false, 5 })
check("the character's search was not touched", { search.preset, search.weights }, { nil, nil })

-- ------------------------------------------------------------------ items on a list
local wristBest = select(2, ns.Score.Best(data, data.items[15331], Profile.Query(twinkID).weights))
check("add: a suffix item", { Lists.Add(data, twink, "wrist", 15331, wristBest) }, { true,
    ("Added %s to 19 Twink: Wrist, pick."):format(ns.Stats.Name(data, data.items[15331], wristBest)) })
check("add: not twice", (select(2, Lists.Add(data, twink, "wrist", 15331, wristBest))):find("is already on 19 Twink") ~= nil, true)
local otherBonus
for _, b in ipairs(ns.Stats.Pool(data, data.items[15331])) do
    if b ~= wristBest then otherBonus = b break end
end
check("add: another suffix is an alternative", { Lists.Add(data, twink, "wrist", 15331, otherBonus) }, { true,
    ("Added %s to 19 Twink: Wrist, alternative."):format(ns.Stats.Name(data, data.items[15331], otherBonus)) })
check("add: the wrong slot", (select(2, Lists.Add(data, twink, "head", 15331, wristBest))):find("does not go in that slot") ~= nil, true)
check("add: unknown item", select(2, Lists.Add(data, twink, "head", 1, nil)), "That item is not in the database.")
-- The main window can search for another class than a list's; an item the list's class cannot wear is refused.
local mageID = Lists.Create("Mage plan")
Profile.Set("class", "MAGE", mageID)
check("add: an item the list's class cannot use", { Lists.Add(data, Lists.Get(mageID), "head", 12640) },
    { false, ("A Mage cannot use %s, so it cannot go on Mage plan."):format(ns.Stats.Name(data, data.items[12640])) })
Lists.Delete(mageID)
Lists.Select(twinkID)
check("find", { Lists.Find(twink, 15331, otherBonus) }, { "wrist", 2 })
check("move: make the alternative the pick", { Lists.Move(twink, "wrist", 2, 1), (Lists.Find(twink, 15331, otherBonus)) }, { true, "wrist" })
check("moved", twink.slots.wrist[1].bonus, otherBonus)
Lists.Move(twink, "wrist", 2, 1)

-- Rings: two picks; a second copy only when not unique.
check("ring", (Lists.Add(data, twink, "finger", 900001)), true)
check("unique ring: not twice", (select(2, Lists.Add(data, twink, "finger", 900001))):find("already on") ~= nil, true)
check("plain ring: twice is fine", { (Lists.Add(data, twink, "finger", 900002)), (Lists.Add(data, twink, "finger", 900002)) }, { true, true })
check("roles", { Lists.RoleText("finger", 2), Lists.RoleText("finger", 3), Lists.RoleText("head", 2) }, { "pick", "alternative", "alternative" })
check("third copy refused", (Lists.Add(data, twink, "finger", 900002)), false)

-- Weapons: a one-hander can go in either hand; an off hand behind a two-hander does not count.
check("one-hander in either hand", { (Lists.Add(data, twink, "mainhand", 900004)), (Lists.Add(data, twink, "offhand", 900004)) }, { true, true })
local whyNot = {}
for _, p in ipairs(Lists.Picks(data, twink)) do whyNot[p.slot .. p.index] = p.why or "counted" end
check("a second unique dagger does not count", { whyNot.mainhand1, whyNot.offhand1 }, { "counted", "unique: only one can be worn" })
Lists.Remove(twink, "mainhand", 1)
Lists.Remove(twink, "offhand", 1)
check("emptied slots go away", { twink.slots.mainhand, twink.slots.offhand }, { nil, nil })
Lists.Add(data, twink, "mainhand", 900003)
Lists.Add(data, twink, "offhand", 900005)
check("two-hander and shield: the shield does not count", Lists.NotCounted(data, twink, "offhand", 1), "the main hand is a two-hander")
check("a two-hander cannot go in the off hand", (Lists.Add(data, twink, "offhand", 900003)), false)

-- Totals: picks only, counted ones only.
local stats, power, count = Lists.Totals(data, twink, { str = 1, sta = 1 })
local wristStats = ns.Stats.ForItem(data, data.items[15331], wristBest)
check("totals: wrist pick, two rings, the sword", count, 4)
check("totals: stats added up", { stats.sta or 0, stats.str or 0, stats.armor }, {
    (wristStats.sta or 0) + 4, (wristStats.str or 0) + 3 + 10, wristStats.armor })
check("totals: power is the sum", power, (stats.sta or 0) + (stats.str or 0))

-- What the results compare with: the pick, the weaker of two rings, an unmade pick as 0.
local pick = Lists.ComparePick(data, twink, "wrist", { sta = 1 })
check("compare: the wrist pick", { pick.id, pick.bonus, pick.fromList }, { 15331, wristBest, true })
check("compare: the weaker ring", Lists.ComparePick(data, twink, "finger", { sta = 1 }).id, 900002)
check("compare: one-handers with the main hand", Lists.ComparePick(data, twink, "onehand", { str = 1 }).id, 900003)
check("compare: nothing for the slot, nothing from the list", Lists.ComparePick(data, twink, "head", { str = 1 }), nil)
Lists.Remove(twink, "finger", 3)
Lists.Remove(twink, "finger", 2)
check("compare: one ring picked, the other still empty", Lists.ComparePick(data, twink, "finger", { sta = 1 }).power, 0)

-- ------------------------------------------------------------------ tooltips anywhere in the game
check("tooltip hook added", #T.tooltipHooks == 1 and T.tooltipHooks[1].kind == Enum.TooltipDataType.Item, true)
ns.Options.Set("tooltipPower", false) -- the power line has its own tests (options_test.lua)
local function tooltipFor(link, tooltipData)
    local tip = { lines = {} }
    function tip:GetItem() return "x", link end
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    T.tooltipHooks[1].fn(tip, tooltipData)
    return tip.lines
end
local wristLink = ("|cff1eff00|Hitem:15331::::::::19::::1:%d:::|h[x]|h|r"):format(wristBest)
check("tooltip: on the list", tooltipFor(wristLink), { "ItemPlanner: on 19 Twink" })
local third
for _, b in ipairs(ns.Stats.Pool(data, data.items[15331])) do
    if b ~= wristBest and b ~= otherBonus then third = b break end
end
check("tooltip: another suffix", tooltipFor(("|Hitem:15331::::::::19::::1:%d:::|h"):format(third)),
    { ("ItemPlanner: 19 Twink has it with another suffix (%s)"):format(data.bonuses[wristBest][1]) })
check("tooltip: an alternative", tooltipFor(("|Hitem:15331::::::::19::::1:%d:::|h"):format(otherBonus)), { "ItemPlanner: on 19 Twink (alternative)" })
check("tooltip: a plain item, from the tooltip's data", tooltipFor(nil, { id = 900003 }), { "ItemPlanner: on 19 Twink" })
check("tooltip: not on a list", tooltipFor("|Hitem:12640::::::::19:::::|h"), {})
ns.Options.Set("tooltipPower", true)

-- ------------------------------------------------------------------ rename, copy, delete
check("rename: same name", { Lists.Rename(twinkID, "19 Twink") }, { false, "That is already its name." })
check("rename: case only", { Lists.Rename(twinkID, "19 twink") }, { true, "Renamed 19 Twink to 19 twink." })
Lists.Rename(twinkID, "19 Twink")
local copyID = Lists.Copy(twinkID)
local copied = Lists.Get(copyID)
check("copy: named, chosen, with the items", { copied.name, Lists.Active() == copyID, #copied.slots.wrist }, { "19 Twink copy", true, 2 })
Lists.Remove(copied, "wrist", 1)
check("copy: its own items", { #copied.slots.wrist, #twink.slots.wrist }, { 1, 2 })
check("copy again: a free name", Lists.Get((Lists.Copy(twinkID))).name, "19 Twink copy 2")
check("sorted by name", (function()
    local names = {}
    for _, e in ipairs(Lists.All()) do names[#names + 1] = e.list.name end
    return names
end)(), { "19 Twink", "19 Twink copy", "19 Twink copy 2" })
ns.db.chars.Ivea = { list = copyID }
check("delete", { Lists.Delete(copyID) }, { true, "Deleted 19 Twink copy." })
check("delete: nobody has it chosen any more", ns.db.chars.Ivea.list, nil)
for _, e in ipairs(Lists.All()) do
    if e.id ~= twinkID then Lists.Delete(e.id) end
end
Lists.Select(twinkID)

-- ------------------------------------------------------------------ finding items by name
local found, total = ns.Search.ByName(data, "LIONHEART", { str = 1 })
check("by name: any case, no filters", { total, found[1] and found[1].id }, { 2, 12640 })
local byName = {}
for i, r in ipairs(ns.Search.ByName(data, "band", {})) do byName[i] = r.id end
check("by name: alike matches sorted by name", byName, { 900002, 900001, 15331 })
byName = {}
for i, r in ipairs(ns.Search.ByName(data, "unique band", {})) do byName[i] = r.id end
check("by name: the whole name first", byName, { 900001 })
local monkey
for _, b in ipairs(ns.Stats.Pool(data, data.items[15331])) do
    if data.bonuses[b][1] == "of the Monkey" then monkey = b end
end
found = ns.Search.ByName(data, "wrangler's wristbands of the monkey", { int = 1 })
check("by name: with a suffix", { #found, found[1] and found[1].bonus }, { 1, monkey })
check("by name: too short", select(2, ns.Search.ByName(data, "l", {})), 0)
check("by name: a limit", { #ns.Search.ByName(data, "band", {}, 1), select(2, ns.Search.ByName(data, "band", {}, 1)) }, { 1, 3 })

-- ------------------------------------------------------------------ the main window and the gear list window
-- The main window marks a list's items and compares with its picks only while the gear list window shows it.
Profile.Set("level", 60) -- the character's search, for Lionheart Helm
UI.Main.Refresh()
local wristHeader = find(UI.Main.elements, function(e) return e.kind == "header" and e.slot == "wrist" end)
check("gear list window shut: headers compare with worn gear", wristHeader.equipped.fromList, nil)
local rows = T.render(UI.Main.list)
check("gear list window shut: no blue rows", itemRow(rows, 15331).listBand:IsShown(), false)
check("main window: no list menu any more", UI.Main.dropdowns.list, nil)

local L = UI.List
UI.Main.showListButton:Click()
check("the gear list button opens it on the chosen list", { L.frame:IsShown(), L.frame._title, UI.ShownList() == twinkID },
    { true, "Gear list: 19 Twink", true })
-- It sits against the main window's right side and moves with it.
local anchor = L.frame._points[1]
check("attached to the main window's right side", { anchor[1], anchor[2] == main, anchor[3], anchor[4], anchor[5] }, { "TOPLEFT", true, "TOPRIGHT", 8, 0 })
check("the main window's clamp takes it in, its button is lit", { main._clampInsets, UI.Main.showListButton._lit }, { { 0, 428, 0, 0 }, true })
check("not movable on its own", L.frame:IsMovable(), false)
L.frame._scripts.OnDragStart(L.frame)
check("dragging it drags the main window", main._moving, true)
L.frame._scripts.OnDragStop(L.frame)
check("and lets go of it", main._moving, false)
local menu = T.menuOf(L.listDrop)
check("list menu: the lists, a new one, an import", T.texts(menu), { "19 Twink", "-", "New list", "Import a list..." })
check("list menu: the chosen one ticked", T.entry(menu, "19 Twink").isSelected(), true)
check("its own settings row shows the list's level", { L.settingsRow.levelBox:GetText(), UI.Main.levelBox:GetText() }, { "25", "60" })
L.settingsRow.levelBox:SetText("27")
L.settingsRow.levelBox:GetScript("OnEnterPressed")(L.settingsRow.levelBox)
check("the list's level box changes the list only", { twink.level, search.level, UI.Main.query.level }, { 27, 60, 60 })
T.choose(T.menuOf(L.settingsRow.class), "Paladin")
check("the list's class menu changes the list only", { twink.class, search.class, UI.Main.query.class }, { "PALADIN", nil, "WARRIOR" })
T.choose(T.menuOf(L.settingsRow.class), "Warrior")
T.choose(T.menuOf(L.settingsRow.faction), "|T236629:16:16|t Horde")
check("the list's faction: crest when closed", { twink.faction, T.closedText(L.settingsRow.faction), search.faction }, { HORDE, "|T236629:16:16|t", nil })
T.choose(T.menuOf(L.settingsRow.faction), "|T236593:16:16|t Alliance")
check("the list's weights menu: its own preset was deleted", T.menuOf(L.settingsRow.weights).entries[1].text, "Unsaved weights")
check("the main window's weights menu", T.entry(T.menuOf(UI.Main.dropdowns.weights), "DPS").isSelected(), true)

-- The main window's weights as the list's for a moment, so its best wristbands have the list's pick's suffix.
Profile.SetWeight("int", 5)
UI.Main.Refresh()
rows = T.render(UI.Main.list)
wristHeader = find(UI.Main.elements, function(e) return e.kind == "header" and e.slot == "wrist" end)
check("header compares with the list's pick", wristHeader.equipped.fromList, true)
local headerRow = find(rows, function(r) return r.element == wristHeader end)
check("header text", plain(headerRow.wearing:GetText()):find("^Pick: " .. ns.Stats.Name(data, data.items[15331], wristBest):gsub("%p", "%%%0") .. " power") ~= nil, true)
local wristRow = itemRow(rows, 15331)
check("the pick's row: on the list, no difference", { wristRow.listBand:IsShown(), plain(wristRow.detail:GetText()):find("on 19 Twink$") ~= nil, plain(wristRow.diff:GetText()) },
    { true, true, "0" })
Profile.UndoWeights()
UI.Main.Refresh()
rows = T.render(UI.Main.list)

UI.Slot.Open("wrist")
check("the slot window compares with the pick too", UI.Slot.elements[1].equipped.fromList, true)
UI.Slot.Hide()

-- Right-click: on the chosen list, the other lists, a new list with the item.
local helmRow = itemRow(rows, 12640)
helmRow:Click("RightButton")
local helmMenu = T.lastMenu
check("result menu", T.texts(helmMenu), { ns.Stats.Name(data, data.items[12640]), "I have this", "Ignore", "-", "On 19 Twink", "Other gear lists" })
check("not on the list yet", T.entry(helmMenu, "On 19 Twink").isSelected(), false)
T.choose(helmMenu, "On 19 Twink")
check("put on the list", twink.slots.head and twink.slots.head[1].id, 12640)
rows = T.render(UI.Main.list)
helmRow = itemRow(rows, 12640)
check("its row turns blue", helmRow.listBand:IsShown(), true)
helmRow:Click("RightButton")
T.choose(T.lastMenu, "On 19 Twink")
check("and off again", twink.slots.head, nil)
helmRow:Click("RightButton")
local others = T.entry(T.lastMenu, "Other gear lists")
check("other lists: only a new one", T.texts(others), { "New list with this item" })
T.choose(others, "New list with this item")
local newID, newList = Lists.Active()
check("new list with the item, for the main window's search, chosen", { newList.name, newList.slots.head[1].id, newList.level }, { "New list", 12640, 60 })
check("the list window opens its name box to name it", { L.frame:IsShown(), L.renameBox:IsShown(), L.listDrop:IsShown(), T.focus == L.renameBox, L.renameBox:GetText() },
    { true, true, false, true, "New list" })
T.type(L.renameBox, "Helm plan")
T.press("ENTER")
check("enter renames and closes the box", { newList.name, L.frame._title, L.renameBox:IsShown(), L.listDrop:IsShown() }, { "Helm plan", "Gear list: Helm plan", false, true })

-- A one-hander offers both hands.
local daggerMenu = (function()
    UI.Rows.OnClick({ element = { kind = "item", slot = "onehand", result = { id = 900004, item = data.items[900004], power = 1 } } }, "RightButton")
    return T.lastMenu
end)()
check("one-hander: both hands", { T.entry(daggerMenu, "On Helm plan: main hand") ~= nil, T.entry(daggerMenu, "On Helm plan: off hand") ~= nil }, { true, true })
T.choose(T.entry(daggerMenu, "Other gear lists"), "19 Twink: off hand")
check("put in another list's off hand", twink.slots.offhand[2].id, 900004)
Lists.Remove(twink, "offhand", 2)

-- ------------------------------------------------------------------ the list window
T.choose(T.menuOf(L.listDrop), "19 Twink")
check("the list menu chooses the list", { Lists.Active() == twinkID, L.frame._title, L.settingsRow.levelBox:GetText() }, { true, "Gear list: 19 Twink", "27" })
local function kinds(elements)
    local out = {}
    for _, e in ipairs(elements) do
        out[#out + 1] = e.kind == "header" and e.title or (e.kind == "item" and (e.listEntry.role .. " " .. e.result.id)) or "note"
    end
    return out
end
check("slot by slot, picks first", kinds(L.elements), { "Wrist", "pick 15331", "alternative 15331", "Rings", "pick 900001",
    "Main hand", "pick 900003", "Off hand", "pick 900005" })
local listRows = T.render(L.list)
UI.Rows.OnEnter(listRows[2])
check("gear list window: tooltips open to the left of the row", { GameTooltip._owner == listRows[2], GameTooltip._anchor }, { true, "ANCHOR_LEFT" })
check("an alternative is dimmed", listRows[3]:GetAlpha(), 0.75)
check("a pick that does not count says why", plain(listRows[9].detail:GetText()):find("^pick, not counted: the main hand is a two%-hander") ~= nil, true)
check("no difference in the list", plain(listRows[2].diff:GetText()), "")
check("totals", plain(L.totals:GetText()):match("^Total power [%d%.]+ from 3 picks%.") ~= nil, true)
check("totals leave out weapon speed", plain(L.totals:GetText()):find("Speed") == nil and plain(L.totals:GetText()):find("Strength") ~= nil, true)

listRows[3]:Click("RightButton")
check("list row menu", T.texts(T.lastMenu), { ns.Stats.Name(data, data.items[15331], otherBonus), "Make it the pick", "Move up",
    "Enchant", "Remove from the list", "-", "Show every suffix", "I have this" })
T.choose(T.lastMenu, "Make it the pick")
check("made the pick", { twink.slots.wrist[1].bonus, kinds(L.elements)[2] }, { otherBonus, "pick 15331" })
listRows = T.render(L.list)
listRows[2]:Click("RightButton")
check("the pick's menu", T.texts(T.lastMenu)[2], "Move down")
T.choose(T.lastMenu, "Move down")
check("moved down", twink.slots.wrist[1].bonus, wristBest)

-- ------------------------------------------------------------------ enchants
local Enchants = ns.Enchants
local twinkWeights = Profile.Query(twinkID).weights
local wristEnchants = Enchants.For(data, data.items[15331], twinkWeights)
check("enchants: bracer enchants for the wristbands, strongest first",
    { #wristEnchants > 10, wristEnchants[1].power >= wristEnchants[2].power, wristEnchants[#wristEnchants].power <= wristEnchants[1].power }, { true, true, true })
check("enchants: Superior Strength goes on bracers, not on a ring",
    { Enchants.SourceText(Enchants.SourceFor(data, 1885, data.items[15331])), Enchants.SourceFor(data, 1885, data.items[900001]) },
    { "Enchanting: Enchant Bracer - Superior Strength", nil })
check("enchants: a weapon enchant needs a weapon", Enchants.SourceFor(data, 2564, data.items[900003]), nil)
check("enchants: a shield enchant by inventory type", Enchants.SourceText(Enchants.SourceFor(data, 7663, data.items[900005])),
    "Enchanting: Enchant Shield - Excellent Stamina")
check("enchants: text, and one the database lacks", { Enchants.Text(data, 1885), Enchants.Text(data, 4) }, { "Strength +9", "Enchant 4" })
check("enchants: Crusader does something the power does not count", { Enchants.HasExtra(data, 1900), Enchants.HasExtra(data, 1885) }, { true, false })
-- 2618's text says Agility +15 and its spell gives 9. 925's said Defense +5 and gave 2 until build 71427 made it 5.
check("enchants: one whose text and spell disagree", { Enchants.TextDiffers(data, 2618), Enchants.TextDiffers(data, 925), Enchants.TextDiffers(data, 1885) }, { true, false, false })

-- Enchants from items: Arcanums for the head and legs, Zul'Gurub's (one class's each, at level 60), armour kits
-- (gear of an item level).
local hood = fake(900090, "Cloth Hood", 1, 0, { int = 5 })
hood[F.SUBCLASSID], hood[F.CLASSMASK] = 1, 0
local leatherPants = { [F.CLASSID] = 4, [F.SUBCLASSID] = 2, [F.INVTYPE] = 7, [F.ITEMLEVEL] = 20 }
local function ids(options)
    local out = {}
    for _, o in ipairs(options) do
        out[o.id] = true
    end
    return out
end
local warriorHead = ids(Enchants.For(data, hood, twinkWeights, "WARRIOR", 60))
local mageHead = ids(Enchants.For(data, hood, twinkWeights, "MAGE", 60))
local lowHead = ids(Enchants.For(data, hood, twinkWeights, "WARRIOR", 21))
check("item enchants: an Arcanum goes on the head, from the item", { warriorHead[2544], Enchants.SourceText(Enchants.SourceFor(data, 2544, hood)) },
    { true, "Item: Arcanum of Focus" })
check("item enchants: Zul'Gurub's are one class's each", { warriorHead[2583], mageHead[2583], mageHead[2588] }, { true, nil, true })
check("item enchants: and need level 60", { lowHead[2583], lowHead[2544] }, { nil, true })
check("item enchants: without a class and level, any", Enchants.SourceFor(data, 2583, hood) ~= nil, true)
check("item enchants: why one cannot be used",
    { Enchants.Problem(data, 2583, hood, "WARRIOR", 21), Enchants.Problem(data, 2583, hood, "MAGE", 60), Enchants.Problem(data, 2583, hood, "WARRIOR", 60) },
    { "needs level 60", "not for a Mage", nil })
check("item enchants: an armour kit needs gear of its item level",
    { Enchants.Problem(data, 8487, leatherPants), Enchants.Problem(data, 8481, leatherPants), Enchants.SourceFor(data, 8487, leatherPants) },
    { "needs an item of item level 25 or higher", nil, nil })
local mageList = { name = "Mage", class = "MAGE", level = 60, slots = { head = { { id = 900090, enchant = 2583 } } } }
check("item enchants: a list's enchant its class cannot use does not count",
    { Lists.EnchantProblem(data, mageList.slots.head[1], mageList), select(3, Lists.Totals(data, mageList, twinkWeights)), select(4, Lists.Totals(data, mageList, twinkWeights)) },
    { "not for a Mage", 1, 0 })
check("item enchants: and cannot be planned", select(2, Lists.SetEnchant(data, mageList, "head", 1, 2583)),
    "Defense +7/Stamina +10/Block Value +15 cannot go on Cloth Hood: not for a Mage.")
check("item enchants: one it can", { Lists.SetEnchant(data, mageList, "head", 1, 2588) }, { true, "Planned Healing and Spell Damage +18/Spell Hit +1% on Cloth Hood." })
check("item enchants: counted", select(4, Lists.Totals(data, mageList, twinkWeights)), 1)
data.items[900090] = nil
check("set enchant: refused where it cannot go", { Lists.SetEnchant(data, twink, "rings", 1, 1885) }, { false, "That item is no longer on the list." })
check("set enchant: refused on the wrong item", select(2, Lists.SetEnchant(data, twink, "finger", 1, 1885)), "Strength +9 cannot go on Unique Band.")
check("take off an enchant that is not there", select(2, Lists.SetEnchant(data, twink, "wrist", 1, nil)),
    ns.Stats.Name(data, data.items[15331], wristBest) .. " has no enchant.")

local statsBefore, powerBefore = Lists.Totals(data, twink, twinkWeights)
local function withData(menu, d)
    return find(menu.entries, function(e) return e.data == d end)
end
listRows = T.render(L.list)
listRows[2]:Click("RightButton")
local enchantSub = T.entry(T.lastMenu, "Enchant")
check("enchant menu: on the item's menu, before Remove", { T.texts(T.lastMenu)[3], T.texts(T.lastMenu)[4] }, { "Enchant", "Remove from the list" })
check("enchant menu: none chosen, then the strongest", { enchantSub.entries[1].text, enchantSub.entries[1].isSelected(), enchantSub.entries[2].data },
    { "No enchant", true, wristEnchants[1].id })
check("enchant menu: each says its power", plain(withData(enchantSub, 1885).text), ("Strength +9  (power %s)"):format(ns.Format.Number(UI.Rows.Round(twinkWeights.str * 9))))
check("enchant menu: ends with enchanting every pick", T.texts(enchantSub)[#enchantSub.entries], "The strongest enchant on every pick that has none")
withData(enchantSub, 1885).setSelected(1885)
check("enchant: planned on the pick", twink.slots.wrist[1].enchant, 1885)
check("enchant: the window says so", plain(L.status:GetText()), ("Planned Strength +9 on %s."):format(ns.Stats.Name(data, data.items[15331], wristBest)))
local statsAfter, powerAfter, _, enchanted = Lists.Totals(data, twink, twinkWeights)
check("enchant: in the totals", { (statsAfter.str or 0) - (statsBefore.str or 0), UI.Rows.Round(powerAfter - powerBefore), enchanted },
    { 9, UI.Rows.Round(twinkWeights.str * 9), 1 })
check("enchant: the totals line counts it", plain(L.totals:GetText()):match("^Total power [%d%.]+ from 3 picks and 1 enchant%.") ~= nil, true)
listRows = T.render(L.list)
check("enchant: on the row, after pick", plain(listRows[2].detail:GetText()):find("^pick  ·  Strength %+9  ·  ") ~= nil, true)
GameTooltip._lines = {}
UI.Rows.OnEnter(listRows[2])
check("enchant: in the row's tooltip", { find(GameTooltip._lines, function(l) return l == ("Enchant: Strength +9, power %s"):format(ns.Format.Number(UI.Rows.Round(twinkWeights.str * 9))) end) ~= nil,
    find(GameTooltip._lines, function(l) return l == "  Enchanting: Enchant Bracer - Superior Strength" end) ~= nil }, { true, true })
listRows[2]:Click("RightButton")
check("enchant menu: names the enchant, and it is chosen", { T.texts(T.lastMenu)[3], withData(T.entry(T.lastMenu, "Enchant: Strength +9"), 1885).isSelected() },
    { "Enchant: Strength +9", true })
T.choose(T.lastMenu, "Move down")
check("enchant: moves with its item", { twink.slots.wrist[1].enchant, twink.slots.wrist[2].enchant }, { nil, 1885 })
check("enchant: an alternative's enchant is not counted", select(4, Lists.Totals(data, twink, twinkWeights)), 0)
twink.slots.wrist[2].enchant = 2564 -- Agility +15 goes on gloves and weapons, not on bracers
check("enchant that cannot go on its item: why", Lists.EnchantProblem(data, twink.slots.wrist[2]), "cannot go on this item")
twink.slots.wrist[2].enchant = 4
check("enchant the database lacks: why", Lists.EnchantProblem(data, twink.slots.wrist[2]), "not in this database")
twink.slots.wrist[1].enchant = 2564
L.Refresh()
listRows = T.render(L.list)
check("enchant that cannot go on its item: red on the row, not counted",
    { plain(listRows[2].detail:GetText()):find("Agility +15: cannot go on this item", 1, true) ~= nil, select(4, Lists.Totals(data, twink, twinkWeights)) }, { true, 0 })
twink.slots.wrist[1].enchant, twink.slots.wrist[2].enchant = nil, nil
listRows[2]:Click("RightButton")
T.choose(T.entry(T.lastMenu, "Enchant"), "The strongest enchant on every pick that has none")
check("enchant every pick: the strongest that adds power", { twink.slots.wrist[1].enchant, twink.slots.wrist[2].enchant }, { wristEnchants[1].id, nil })
check("enchant every pick: the window says how many", plain(L.status:GetText()):match("^Planned enchants on %d picks? of 19 Twink%.$") ~= nil, true)
-- The ring takes no enchant, and the shield is behind a two-hander, so it does not count.
check("enchant every pick: only counted picks with an enchant that fits and adds power",
    { twink.slots.finger[1].enchant, twink.slots.offhand[1].enchant }, { nil, nil })
listRows = T.render(L.list)
listRows[2]:Click("RightButton")
T.choose(T.entry(T.lastMenu, "Enchant: " .. Enchants.Text(data, wristEnchants[1].id)), "No enchant")
check("enchant: taken off", twink.slots.wrist[1].enchant, nil)
twink.slots.offhand[1].enchant = nil
L.Refresh()

-- An item the database no longer has can still be removed.
twink.slots.head = { { id = 1 } }
L.Refresh()
local missing = find(L.elements, function(e) return e.kind == "note" and e.listEntry end)
check("missing item: a note", plain(missing and missing.text), "Item 1 is not in this database. Right-click to remove it.")
listRows = T.render(L.list)
find(listRows, function(r) return r.element == missing end):Click("RightButton")
T.choose(T.lastMenu, "Remove from the list")
check("missing item removed", twink.slots.head, nil)

-- Find by name, then put a result on the list.
check("clear: greyed with nothing to clear", L.clearButton:IsEnabled(), false)
T.type(L.findBox, "lionheart")
check("clear: usable once something is typed", L.clearButton:IsEnabled(), true)
check("find waits for a pause in typing", L.findText, "")
T.runTimers()
check("find: results", { plain(L.elements[1].text), L.elements[2].result.id }, { "2 items. Right-click one to put it on a list.", 12640 })
listRows = T.render(L.list)
listRows[2]:Click("RightButton")
T.choose(T.lastMenu, "On 19 Twink")
check("found item put on the list", twink.slots.head[1].id, 12640)
T.type(L.findBox, "no such thing")
T.runTimers()
check("find: nothing", plain(L.elements[1].text), "No item's name holds \"no such thing\".")
L.clearButton:Click()
check("clear: the list again", { L.findBox:GetText(), L.elements[1].title }, { "", "Head" })
check("clear: greyed again", L.clearButton:IsEnabled(), false)

-- Buttons: new and rename in the name box, delete (twice), copy.
local function activeName() return select(2, Lists.Active()).name end
L.newButton:Click()
check("new: called New list, the name box open to name it",
    { activeName(), L.renameBox:IsShown(), T.focus == L.renameBox, L.renameBox:GetText(), L.renameButton:GetText() },
    { "New list", true, true, "New list", "Save" })
check("new: for the main window's search", { select(2, Lists.Active()).level, select(2, Lists.Active()).class }, { 60, "WARRIOR" })
T.press("ESCAPE")
check("escape keeps the name and closes the box", { activeName(), L.renameBox:IsShown(), L.listDrop:IsShown(), L.renameButton:GetText() },
    { "New list", false, true, "Rename" })
L.renameButton:Click()
check("rename opens the name box", { L.renameBox:IsShown(), T.focus == L.renameBox, L.renameBox:GetText() }, { true, true, "New list" })
T.type(L.renameBox, "19 Twink")
L.renameButton:Click()
check("rename refused: says why, the box stays open", { plain(L.status:GetText()), L.renameBox:IsShown(), activeName() },
    { "There is already a list called 19 Twink.", true, "New list" })
T.type(L.renameBox, "Spare")
T.press("ENTER")
check("enter saves the name", { activeName(), L.renameBox:IsShown() }, { "Spare", false })
L.deleteButton:Click()
check("delete asks first", { L.deleteButton:GetText(), Lists.Get(Lists.Active()) ~= nil }, { "Sure?", true })
L.deleteButton:Click()
check("deleted: the first list by name is shown", { activeName(), L.frame._title, L.deleteButton:GetText() },
    { "19 Twink", "Gear list: 19 Twink", "Delete" })
L.copyButton:Click()
check("copy: chosen, the name box open to name it", { activeName(), L.renameBox:IsShown(), L.renameBox:GetText() },
    { "19 Twink copy", true, "19 Twink copy" })
T.press("ESCAPE")

-- The weights window shows the weights of whichever window's edit button opened it.
L.settingsRow.editWeights:Click()
check("the list's edit button: the list's weights", { UI.Weights.frame:IsShown(), UI.Weights.frame._title, UI.Weights.target == Lists.Active() },
    { true, "Stat weights: 19 Twink copy", true })
local copyList = select(2, Lists.Active())
T.type(UI.Weights.rows.str.box, "3")
T.press("ENTER")
check("a weight typed goes on the list", { copyList.weights.str, search.weights }, { 3, nil })
UI.Main.editWeightsButton:Click()
check("the main window's edit button: the search's weights", { UI.Weights.frame:IsShown(), UI.Weights.frame._title, UI.Weights.target },
    { true, "Stat weights", nil })
check("its boxes show the search's weights", UI.Weights.rows.str.box:GetText(), "1")
UI.Main.editWeightsButton:Click()
check("clicked again, it closes", UI.Weights.frame:IsShown(), false)
L.settingsRow.editWeights:Click()
Lists.Delete(Lists.Active())
L.Refresh()
UI.Weights.Refresh()
check("its list deleted: the weights window closes", { UI.Weights.frame:IsShown(), UI.Weights.target }, { false, nil })

-- ------------------------------------------------------------------ fill with the best
local function res(id, power, ignored) return { id = id, item = data.items[id], power = power, ignored = ignored } end
local filled = { name = "Fill", slots = {} }
local n = Lists.FillBest(data, filled, {
    head = { res(12640, 5) }, finger = { res(900001, 4), res(900002, 3) }, wrist = { res(15331, 1, true) },
    twohand = { res(900003, 30) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) },
})
check("fill: head, two rings, and the two-hander beats the pair", { n, filled.slots.head[1].id, #filled.slots.finger,
    filled.slots.mainhand[1].id, filled.slots.offhand, filled.slots.wrist }, { 4, 12640, 2, 900003, nil, nil })
filled = { name = "Fill", slots = {} }
Lists.FillBest(data, filled, { twohand = { res(900003, 20) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) } })
check("fill: the pair beats the two-hander", { filled.slots.mainhand[1].id, filled.slots.offhand[1].id }, { 900004, 900005 })
filled = { name = "Fill", slots = { head = { { id = 900006 } }, finger = { { id = 900002 } } } }
n = Lists.FillBest(data, filled, { head = { res(12640, 5) }, finger = { res(900001, 4), res(900002, 3) } })
check("fill: a slot with its pick keeps it; a second ring goes in", { n, #filled.slots.head, filled.slots.head[1].id, filled.slots.finger[2].id },
    { 1, 1, 900006, 900001 })
filled = { name = "Fill", slots = { mainhand = { { id = 900003 } } } }
Lists.FillBest(data, filled, { shield = { res(900005, 15) } })
check("fill: no off hand behind a two-hander", filled.slots.offhand, nil)

-- ------------------------------------------------------------------ drag and drop
T.choose(T.menuOf(L.listDrop), "19 Twink")
L.Show()
L.NewList("Drag test")
local dragList = select(2, Lists.Active())
check("drag test list made at level 60", dragList.level, 60)
local rows2 = T.render(UI.Main.list)
local helm = itemRow(rows2, 12640)
helm._scripts.OnDragStart(helm)
check("drag: a copy of the row follows the mouse", { UI.Drag.ghost:IsShown(), plain(UI.Drag.ghost.text:GetText()) },
    { true, ns.Stats.Name(data, data.items[12640]) })
check("drag: the list window shows where to let go", { L.dropOverlay:IsShown(), plain(L.dropOverlay.text:GetText()) },
    { true, "Let go here to put it on Drag test." })
check("drag: no tooltips while dragging", (function() GameTooltip._lines = {} UI.Rows.OnEnter(helm) return #GameTooltip._lines end)(), 0)
T.hover(main)
helm._scripts.OnDragStop(helm)
check("drag: let go somewhere else, nothing happens", { dragList.slots.head, UI.Drag.ghost:IsShown(), L.dropOverlay:IsShown() }, { nil, false, false })
helm._scripts.OnDragStart(helm)
T.hover(L.frame)
helm._scripts.OnDragStop(helm)
check("drag: let go on the list window", dragList.slots.head and dragList.slots.head[1].id, 12640)
check("drag: says so", plain(L.status:GetText()), ("Added %s to Drag test: Head, pick."):format(ns.Stats.Name(data, data.items[12640])))

-- The drag lasts until the button is let go, wherever the mouse is. The game can end the drag on the row
-- early, once the mouse leaves the main window; with the button still held, that does not count.
local ghost = UI.Drag.ghost
local function frameTick() ghost._scripts.OnUpdate(ghost, 0.016) end
local copyHelm = { kind = "item", slot = "head", result = { id = 900006, item = data.items[900006] } }
local copyRow = { element = copyHelm, _scripts = { OnDragStart = UI.Rows.OnDragStart, OnDragStop = UI.Rows.OnDragStop } }
T.buttons.LeftButton = true
copyRow._scripts.OnDragStart(copyRow)
T.hover(main)
frameTick()
check("held: the copy follows the mouse", { ghost:IsShown(), UI.Drag.Current() == copyHelm }, { true, true })
T.hover()
copyRow._scripts.OnDragStop(copyRow)
frameTick()
check("held: an early end of the drag on the row does not count", { ghost:IsShown(), UI.Drag.Current() == copyHelm, L.dropOverlay:IsShown() },
    { true, true, true })
T.hover(L.frame)
T.buttons.LeftButton = nil
frameTick()
check("let go over the list window, outside the main window: it goes on", { ghost:IsShown(), UI.Drag.Current(), (Lists.Find(dragList, 900006)) },
    { false, nil, "head" })
Lists.RemoveItem(dragList, "head", 900006)

-- Let go anywhere else: nothing happens. The row's own end of the drag, coming later, changes nothing.
T.buttons.LeftButton = true
copyRow._scripts.OnDragStart(copyRow)
T.hover()
T.buttons.LeftButton = nil
frameTick()
copyRow._scripts.OnDragStop(copyRow)
check("let go elsewhere: the drag ends, nothing added", { ghost:IsShown(), L.dropOverlay:IsShown(), (Lists.Find(dragList, 900006)) },
    { false, false, nil })

-- The right button cancels, even over the list window.
T.buttons.LeftButton = true
copyRow._scripts.OnDragStart(copyRow)
T.hover(L.frame)
T.buttons.RightButton = true
frameTick()
check("right button: cancelled", { ghost:IsShown(), UI.Drag.Current(), L.dropOverlay:IsShown() }, { false, nil, false })
T.buttons.LeftButton, T.buttons.RightButton = nil, nil
frameTick()
check("cancelled: nothing added when the button is let go", (Lists.Find(dragList, 900006)), nil)

-- Let go on a row: the item takes that row's place.
Lists.Add(data, dragList, "wrist", 15331, otherBonus)
UI.Main.Refresh()
rows2 = T.render(UI.Main.list)
local listRows2 = T.render(L.list)
local function listRow(slot, index)
    return (find(listRows2, function(r) local e = r.element.listEntry return r.element.kind == "item" and e and e.slot == slot and e.index == index end))
end
local wristMain = itemRow(rows2, 15331)
local draggedBonus = wristMain.element.result.bonus
wristMain._scripts.OnDragStart(wristMain)
T.hover(L.frame, listRow("wrist", 1))
wristMain._scripts.OnDragStop(wristMain)
check("drag: let go on the pick, it becomes the pick", { dragList.slots.wrist[1].bonus, dragList.slots.wrist[2].bonus }, { draggedBonus, otherBonus })

-- Rows of the list can be dragged to reorder them.
L.Refresh()
listRows2 = T.render(L.list)
local second = listRow("wrist", 2)
second._scripts.OnDragStart(second)
check("reorder: no overlay", L.dropOverlay:IsShown(), false)
T.hover(L.frame, listRow("wrist", 1))
second._scripts.OnDragStop(second)
check("reorder: moved up", dragList.slots.wrist[1].bonus, otherBonus)

-- A list with a class that cannot use the item refuses it, and says so.
Profile.Set("class", "MAGE", Lists.Active())
L.Refresh()
helm = itemRow(T.render(UI.Main.list), 12640)
helm._scripts.OnDragStart(helm)
T.hover(L.frame)
helm._scripts.OnDragStop(helm)
check("a list for a mage refuses a plate helm", { dragList.slots.head and #dragList.slots.head, plain(L.status:GetText()) },
    { 1, ("A Mage cannot use %s, so it cannot go on Drag test."):format(ns.Stats.Name(data, data.items[12640])) })
Profile.Set("class", "WARRIOR", Lists.Active())

-- With no list at all, the window says how to make one, and letting go makes one.
for _, e in ipairs(Lists.All()) do Lists.Delete(e.id) end
L.Refresh()
check("no lists: the window says how to make one", { Lists.Active(), L.frame._title, L.renameButton:IsEnabled(), L.settingsRow.levelBox:GetText(), plain(L.elements[1].text) },
    { nil, "Gear lists", false, "", "No gear list yet. Click New to make one for the main window's class, level and faction, or Import one." })
check("no lists: the menu offers a new one and an import", T.texts(T.menuOf(L.listDrop)), { "New list", "Import a list..." })
check("fill: needs a list", L.fillButton:IsEnabled(), false)
rows2 = T.render(UI.Main.list)
local wristNone = itemRow(rows2, 15331)
wristNone._scripts.OnDragStart(wristNone)
check("no list: says a new one will be made", plain(L.dropOverlay.text:GetText()), "Let go here to make a new list with it.")
T.hover(L.frame)
wristNone._scripts.OnDragStop(wristNone)
local _, made = Lists.Active()
check("no list: a new list with it", { made and made.name, made and made.slots.wrist[1].id }, { "New list", 15331 })

-- Items from the bags, on the game's cursor.
T.cursor = { "item", 15331, ("|cff1eff00|Hitem:15331::::::::60::::1:%d:::|h[x]|h|r"):format(third) }
L.frame._scripts.OnReceiveDrag(L.frame)
check("from the bags: on the list with its suffix, cursor emptied", { T.cursor, (Lists.Find(made, 15331, third)) }, { nil, "wrist" })
T.cursor = { "item", 1, "|cffffffff|Hitem:1::::::::60:::::|h[x]|h|r" }
L.frame._scripts.OnReceiveDrag(L.frame)
check("from the bags: an item the database does not have", { T.cursor, plain(L.status:GetText()) }, { nil, "That item is not in the database." })
L.Refresh()
listRows2 = T.render(L.list)
T.cursor = { "item", 12640, "|cffa335ee|Hitem:12640::::::::60:::::|h[Lionheart Helm]|h|r" }
listRow("wrist", 1):Click("LeftButton")
check("from the bags: clicked on a row of another slot, it goes in its own", { T.cursor, (Lists.Find(made, 12640)) }, { nil, "head" })

-- The fill button uses the list's own class, level and faction (60 here), whatever the main window searches for.
Profile.Set("level", 19)
UI.Main.Refresh()
L.fillButton:Click()
check("fill button: rings added", made.slots.finger and #made.slots.finger, 2)
check("fill button: says so", plain(L.status:GetText()):match("^Put %d+ items? on New list%. Slots that had items keep them%.$") ~= nil, true)
check("fill button: the head keeps its pick", { #made.slots.head, made.slots.head[1].id }, { 1, 12640 })
L.fillButton:Click()
check("fill button: again, nothing to add", plain(L.status:GetText()), "Nothing to add: every slot has its picks, or nothing fits the list's settings.")
Profile.Set("level", 60)
UI.Main.Refresh()

-- ------------------------------------------------------------------ the Character tab
local Doll = UI.Doll
check("best weapons: a two-hander, or a pair", (function()
    local m, o, two = Lists.BestWeapons({ twohand = { res(900003, 30) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) } })
    local m2, o2, two2 = Lists.BestWeapons({ twohand = { res(900003, 20) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) } })
    return { m.id, o, two, m2.id, o2.id, two2 }
end)(), { 900003, nil, true, 900004, 900005, false })

-- The main list's "Two-hander or a pair?": a header with the answer, then a row for each way to fill the hands.
local Rows = UI.Rows
local function choiceOf(results)
    local c = UI.Main.WeaponChoice(results)
    if not c then return nil end
    local out = { plain(c[1].title), plain(c[1].info) }
    for i = 2, 3 do
        local e = c[i]
        local ids = {}
        for j, r in ipairs(e.results) do ids[j] = r.id end
        out[#out + 1] = { e.kind, table.concat(ids, "+"), plain(e.detail), Rows.Round(e.power), e.best }
    end
    return out
end
check("weapon choice: the two-hander has more", choiceOf({ twohand = { res(900003, 30) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) } }), {
    "Two-hander or a pair?", "The two-hander has 5 more power.",
    { "choice", "900003", "The best two-hander", 30, true },
    { "choice", "900004+900005", "The best pair: one-hander 10 + shield 15", 25, false },
})
check("weapon choice: the pair has more", choiceOf({ twohand = { res(900003, 20) }, onehand = { res(900004, 10) }, shield = { res(900005, 15) } }), {
    "Two-hander or a pair?", "The pair has 5 more power.",
    { "choice", "900003", "The best two-hander", 20, false },
    { "choice", "900004+900005", "The best pair: one-hander 10 + shield 15", 25, true },
})
check("weapon choice: the same power, and nothing for the off hand",
    choiceOf({ twohand = { res(900003, 12.31) }, mainhand = { res(900004, 12.34) } }), {
    "Two-hander or a pair?", "Both have the same power.",
    { "choice", "900003", "The best two-hander", 12.3, false },
    { "choice", "900004", "The best pair: one-hander 12.3, nothing for the off hand", 12.3, false },
})
check("weapon choice: none without both kinds, ignored items skipped", {
    UI.Main.WeaponChoice({ twohand = { res(900003, 30) }, shield = { res(900005, 15) } }),
    UI.Main.WeaponChoice({ twohand = { res(900003, 30, true) }, onehand = { res(900004, 10) } }),
}, {})
local choiceResults = {}
for _, slot in ipairs(ns.SLOT_ORDER) do choiceResults[slot] = {} end
choiceResults.head, choiceResults.twohand, choiceResults.onehand, choiceResults.shield =
    { res(12640, 5) }, { res(900003, 30) }, { res(900004, 10) }, { res(900005, 15) }
local choiceElements = UI.Main.Elements(data, UI.Main.query, choiceResults)
check("weapon choice: before the first weapon group, once", {
    choiceElements[3].kind, choiceElements[3].title, choiceElements[4].kind, choiceElements[5].kind,
    choiceElements[6].kind, choiceElements[6].slot, #choiceElements,
}, { "header", "Two-hander or a pair?", "choice", "choice", "header", "twohand", 11 })

-- How the rows look: icons, names joined by "+", "better" under the stronger, and the explanation on hover.
local choiceRows = {}
for i = 3, 5 do
    choiceRows[i] = T.new("Button")
    Rows.Init(choiceRows[i], choiceElements[i])
end
local headerRow, twoRow, pairRow = choiceRows[3], choiceRows[4], choiceRows[5]
check("weapon choice header: the answer, no Show all button",
    { plain(headerRow.title:GetText()), plain(headerRow.wearing:GetText()), headerRow.more:IsShown(), headerRow.band:IsShown() },
    { "Two-hander or a pair?", "The two-hander has 5 more power.", false, true })
check("weapon choice rows: names, details, power, better", {
    plain(twoRow.name:GetText()), plain(twoRow.detail:GetText()), twoRow.power:GetText(), plain(twoRow.diff:GetText()),
    plain(pairRow.name:GetText()), plain(pairRow.detail:GetText()), pairRow.power:GetText(), plain(pairRow.diff:GetText()),
}, { "Big Sword", "The best two-hander", "30", "better", "Unique Dagger + Wall", "The best pair: one-hander 10 + shield 15", "25", "" })
check("weapon choice rows: a second icon for the pair only, no tick",
    { twoRow.icon:IsShown(), twoRow.icon2:IsShown(), pairRow.icon2:IsShown(), pairRow.tick:IsShown(), pairRow.highlight:IsShown() },
    { true, false, true, false, true })
-- A row recycled from a pair to an item puts the name back beside the first icon, without the second.
Rows.Init(pairRow, { kind = "item", slot = "shield", result = res(900005, 15) })
local namePoint = pairRow.name._points[#pairRow.name._points]
check("recycled into an item row: one icon, the name beside it", { pairRow.icon2:IsShown(), namePoint[1], namePoint[2] == pairRow.icon },
    { false, "TOPLEFT", true })
Rows.Init(pairRow, choiceElements[5])
GameTooltip._lines = {}
pairRow._scripts.OnEnter(pairRow)
check("weapon choice tooltip: each item, together, why", { plain(GameTooltip._text), plain(GameTooltip._lines[1]), plain(GameTooltip._lines[2]),
    GameTooltip._lines[3], GameTooltip._lines[4] == UI.Main.WEAPON_EXPLAIN, GameTooltip._lines[5] },
    { "The best pair", "Unique Dagger: power 10", "Wall: power 15", "Together: power 25", true,
      "Shift-click to link them, Ctrl-click to try them on." })
GameTooltip._lines, GameTooltip._text = {}, nil
headerRow._scripts.OnEnter(headerRow)
check("weapon choice header tooltip: the explanation", { GameTooltip._text, GameTooltip._lines[1] == UI.Main.WEAPON_EXPLAIN },
    { "Two-hander or a pair?", true })
T.modifier, T.handled = "DRESSUP", {}
T.loaded[900004] = nil
pairRow:Click("LeftButton")
check("weapon choice: ctrl-click waits until both items are loaded", { #T.handled, T.printed[#T.printed]:find("still loading") ~= nil }, { 0, true })
T.loaded[900004], T.loaded[900005] = true, true
pairRow:Click("LeftButton")
check("weapon choice: ctrl-click tries on both", #T.handled, 2)
T.modifier, T.handled = nil, {}
local menuBefore = T.lastMenu
pairRow:Click("RightButton")
check("weapon choice: no right-click menu", T.lastMenu == menuBefore, true)

UI.Main.tabs[2]:Click()
check("character tab: chosen and remembered", { UI.Main.View(), ns.db.view, Doll.frame:IsShown(), UI.Main.list:IsShown() },
    { "doll", "doll", true, false })
check("character tab: status", plain(UI.Main.status:GetText()):match("^%d+ items fit %(%d+ ms%)%. Click a slot to see all of its items%.") ~= nil, true)
check("character tab: 7 slots left, 8 right, 3 weapons", { #Doll.LEFT, #Doll.RIGHT, #Doll.WEAPONS, #Doll.buttons }, { 7, 8, 3, 18 })

local results = UI.Main.results
local function shows(key)
    local b = Doll.Button(key)
    return b.element and b.element.result.id or nil
end
local function idOf(r) return r and r.id or nil end
check("slots show the best item", { shows("head"), shows("wrist") },
    { idOf(Lists.Usable(results, "head")[1]), idOf(Lists.Usable(results, "wrist")[1]) })
check("two rings: the best and the second best", { shows("finger1"), shows("finger2"), #Lists.Usable(results, "finger") >= 2 },
    { idOf(Lists.Usable(results, "finger")[1]), idOf(Lists.Usable(results, "finger")[2]), true })
local bestMain, bestOff, isTwo = Lists.BestWeapons(results)
check("weapons as the best-weapons rule picks them", { shows("mainhand"), shows("offhand"), Doll.Button("offhand").why },
    { idOf(bestMain), idOf(bestOff), isTwo and "The main hand is a two-hander." or nil })
check("an empty slot shows the empty picture", { shows("shirt"), Doll.Button("shirt").icon._texture }, { nil, "Interface\\PaperDoll\\UI-Backpack-EmptySlot" })

-- Clicking a slot lists its items in the middle.
check("chest listed first", Doll.selected, "chest")
Doll.Button("wrist"):Click("LeftButton")
check("wrist chosen", { Doll.selected, Doll.Button("wrist").selected:IsShown(), Doll.Button("chest").selected:IsShown() }, { "wrist", true, false })
check("the middle lists every wrist item", { Doll.elements[1].kind, Doll.elements[1].slot, #Doll.elements - 1 }, { "header", "wrist", #results.wrist })
Doll.Button("mainhand"):Click("LeftButton")
local groups = {}
for _, e in ipairs(Doll.elements) do
    if e.kind == "header" then groups[#groups + 1] = e.slot end
end
local expected = {}
for _, g in ipairs({ "twohand", "onehand", "mainhand" }) do
    if #results[g] > 0 then expected[#expected + 1] = g end
end
check("main hand lists each kind of weapon", groups, expected)
Doll.Button("shirt"):Click("LeftButton")
check("nothing fits the shirt", { Doll.elements[1].title, Doll.elements[2].text }, { "Shirt", "Nothing fits this slot for these filters." })
UI.Main.Refresh()
check("a new search keeps the slot", Doll.selected, "shirt")

-- Tooltips, the menu and dragging, as on a row.
GameTooltip._lines = {}
Doll.Button("shirt")._scripts.OnEnter(Doll.Button("shirt"))
check("empty slot tooltip", GameTooltip._lines, { "Shirt", "Nothing fits this slot for these filters." })
Doll.Button("wrist")._scripts.OnEnter(Doll.Button("wrist"))
check("item tooltip ends with the click hint", GameTooltip._lines[#GameTooltip._lines], "Click to list every item for wrist.")
Doll.Button("head"):Click("RightButton")
check("right-click: the item's menu", T.lastMenu.entries[1].text, ns.Stats.Name(data, data.items[shows("head")]))
check("right-click does not choose the slot", Doll.selected, "shirt")
L.Show()
L.NewList("Doll test")
local dollList = select(2, Lists.Active())
local headButton = Doll.Button("head")
local headID = shows("head")
headButton._scripts.OnDragStart(headButton)
T.hover(L.frame)
headButton._scripts.OnDragStop(headButton)
check("drag a slot onto the gear list window", dollList.slots.head and dollList.slots.head[1].id, headID)

-- Ignored items are passed over, even while shown.
Profile.SetIgnored(headID, true)
Profile.Set("showIgnored", true)
UI.Main.Refresh()
check("an ignored item is not shown in its slot", shows("head") ~= headID, true)
Profile.SetIgnored(headID, false)
Profile.Set("showIgnored", false)

UI.Main.tabs[1]:Click()
check("back to by slot", { UI.Main.View(), ns.db.view, Doll.frame:IsShown(), UI.Main.list:IsShown() }, { "slots", nil, false, true })
check("by slot status", plain(UI.Main.status:GetText()):match("^%d+ items fit, best 3 per slot") ~= nil, true)

-- Closing the main window closes the list window.
L.Show()
main:Hide()
check("list window closes with the main window", L.frame:IsShown(), false)
check("closed: the main window's clamp is its own again, the button unlit", { main._clampInsets, UI.Main.showListButton._lit }, { { 0, 0, 0, 0 }, false })
