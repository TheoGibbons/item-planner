-- Tests for ItemPlanner's windows, run outside the game by Addon/tests/run.py with ui_stubs.lua.
-- Called with (ns, T, check): the addon namespace (addon loaded, saved variables made), the stubs' helpers,
-- and check(name, actual, expected). The pretend character is Iva, a level 19 Alliance warrior.

local ns, T, check = ...
local UI, F = ns.UI, ns.F

local function find(elements, test)
    for i, e in ipairs(elements or {}) do
        if test(e) then return e, i end
    end
end
local function header(elements, slot)
    return find(elements, function(e) return e.kind == "header" and e.slot == slot end)
end
local function itemRow(rows, id)
    for _, row in ipairs(rows) do
        local e = row.element
        if e.kind == "item" and e.result.id == id then return row end
    end
end
local function plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H[^|]*|h", ""):gsub("|h", ""))
end
local function ids(list)
    local out = {}
    for i, r in ipairs(list or {}) do out[i] = r.id end
    return out
end
local search = function() return ns.db.chars.Iva.search end

-- ------------------------------------------------------------------ minimap button and opening
check("no minimap button before login", _G.ItemPlannerMinimapButton, nil)
T.fire("PLAYER_LOGIN")
local button = _G.ItemPlannerMinimapButton
check("minimap button made at login", button ~= nil and button:IsShown(), true)
check("addon compartment function", type(ItemPlanner_OnAddonCompartmentClick), "function")
check("data not loaded before the window opens", ns.data, nil)

-- A missing database says so in the window instead of failing.
local realData = ItemPlannerData
ItemPlannerData = nil
button:Click("LeftButton")
local main = _G.ItemPlannerFrame
check("click opens the window", main ~= nil and main:IsShown(), true)
check("missing database explained", UI.Main.elements == nil and plain(UI.Main.list._provider.items[1].text):find("not installed") ~= nil, true)
button:Click("LeftButton")
check("click again closes", main:IsShown(), false)
ItemPlannerData = realData

SlashCmdList.ITEMPLANNER("")
check("/ip opens the window", main:IsShown(), true)
check("data loads on first open", ns.data ~= nil, true)
check("escape closes the window", find(UISpecialFrames, function(n) return n == "ItemPlannerFrame" end), "ItemPlannerFrame")
check("level box shows the character's level", UI.Main.levelBox:GetText(), "19")
check("status line", plain(UI.Main.status:GetText()):match("^%d+ items fit, best 3 per slot %(%d+ ms%)%.") ~= nil, true)
check("header: gear list button, icons for weights and the filter", { UI.Main.showListButton:GetText(),
    tostring(UI.Main.editWeightsButton.icon._texture):match("Media\\(%w+)%.tga$"), tostring(UI.Main.filterButton.icon._texture):match("Media\\(%w+)%.tga$") },
    { "Gear list", "Edit", "Filter" })
check("icons tinted gold", UI.Main.filterButton.icon._color, { 1, 0.82, 0 })
check("filter button at the right end of the row", { UI.Main.filterButton._points[1][1], UI.Main.filterButton._points[1][2] == UI.Main.frame, UI.Main.filterButton._points[1][3] },
    { "RIGHT", true, "TOPRIGHT" })
check("portrait right after the edit-weights button", { UI.Main.resetButton._points[1][2] == UI.Main.editWeightsButton, UI.Main.resetButton._points[1][3] }, { true, "RIGHT" })
local function anchorOf(f) local p = f._points[1] return { p[1], p[2] == main, p[3], p[4], p[5] } end
check("gear list button hangs below the window, at the right", anchorOf(UI.Main.showListButton), { "TOPRIGHT", true, "BOTTOMRIGHT", -12, -2 })
check("gear list button is not one of the tabs", #UI.Main.tabs, 2)
check("status line along the bottom", anchorOf(UI.Main.status), { "BOTTOMLEFT", true, "BOTTOMLEFT", 14, 9 })
check("tabs: By slot and Character, By slot first", { #UI.Main.tabs, UI.Main.tabs[1]:GetText(), UI.Main.tabs[2]:GetText(), UI.Main.View() },
    { 2, "By slot", "Character", "slots" })
check("by slot: the list shows, the character tab does not", { UI.Main.list:IsShown(), UI.Doll.frame:IsShown() }, { true, false })

-- ------------------------------------------------------------------ the order of the slots
local sortButton = UI.Main.sortButton
check("sort button: its icon, left of the filter", { tostring(sortButton.icon._texture):match("Media\\(%w+)%.tga$"), sortButton._points[1][1],
    sortButton._points[1][2] == UI.Main.filterButton, sortButton._points[1][3], sortButton:IsEnabled() }, { "Sort", "RIGHT", true, "LEFT", true })
sortButton:Click()
local function sortMenu()
    local out = {}
    for i, e in ipairs(T.lastMenu.entries) do
        out[i] = e.isSelected and { e.text, e.isSelected() and true or false } or e.text
    end
    return out
end
check("sort menu: two orders, the usual one chosen", { sortMenu(), UI.Main.Sort(), ns.db.sort },
    { { "Order the slots by", { "Default order (head to feet, then weapons)", true }, { "Biggest upgrade first", false } }, "slot", nil })
-- Results made by hand, with nothing worn but a helmet: the power of each slot's items says what it gains.
local anyItem = ns.data.items[15331]
local function fake(power, ignored)
    return { id = 15331, item = anyItem, power = power, ignored = ignored or false }
end
local made = {}
for _, slot in ipairs(ns.SLOT_ORDER) do made[slot] = {} end
made.head = { fake(1) }                     -- less than the helmet worn: a loss
made.neck = { fake(30), fake(5) }
made.wrist = { fake(30) }                   -- as much as the neck: the usual order between them
made.legs = { fake(99, true), fake(20) }    -- the best is ignored: the next one counts
made.feet = { fake(50, true) }              -- only an ignored item: nothing to gain
made.trinket = { fake(500) }                -- listed by item level: its rows show no gain
made.twohand = { fake(40) }
made.onehand = { fake(25) }
T.inventory[1] = "|cffa335ee|Hitem:12640::::::::60:::::|h[Lionheart Helm]|h|r"
local function headers(sort)
    local out = {}
    for _, e in ipairs((UI.Main.Elements(ns.data, UI.Main.query, made, sort))) do
        if e.kind == "header" then out[#out + 1] = e.slot or e.title end
    end
    return out
end
local usual = { "head", "neck", "wrist", "legs", "feet", "trinket", "Two-hander or a pair?", "twohand", "onehand" }
check("order: the usual one, head to weapons", { headers(), headers("slot") }, { usual, usual })
check("order: the biggest upgrade first, a loss after the gains, and the slots with no gain to show last",
    headers("upgrade"), { "Two-hander or a pair?", "twohand", "neck", "wrist", "onehand", "legs", "head", "feet", "trinket" })
local helmet = ns.Equipped.ForSlot(ns.data, "head", UI.Main.query.weights)
check("order: what a slot gains is what its first row shows", { UI.Main.Gain("head", made.head, helmet) < 0, UI.Main.Gain("head", made.head, helmet) == 1 - helmet.power,
    UI.Main.Gain("neck", made.neck, nil), UI.Main.Gain("legs", made.legs, { power = 5 }), UI.Main.Gain("feet", made.feet, nil), UI.Main.Gain("trinket", made.trinket, nil) },
    { true, true, 30, 15, nil, nil })
made.twohand = {}
check("order: the pair's block goes with the first weapon group there is", headers("upgrade"), { "neck", "wrist", "onehand", "legs", "head", "feet", "trinket" })
T.inventory[1] = nil
-- Chosen in the menu: kept for the account, said in the status line, the list back at its top.
local usualHeaders = {}
for _, e in ipairs(UI.Main.elements) do
    if e.kind == "header" then usualHeaders[#usualHeaders + 1] = e.slot end
end
UI.Main.list:SetScrollPercentage(0.5)
T.choose(T.lastMenu, "Biggest upgrade first")
check("sort menu: the choice is kept, and said along the bottom", { UI.Main.Sort(), ns.db.sort, UI.Main.list._scroll,
    plain(UI.Main.status:GetText()):match("^%d+ items fit, best 3 per slot, biggest upgrade first %(%d+ ms%)%.") ~= nil }, { "upgrade", "upgrade", 0, true })
check("sort menu: the list is in that order", (function()
    local last, seenNone, count = math.huge, false, 0
    for i, e in ipairs(UI.Main.elements) do
        if e.kind == "header" and e.slot then
            count = count + 1
            local gain = UI.Main.Gain(e.slot, UI.Main.results[e.slot], e.equipped)
            if gain == nil then
                seenNone = true
            elseif seenNone or gain > last then
                return "out of order at " .. e.slot
            else
                last = gain
            end
        end
    end
    return count == #usualHeaders
end)(), true)
sortButton:Click()
check("sort menu: the dot moves", sortMenu()[3], { "Biggest upgrade first", true })
UI.Main.SetView("doll")
sortButton:GetScript("OnEnter")(sortButton)
check("sort button: greyed on the Character tab, and says why", { sortButton:IsEnabled(), GameTooltip._lines[#GameTooltip._lines] },
    { false, "The order of the slots in the By slot tab." })
UI.Main.SetView("slots")
sortButton:GetScript("OnEnter")(sortButton)
check("sort button: back on the By slot tab", { sortButton:IsEnabled(), GameTooltip._lines[#GameTooltip._lines] },
    { true, "The order of the slots: the usual one, or the slot with the biggest upgrade first." })
T.choose(T.lastMenu, "Default order (head to feet, then weapons)")
check("sort menu: back to the usual order", { UI.Main.Sort(), ns.db.sort, (function()
    local out = {}
    for _, e in ipairs(UI.Main.elements) do
        if e.kind == "header" then out[#out + 1] = e.slot end
    end
    return out
end)(), plain(UI.Main.status:GetText()):match("^%d+ items fit, best 3 per slot %(%d+ ms%)%.") ~= nil }, { "slot", nil, usualHeaders, true })

UI.Main.filterButton:Click()
local ignoredEntry = T.entry(T.lastMenu, "Ignored items (0)")
check("filter menu: ignored items greyed with none ignored", ignoredEntry ~= nil and ignoredEntry._disabled, true)
check("portrait: the character's face", UI.Main.resetButton.portrait._portrait, "player")
check("portrait greyed: already the character", { UI.Main.resetButton:IsEnabled(), UI.Main.resetButton.portrait._desaturated }, { false, true })
UI.Main.resetButton:GetScript("OnEnter")(UI.Main.resetButton)
check("portrait tooltip: already the character", GameTooltip._lines[#GameTooltip._lines], "The search is for your character: Warrior, Alliance, level 19.")

-- ------------------------------------------------------------------ the list
local elements = UI.Main.elements
local wristHeader = header(elements, "wrist")
check("wrist group at 19", wristHeader ~= nil and wristHeader.count, 1)
check("no head group at 19", header(elements, "head"), nil)
check("no show more for one item", wristHeader and wristHeader.showMore, false)

local rows = T.render(UI.Main.list)
local headRow = rows[select(2, header(elements, "wrist"))]
check("header title", headRow.title:GetText(), "Wrist")
check("header: nothing worn", plain(headRow.wearing:GetText()), "Nothing worn")
check("header button hidden", headRow.more:IsShown(), false)
local wristRow = itemRow(rows, 15331)
check("item row name", plain(wristRow.name:GetText()):find("^Wrangler's Wristbands of the ") ~= nil, true)
local best = UI.Main.results.wrist[1]
check("item row detail", wristRow.detail:GetText(), "lvl 18  ·  BoE  ·  " .. best.item[F.LABEL])
check("item row icon", wristRow.icon._texture, 1000 + 15331)
check("item row power", wristRow.power:GetText(), ns.Format.Number(UI.Rows.Round(best.power)))
check("item row diff against nothing worn", wristRow.diff:GetText(), ns.Format.Diff(UI.Rows.Round(best.power)))
check("header parts hidden on item rows", { wristRow.title:IsShown(), wristRow.icon:IsShown(), wristRow.note:IsShown() }, { false, true, false })
check("estimated level: a profession item says its skill sets the level", {
    UI.Rows.EstimateText({ [F.FLAGS] = ns.FLAG.ESTIMATED + ns.FLAG.REQ_PROF }):find("profession skill", 1, true) ~= nil,
    UI.Rows.EstimateText({ [F.FLAGS] = ns.FLAG.ESTIMATED }),
}, { true, "The level is an estimate: nothing on record says when it can be had." })

-- Hover shows the item with its suffix and the power.
UI.Rows.OnEnter(wristRow)
check("tooltip link", GameTooltip._link, ns.Stats.Link(15331, best.bonus))
check("main window: tooltips open to the right of the row", { GameTooltip._owner == wristRow, GameTooltip._anchor }, { true, "ANCHOR_RIGHT" })
check("tooltip power line", find(GameTooltip._lines, function(l) return plain(l):find("^ItemPlanner: power ") ~= nil end) ~= nil, true)
check("tooltip click hint", find(GameTooltip._lines, function(l) return l == "Shift-click to link it, Ctrl-click to try it on, right-click for more." end) ~= nil, true)

-- ------------------------------------------------------------------ worn gear
local wornWrist = "|cff1eff00|Hitem:15331::::::::19::::1:12721:::|h[Wrangler's Wristbands of the Monkey]|h|r"
T.inventory[9] = wornWrist
T.fire("PLAYER_EQUIPMENT_CHANGED", 9, false)
check("equipment change waits a moment", UI.Main.elements == elements, true)
T.runTimers()
elements = UI.Main.elements
wristHeader = header(elements, "wrist")
local classPreset = ns.Weights.PRESETS.warrior_dps
local wornPower = ns.Score.Of({ armor = 36, agi = 3, sta = 3 }, classPreset)
check("worn power", wristHeader.equipped.power, wornPower)
rows = T.render(UI.Main.list)
headRow = rows[select(2, header(elements, "wrist"))]
check("header shows the worn item", plain(headRow.wearing:GetText()), "Worn: [Wrangler's Wristbands of the Monkey] power " .. ns.Format.Number(UI.Rows.Round(wornPower)))
wristRow = itemRow(rows, 15331)
check("diff against the worn item", wristRow.diff:GetText(), ns.Format.Diff(UI.Rows.Round(best.power - wornPower)))

-- An item the database does not have is scored from the game's own numbers.
local oddHelm = "|cffffffff|Hitem:99999::::::::19:::::|h[Odd Helm]|h|r"
T.gameStats[oddHelm] = { ITEM_MOD_STAMINA_SHORT = 5, RESISTANCE0_NAME = 20, ITEM_MOD_SOMETHING_NEW = 3 }
check("worn item not in the database", (ns.Equipped.StatsOfLink(ns.data, oddHelm)), { sta = 5, armor = 20 })
local oddSword = "|cffffffff|Hitem:99998::::::::19:::::|h[Odd Sword]|h|r"
T.gameStats[oddSword] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12.5 }
T.equipLoc[oddSword] = "INVTYPE_WEAPONMAINHAND"
check("worn weapon not in the database: its kinds from the equip location", (ns.Equipped.StatsOfLink(ns.data, oddSword)),
    { dps = 12.5, dps_mainhand = 12.5, dps_melee = 12.5 })

-- Rings compare with the weaker of the two.
local caster = { int = 1, spi = 0.5, sta = 0.5, sp = 1.2, spelldmg = 1.2, mp5 = 1, crit = 0.6, hit = 0.6 }
T.inventory[11] = "|cff1eff00|Hitem:862::::::::19::::1:13054|h[Runed Ring of Healing]|h|r"
local ring = ns.Equipped.ForSlot(ns.data, "finger", caster)
check("one ring worn: compare with the empty slot", { ring.slotID, ring.power, ring.link }, { 12, 0, nil })
T.inventory[12] = "|cff1eff00|Hitem:862::::::::19:::::|h[Runed Ring]|h|r"
ring = ns.Equipped.ForSlot(ns.data, "finger", caster)
check("two rings worn: the weaker", { ring.slotID, UI.Rows.Round(ring.power) }, { 12, 8.4 })
check("ring header wording", plain(UI.Rows.WearingText("finger", ring)), "Weaker worn: [Runed Ring] power 8.4")
check("ring header, one slot empty", plain(UI.Rows.WearingText("finger", { slotID = 12, power = 0 })), "A slot is empty")
T.inventory[11], T.inventory[12] = nil, nil

-- ------------------------------------------------------------------ class, faction and weights
local classMenu = T.menuOf(UI.Main.dropdowns.class)
check("class menu lists nine classes", #classMenu.entries, 9)
check("class menu ticks the character's class", T.entry(classMenu, "Warrior").isSelected(), true)
T.choose(classMenu, "Mage")
check("class picked", { UI.Main.query.class, UI.Main.query.preset, search().class }, { "MAGE", "mage", "MAGE" })
check("portrait usable once the class differs", { UI.Main.resetButton:IsEnabled(), UI.Main.resetButton.portrait._desaturated }, { true, false })
UI.Main.resetButton:GetScript("OnEnter")(UI.Main.resetButton)
check("portrait tooltip: what it puts back", GameTooltip._lines[#GameTooltip._lines], "Back to your character: Warrior, Alliance, level 19. Weights and filters stay as they are.")
-- The weights menu: the class's own presets by the spec's name, the other classes' in a menu of their own.
local weightsMenu = T.menuOf(UI.Main.dropdowns.weights)
check("weights follow the class", T.entry(weightsMenu, "Mage").isSelected(), true)
check("weights menu for a class with one preset", T.texts(weightsMenu), { "Mage", "Other classes" })
local otherClasses = T.entry(weightsMenu, "Other classes")
check("the other classes' presets, with the class's name", { #otherClasses.entries, otherClasses.entries[1].text, otherClasses.entries[4].text,
    otherClasses.entries[5].text, otherClasses.entries[17].text, T.entry(otherClasses, "Mage") },
    { 17, "Druid: Balance", "Druid: Restoration", "Hunter", "Warrior: Protection", nil })
T.choose(otherClasses, "Druid: Feral Bear")
check("preset picked", { UI.Main.query.preset, search().preset }, { "druid_bear", "druid_bear" })
weightsMenu = T.menuOf(UI.Main.dropdowns.weights)
check("another class's preset in use is listed with the class's own", { T.texts(weightsMenu), T.entry(weightsMenu, "Druid: Feral Bear").isSelected(),
    T.entry(weightsMenu, "Mage").isSelected() }, { { "Mage", "Druid: Feral Bear", "Other classes" }, true, false })
check("and not twice", { #T.entry(weightsMenu, "Other classes").entries, T.entry(T.entry(weightsMenu, "Other classes"), "Druid: Feral Bear") }, { 16, nil })
T.choose(T.menuOf(UI.Main.dropdowns.class), "Druid")
weightsMenu = T.menuOf(UI.Main.dropdowns.weights)
check("weights menu for a class with four", { T.texts(weightsMenu), T.entry(weightsMenu, "Feral Bear").isSelected(), T.entry(weightsMenu, "Feral Cat").isSelected(),
    #T.entry(weightsMenu, "Other classes").entries }, { { "Balance", "Feral Cat", "Feral Bear", "Restoration", "Other classes" }, true, false, 14 })
T.choose(weightsMenu, "Feral Cat")
check("the preset the class starts with is kept as 'follow the class'", { UI.Main.query.preset, search().preset }, { "druid_cat", nil })
T.choose(T.menuOf(UI.Main.dropdowns.class), "Warrior")
T.choose(T.menuOf(UI.Main.dropdowns.weights), "Protection")
check("a spec picked", { UI.Main.query.preset, search().preset }, { "warrior_prot", "warrior_prot" })
check("own class follows the character again", search().class, nil)
check("portrait greyed again", UI.Main.resetButton:IsEnabled(), false)
UI.Main.resetButton:Click()
check("a greyed button does nothing", search().preset, "warrior_prot")

-- Faction: crest and name in the menu, the crest alone when closed; no "either faction" any more.
local ALLIANCE_CREST, HORDE_CREST = "|T236593:16:16|t", "|T236629:16:16|t"
local factionMenu = T.menuOf(UI.Main.dropdowns.faction)
check("faction menu: Alliance and Horde with their crests", T.texts(factionMenu), { ALLIANCE_CREST .. " Alliance", HORDE_CREST .. " Horde" })
check("faction menu ticks the character's faction", T.entry(factionMenu, ALLIANCE_CREST .. " Alliance").isSelected(), true)
check("closed: the crest alone", T.closedText(UI.Main.dropdowns.faction), ALLIANCE_CREST)
T.choose(factionMenu, HORDE_CREST .. " Horde")
check("horde", { UI.Main.query.faction, search().faction, T.closedText(UI.Main.dropdowns.faction) }, { ns.FACTION.HORDE, ns.FACTION.HORDE, HORDE_CREST })
UI.Main.dropdowns.faction:GetScript("OnEnter")(UI.Main.dropdowns.faction)
check("faction tooltip names it", GameTooltip._lines[#GameTooltip._lines], "Horde")
T.choose(T.menuOf(UI.Main.dropdowns.faction), ALLIANCE_CREST .. " Alliance")
check("own faction follows the character again", search().faction, nil)
search().faction = ns.FACTION.BOTH
UI.Main.Refresh()
check("a saved either faction is read as the character's", { search().faction, UI.Main.query.faction }, { nil, ns.FACTION.ALLIANCE })
local mapCrests = { ["poi-alliance"] = { width = 26, height = 32 } }
C_Texture = { GetAtlasInfo = function(name) return mapCrests[name] end }
check("the map's crest where the client has it", UI.SettingsRow.Crest(ns.FACTION.ALLIANCE), "|A:poi-alliance:16:13|a")
check("else the icon", UI.SettingsRow.Crest(ns.FACTION.HORDE), HORDE_CREST)
C_Texture = nil

-- ------------------------------------------------------------------ level
local box = UI.Main.levelBox
box:SetText("60")
box:GetScript("OnEnterPressed")(box)
check("level saved at once", search().level, 60)
check("search waits for the level to settle", UI.Main.query.level, 19)
T.runTimers()
check("level searched", UI.Main.query.level, 60)
check("head group at 60", ids(UI.Main.results.head), { 12640 })
box:GetScript("OnMouseWheel")(box, -1)
box:GetScript("OnMouseWheel")(box, -1)
local live = 0
for _, t in ipairs(T.timers) do
    if not t.cancelled then live = live + 1 end
end
check("two quick changes search once", live, 1)
check("level box follows the wheel", box:GetText(), "58")
T.runTimers()
check("level after the wheel", UI.Main.query.level, 58)
box:SetText("99")
box:GetScript("OnEnterPressed")(box)
check("level capped", search().level, 60)
box:SetText("19")
box:GetScript("OnEnterPressed")(box)
check("own level follows the character again", search().level, nil)
box:SetText("60")
box:GetScript("OnEnterPressed")(box)
T.runTimers()

-- ------------------------------------------------------------------ filter menu
-- Untick every kind the wristbands come from, and they go. They are a world drop only; here from chests too.
local wristOwnKinds = ns.data.items[15331][F.KINDS]
check("wristbands come from a world drop", ns.HasBit(wristOwnKinds, ns.KIND.WORLDDROP), true)
if not ns.HasBit(wristOwnKinds, ns.KIND.OBJECT) then
    ns.data.items[15331][F.KINDS] = wristOwnKinds + ns.KIND.OBJECT
end
local wristKinds = {}
for _, name in ipairs(ns.KIND_ORDER) do
    if ns.HasBit(ns.data.items[15331][F.KINDS], ns.KIND[name]) then
        wristKinds[#wristKinds + 1] = ns.KIND_LABELS[name]
    end
end
check("wristbands: two kinds", #wristKinds >= 2, true)
UI.Main.filterButton:Click()
check("sources menu ticks every kind", T.entry(T.lastMenu, "World drops").isSelected(), true)
T.choose(T.lastMenu, "World drops")
check("one of two kinds hidden keeps the item", #UI.Main.results.wrist, 1)
for _, label in ipairs(wristKinds) do
    if label ~= "World drops" then
        UI.Main.filterButton:Click()
        T.choose(T.lastMenu, label)
    end
end
check("every kind of the item hidden", { #UI.Main.results.wrist, UI.Main.rejected.wrist["source kind"] }, { 0, 1 })
UI.Main.filterButton:Click()
check("world drops unticked", T.entry(T.lastMenu, "World drops").isSelected(), false)
for _, label in ipairs(wristKinds) do
    UI.Main.filterButton:Click()
    T.choose(T.lastMenu, label)
end
check("every kind again saves nothing", search().kinds, nil)
ns.data.items[15331][F.KINDS] = wristOwnKinds
UI.Main.filterButton:Click()
T.choose(T.lastMenu, "Items with no known source")
check("show unknown saved", { search().showUnknown, UI.Main.query.showUnknown }, { true, true })
UI.Main.filterButton:Click()
T.choose(T.lastMenu, "Items with no known source")
check("show unknown off", search().showUnknown, false)
UI.Main.filterButton:Click()
check("requirements shown by default", T.entry(T.lastMenu, "Items needing a PvP rank").isSelected(), true)
T.choose(T.lastMenu, "Items needing a PvP rank")
check("hide PvP rank items", search().hideReq, ns.FLAG.REQ_PVP)
UI.Main.filterButton:Click()
check("PvP rank unticked", T.entry(T.lastMenu, "Items needing a PvP rank").isSelected(), false)
T.choose(T.lastMenu, "Items needing a PvP rank")
check("PvP rank items back", search().hideReq, 0)

-- Raids: a submenu with a tick per raid. The fixture has no raid items, so the wristbands pretend to come from
-- Naxxramas for a while.
local wristFlags = ns.data.items[15331][F.FLAGS]
ns.data.items[15331][F.FLAGS] = wristFlags + ns.FLAG.RAID_NAXX
UI.Main.filterButton:Click()
local raidsEntry = T.entry(T.lastMenu, "Raids")
check("raids submenu, after the source kinds", { raidsEntry ~= nil, T.texts(T.lastMenu)[#ns.KIND_ORDER + 2] }, { true, "Raids" })
check("raids submenu lists every raid", T.texts(raidsEntry), { "Molten Core", "Onyxia's Lair", "Blackwing Lair", "Zul'Gurub",
    "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Naxxramas", "World bosses" })
check("every raid ticked at first", T.entry(raidsEntry, "Naxxramas").isSelected(), true)
T.choose(raidsEntry, "Naxxramas")
check("Naxxramas unticked and saved", { search().hideRaids, UI.Main.query.hideRaids }, { ns.FLAG.RAID_NAXX, ns.FLAG.RAID_NAXX })
check("its item left out", { #UI.Main.results.wrist, UI.Main.rejected.wrist.raid }, { 0, 1 })
check("status line counts it", plain(UI.Main.status:GetText()):find("1 raid item is hidden (see the filter button).", 1, true) ~= nil, true)
UI.Main.filterButton:Click()
raidsEntry = T.entry(T.lastMenu, "Raids (7 of 8)")
check("submenu label says how many raids show", raidsEntry ~= nil and T.entry(raidsEntry, "Naxxramas").isSelected(), false)
T.choose(T.entry(T.lastMenu, "Raids (7 of 8)"), "Molten Core")
check("another raid hidden too", search().hideRaids, ns.FLAG.RAID_NAXX + ns.FLAG.RAID_MC)
UI.Main.filterButton:Click()
T.choose(T.entry(T.lastMenu, "Raids (6 of 8)"), "Naxxramas")
check("Naxxramas back, its item too", { search().hideRaids, #UI.Main.results.wrist }, { ns.FLAG.RAID_MC, 1 })
check("nothing hidden, nothing said", plain(UI.Main.status:GetText()):find("raid item", 1, true), nil)
UI.Main.filterButton:Click()
T.choose(T.entry(T.lastMenu, "Raids (7 of 8)"), "Molten Core")
check("every raid again", search().hideRaids, 0)
ns.data.items[15331][F.FLAGS] = wristFlags

-- ------------------------------------------------------------------ ignore
rows = T.render(UI.Main.list)
wristRow = itemRow(rows, 15331)
wristRow:Click("RightButton")
check("right-click menu (the worn wristbands)", { T.lastMenu.entries[2].text, T.lastMenu.entries[3].text, T.lastMenu.entries[4].text },
    { "Show every suffix", "I have this (wearing it)", "Ignore" })
check("ignore unticked", T.entry(T.lastMenu, "Ignore").isSelected(), false)
T.choose(T.lastMenu, "Ignore")
check("ignored and left out", { ns.db.chars.Iva.ignored[15331], #UI.Main.results.wrist, UI.Main.rejected.wrist.ignored }, { true, 0, 1 })
UI.Main.filterButton:Click()
ignoredEntry = T.entry(T.lastMenu, "Ignored items (1)")
check("filter menu counts the ignored item", { ignoredEntry ~= nil, ignoredEntry and ignoredEntry._disabled or false, ignoredEntry and ignoredEntry.isSelected() }, { true, false, false })
T.choose(T.lastMenu, "Ignored items (1)")
check("show ignored", { search().showIgnored, UI.Main.results.wrist[1] and UI.Main.results.wrist[1].ignored }, { true, true })
UI.Main.filterButton:Click()
check("show ignored stays ticked while ignored items show", T.entry(T.lastMenu, "Ignored items (1)").isSelected(), true)
rows = T.render(UI.Main.list)
wristRow = itemRow(rows, 15331)
check("ignored row greyed", wristRow:GetAlpha(), 0.45)
check("ignored row says so", wristRow.detail:GetText():find("ignored$") ~= nil, true)
wristRow:Click("RightButton")
check("ignore ticked", T.entry(T.lastMenu, "Ignore").isSelected(), true)
T.choose(T.lastMenu, "Ignore")
check("stop ignoring", ns.db.chars.Iva.ignored[15331], nil)
check("nothing ignored: showing them turns off", { UI.Main.ignoredCount, search().showIgnored }, { 0, false })
-- An ignored item that another filter already leaves out gives the toggle nothing to do.
ns.Profile.SetIgnored(12640, true)
ns.Profile.Set("level", 19)
UI.Main.Refresh()
check("ignored item the level leaves out: not counted", UI.Main.ignoredCount, 0)
ns.Profile.Set("level", 60)
UI.Main.Refresh()
check("same item at a level it fits: counted", UI.Main.ignoredCount, 1)
ns.Profile.SetIgnored(12640, false)
UI.Main.Refresh()

-- ------------------------------------------------------------------ show more and every suffix
ns.db.options.perSlot = 0 -- below any choice the options page offers: every slot gets "Show all"
UI.Main.Refresh()
rows = T.render(UI.Main.list)
headRow = rows[select(2, header(UI.Main.elements, "wrist"))]
check("show more button", { headRow.more:IsShown(), headRow.more:GetText() }, { true, "Show all 1" })
headRow.more:Click()
local slotFrame = _G.ItemPlannerSlotFrame
check("slot window opens", slotFrame ~= nil and slotFrame:IsShown(), true)
local slotPoint = slotFrame._points[1]
check("slot window: against the main window's left side", { slotPoint[1], slotPoint[2] == UI.Main.frame, slotPoint[3], slotPoint[4], slotPoint[5] },
    { "TOPRIGHT", true, "TOPLEFT", -8, 0 })
check("slot window title", slotFrame._title, "Best wrist for a level 60 Warrior")
check("slot window rows", #UI.Slot.elements, 2)
UI.Slot.everySuffix:SetChecked(true)
UI.Slot.everySuffix:Click()
check("every suffix as its own row", #UI.Slot.elements, 1 + 26)
local descending = true
for i = 3, #UI.Slot.elements do
    if UI.Slot.elements[i].result.power > UI.Slot.elements[i - 1].result.power then descending = false end
end
check("every suffix sorted", descending, true)

-- The name filter: one suffix among every suffix, any case.
local oneSuffix = ns.Stats.Name(ns.data, UI.Slot.elements[3].result.item, UI.Slot.elements[3].result.bonus):match(" (of .+)$")
check("a suffix to look for", oneSuffix ~= nil, true)
T.type(UI.Slot.filterBox, oneSuffix:upper())
local allHold = #UI.Slot.elements > 1
for i = 2, #UI.Slot.elements do
    local r = UI.Slot.elements[i].result
    allHold = allHold and ns.Stats.Name(ns.data, r.item, r.bonus):find(oneSuffix, 1, true) ~= nil
end
check("filter: only that suffix's rows", allHold, true)
check("filter: the status says how many", plain(UI.Slot.status:GetText()),
    ("%d of 26 rows hold \"%s\"."):format(#UI.Slot.elements - 1, oneSuffix:upper()))
T.type(UI.Slot.filterBox, "zzz")
check("filter: nothing holds it", { #UI.Slot.elements, UI.Slot.elements[2].text, plain(UI.Slot.status:GetText()) },
    { 2, "No name here holds \"zzz\".", "0 of 26 rows hold \"zzz\"." })
T.press("ESCAPE")
check("filter: escape clears it", { UI.Slot.filterBox:GetText(), #UI.Slot.elements, UI.Slot.filterBox:HasFocus() }, { "", 1 + 26, true })
T.press("ESCAPE")
check("filter: escape again leaves the box", UI.Slot.filterBox:HasFocus(), false)
UI.Slot.everySuffix:SetChecked(false)
UI.Slot.everySuffix:Click()
T.type(UI.Slot.filterBox, "  wrangler ")
check("filter: by the item's own name, spaces ignored", { #UI.Slot.elements, UI.Slot.elements[2].result.id, plain(UI.Slot.status:GetText()) },
    { 2, 15331, "1 of 1 rows hold \"wrangler\"." })
UI.Slot.Open("wrist")
check("filter: the same slot keeps it", UI.Slot.filterBox:GetText(), "  wrangler ")
UI.Slot.Open("head")
check("filter: another slot starts without it", { UI.Slot.filterBox:GetText(), plain(UI.Slot.status:GetText()) }, { "", ("%d rows."):format(#UI.Slot.elements - 1) })

-- Every level: the tick beside the name filter lifts the level limit, in this window only. Lionheart Helm
-- (12640) is far above level 19.
local function itemsIn(elements)
    local out = {}
    for _, e in ipairs(elements) do
        if e.kind == "item" then out[#out + 1] = e end
    end
    return out
end
local function holds(elements, id)
    return find(elements, function(e) return e.kind == "item" and e.result.id == id end) ~= nil
end
local slotSearches, realSlotSearch = 0, ns.Search.Slot
ns.Search.Slot = function(...)
    slotSearches = slotSearches + 1
    return realSlotSearch(...)
end
ns.Profile.Set("level", 19)
UI.Main.Refresh()
UI.Slot.Open("head")
local atNineteen = #itemsIn(UI.Slot.elements)
check("every level: not ticked to start with, and the helm is out of reach",
    { UI.Slot.anyLevel:GetChecked(), holds(UI.Slot.elements, 12640), slotSearches }, { false, false, 0 })
UI.Slot.anyLevel._scripts.OnEnter(UI.Slot.anyLevel)
check("every level: the tick box explains itself", GameTooltip._lines[#GameTooltip._lines], UI.Slot.ANY_LEVEL_EXPLAIN)
UI.Slot.anyLevel:SetChecked(true)
UI.Slot.anyLevel:Click()
local wideCount = #itemsIn(UI.Slot.elements)
check("every level: ticked, items above the level are listed", { wideCount > atNineteen, holds(UI.Slot.elements, 12640) }, { true, true })
check("every level: the title and the status say so", { slotFrame._title, plain(UI.Slot.status:GetText()) },
    { "Best head for a Warrior, every level", ("%d rows of every level."):format(wideCount) })
check("every level: the main window's list is as it was", { UI.Main.query.level, holds(UI.Main.elements, 12640) }, { 19, false })
local helm = find(UI.Slot.elements, function(e) return e.kind == "item" and e.result.id == 12640 end)
local helmRow = itemRow(T.render(UI.Slot.list), 12640)
check("every level: a level above the chosen one is red",
    helmRow.detail:GetText():sub(1, #("|cffff6060" .. ns.Format.Level(helm.result.item) .. "|r")), "|cffff6060" .. ns.Format.Level(helm.result.item) .. "|r")
check("every level: a level within reach is not", {
    UI.Rows.DetailText(helm.result, nil, nil, 60):find("|cffff6060", 1, true) == nil,
    UI.Rows.DetailText(helm.result):find("|cffff6060", 1, true) == nil,
}, { true, true })
T.type(UI.Slot.filterBox, "lionheart")
check("every level: the name filter looks through them all", { #itemsIn(UI.Slot.elements), plain(UI.Slot.status:GetText()) },
    { 1, ("1 of %d rows of every level hold \"lionheart\"."):format(wideCount) })
check("every level: one search, however much is typed", slotSearches, 1)
helmRow = itemRow(T.render(UI.Slot.list), 12640)
UI.Slot.OpenItem("head", 12640)
check("every level: every suffix of an item above the level", { #itemsIn(UI.Slot.elements), UI.Slot.anyLevel:IsShown() }, { 1, false })
UI.Slot.backButton:Click()
check("every level: back to the list, still ticked", { UI.Slot.anyLevel:IsShown(), UI.Slot.anyLevel:GetChecked(), holds(UI.Slot.elements, 12640) },
    { true, true, true })
ns.Profile.Set("level", 20)
UI.Main.Refresh()
check("every level: kept when the main window searches again, which searches here again too",
    { holds(UI.Slot.elements, 12640), slotSearches, itemsIn(UI.Slot.elements)[1].level }, { true, 2, 20 })
UI.Slot.anyLevel:SetChecked(false)
UI.Slot.anyLevel:Click()
T.type(UI.Slot.filterBox, "")
check("every level: unticked, the chosen level holds again",
    { holds(UI.Slot.elements, 12640), slotFrame._title, find(UI.Slot.elements, function(e) return e.level ~= nil end) == nil },
    { false, "Best head for a level 20 Warrior", true })
UI.Slot.anyLevel:SetChecked(true)
UI.Slot.anyLevel:Click()
UI.Slot.Open("head")
check("every level: the same slot keeps the tick", UI.Slot.anyLevel:GetChecked(), true)
UI.Slot.Open("wrist")
check("every level: another slot starts without it", { UI.Slot.anyLevel:GetChecked(), slotFrame._title }, { false, "Best wrist for a level 20 Warrior" })
ns.Search.Slot = realSlotSearch
ns.Profile.Set("level", 60)
UI.Main.Refresh()
UI.Slot.Open("wrist")
UI.Slot.everySuffix:SetChecked(false)
ns.Options.Set("perSlot", 3)
UI.Main.Refresh()

rows = T.render(UI.Main.list)
itemRow(rows, 15331):Click("RightButton")
T.choose(T.lastMenu, "Show every suffix")
check("one item's suffixes", { #UI.Slot.elements, slotFrame._title }, { 1 + 26, "Wrangler's Wristbands: every suffix" })
check("suffix rows are rows of that item", UI.Slot.elements[2].result.id, 15331)
check("suffix check hidden for one item", { UI.Slot.everySuffix:IsShown(), UI.Slot.backButton:IsShown() }, { false, true })
local slotRows = T.render(UI.Slot.list)
check("suffix row names differ", plain(slotRows[2].name:GetText()) ~= plain(slotRows[3].name:GetText()), true)
UI.Rows.OnEnter(slotRows[2])
check("slot window: tooltips open to the right of the row, towards the main window", { GameTooltip._owner == slotRows[2], GameTooltip._anchor }, { true, "ANCHOR_RIGHT" })

-- Back goes to the slot's list; from the list, back to the same place in it.
UI.Slot.backButton:Click()
check("back to the slot list", { #UI.Slot.elements, slotFrame._title, UI.Slot.backButton:IsShown(), UI.Slot.everySuffix:IsShown() },
    { 2, "Best wrist for a level 60 Warrior", false, true })
UI.Slot.list:SetScrollPercentage(0.5)
itemRow(T.render(UI.Slot.list), 15331):Click("RightButton")
T.choose(T.lastMenu, "Show every suffix")
check("every suffix starts at the top", UI.Slot.list:GetScrollPercentage(), 0)
UI.Slot.backButton:Click()
check("back keeps the list's place", UI.Slot.list:GetScrollPercentage(), 0.5)
itemRow(T.render(UI.Slot.list), 15331):Click("RightButton")
T.choose(T.lastMenu, "Show every suffix")
slotRows = T.render(UI.Slot.list)

-- Rows are reused for other kinds: every part is set again.
local reused = T.render({ _view = UI.Main.list._view, _provider = CreateDataProvider({
    { kind = "item", slot = "wrist", result = UI.Main.results.wrist[1] },
    { kind = "note", text = "a note" },
    { kind = "header", slot = "trinket", count = 4, showMore = true },
}) }, { slotRows[1], slotRows[2], slotRows[3] })
check("header row reused as an item", { reused[1].icon:IsShown(), reused[1].title:IsShown(), reused[1].more:IsShown() }, { true, false, false })
check("item row reused as a note", { reused[2].note:IsShown(), reused[2].name:IsShown(), reused[2]:GetAlpha() }, { true, false, 1 })

-- A long note wraps, and its row is as tall as its lines need. The pretend game gives a letter 6 units and a
-- line 12; a note keeps 8 from each side of its row.
local longNote = "Nothing on this list yet. Right-click an item in the results, or find one by name above."
local notePoints = {}
for i, p in ipairs(reused[2].note._points) do notePoints[i] = p[1] end
check("a note fills its row and wraps", { notePoints, reused[2].note._wordWrap }, { { "TOPLEFT", "BOTTOMRIGHT" }, true })
check("note height: a short one keeps the usual row", UI.Rows.NoteHeight("a note", 384), UI.Rows.NOTE_HEIGHT)
check("note height: a long one gets a line more", UI.Rows.NoteHeight(longNote, 384), 2 * 12 + 12)
check("note height: more lines in a narrower list", UI.Rows.NoteHeight(longNote, 200), 3 * 12 + 12)
check("note height: colour codes take no room", UI.Rows.NoteHeight("|cff9d9d9da note|r", 384), UI.Rows.NOTE_HEIGHT)
check("note height: the usual row while the list's width is not known", { UI.Rows.NoteHeight(longNote, nil), UI.Rows.NoteHeight(longNote, 0) },
    { UI.Rows.NOTE_HEIGHT, UI.Rows.NOTE_HEIGHT })
local wasWidth = UI.Slot.list._width
UI.Slot.list._width = 384
check("a list sizes its notes by its own width", {
    UI.Slot.list._view._extent(1, { kind = "note", text = longNote }),
    UI.Slot.list._view._extent(1, { kind = "note", text = "a note" }),
    UI.Slot.list._view._extent(1, { kind = "header", slot = "wrist" }),
    UI.Slot.list._view._extent(1, { kind = "item" }),
}, { 36, UI.Rows.NOTE_HEIGHT, UI.Rows.HEADER_HEIGHT, UI.Rows.ITEM_HEIGHT })
UI.Slot.list._width = wasWidth
check("item row reused as a header", { reused[3].title:GetText(), reused[3].more:IsShown(), reused[3].icon:IsShown() }, { "Trinkets |cffb0b0b0(by item level)|r", true, false })

-- Closing the main window closes the slot window too.
main:Hide()
check("slot window closes with the main window", slotFrame:IsShown(), false)

-- ------------------------------------------------------------------ events while closed, reset, minimap
T.fire("PLAYER_LEVEL_UP", 20)
check("no search while closed", #T.timers, 0)
main:Show()
check("portrait usable at another level", UI.Main.resetButton:IsEnabled(), true)
UI.Main.resetButton:Click()
check("my character resets level, class and faction", { search().level, search().class, search().faction }, { nil, nil, nil })
check("my character leaves the weights", search().preset, "warrior_prot")
check("portrait searches again", { UI.Main.query.level, UI.Main.resetButton:IsEnabled() }, { 19, false })

-- ------------------------------------------------------------------ stat weights window
local W = UI.Weights
T.choose(T.menuOf(UI.Main.dropdowns.weights), "DPS")
check("the class's preset follows the class again", search().preset, nil)
UI.Main.editWeightsButton:Click()
local wf = _G.ItemPlannerWeightsFrame
check("edit opens the weights window", wf ~= nil and wf:IsShown(), true)
local wr = W.rows
check("the boxes show the preset's weights, as they would be typed", { wr.str.box:GetText(), wr.sta.box:GetText(), wr.armor.box:GetText() },
    { "1", ns.Weights.Text(classPreset.sta), ns.Weights.Text(classPreset.armor) })
check("only weighted stats shown", { wr.str:IsShown(), wr.int:IsShown() }, { true, false })
check("no box for spell power", wr.sp, nil)
check("built-in preset: no rename, delete or undo", { W.renameButton:IsEnabled(), W.deleteButton:IsEnabled(), W.undoButton:IsEnabled() }, { false, false, false })

T.type(wr.str.box, "2")
T.press("ENTER")
check("a typed weight is a change to the preset", { search().weights.str, search().preset }, { 2, "warrior_dps" })
check("search waits a moment", UI.Main.query.weights.str, 1)
T.runTimers()
check("search uses the new weight", UI.Main.query.weights.str, 2)
check("menu says changed", T.menuOf(UI.Main.dropdowns.weights).entries[1].text, "DPS, changed")
check("undo usable", W.undoButton:IsEnabled(), true)

T.type(wr.agi.box, "abc")
T.press("ENTER")
check("not a number is refused", { wr.agi.box:GetText(), search().weights.agi }, { ns.Weights.Text(classPreset.agi), classPreset.agi })
check("and the window says why", W.status:GetText():find("number") ~= nil, true)
T.type(wr.agi.box, "1,5")
T.press("TAB")
check("comma works as a decimal point", search().weights.agi, 1.5)
check("tab moves to the next box on show", T.focus == wr.sta.box, true)
T.shift = true
T.press("TAB")
T.shift = false
check("shift-tab moves back", T.focus == wr.agi.box, true)
T.press("ESCAPE")
check("escape leaves the box", T.focus, nil)

W.showAll:SetChecked(true)
W.showAll:Click()
check("show every stat", { wr.int:IsShown(), wr.skill_fishing:IsShown(), ns.db.weightsShowAll }, { true, true, true })
T.type(wr.heal.box, "0.5")
T.press("ENTER")
T.type(wr.spelldmg.box, "0.25")
T.press("ENTER")
check("damage and healing counts as both", search().weights.sp, 0.75)
T.type(wr.heal.box, "0")
T.press("ENTER")
check("a weight of 0 is dropped", { search().weights.heal, search().weights.sp }, { nil, 0.25 })
W.showAll:SetChecked(false)
W.showAll:Click()
check("back to weighted stats only", { wr.int:IsShown(), wr.spelldmg:IsShown() }, { false, true })

W.undoButton:Click()
check("undo drops the changes and searches", { search().weights, UI.Main.query.weights.str, wr.str.box:GetText() }, { nil, 1, "1" })
T.type(wr.str.box, "1")
T.press("ENTER")
check("typing the preset's own value is no change", search().weights, nil)

-- Saving, renaming and deleting presets.
T.type(wr.str.box, "3")
T.press("ENTER")
T.type(W.nameBox, "protection")
W.saveButton:Click()
check("a built-in name is refused", { ns.db.presets.protection, W.status:GetText():find("built in") ~= nil }, { nil, true })
T.type(W.nameBox, "Twink")
W.saveButton:Click()
check("saved", { ns.db.presets.Twink and ns.db.presets.Twink.str, search().preset, search().weights }, { 3, "Twink", nil })
check("own preset in the menu", T.entry(T.menuOf(UI.Main.dropdowns.weights), "Twink").isSelected(), true)
check("own preset: rename and delete", { W.renameButton:IsEnabled(), W.deleteButton:IsEnabled() }, { true, true })
T.type(wr.str.box, "4")
T.press("ENTER")
T.type(W.nameBox, "Twink")
W.saveButton:Click()
check("saving the preset in use updates it", { ns.db.presets.Twink.str, search().weights }, { 4, nil })

T.choose(T.menuOf(UI.Main.dropdowns.weights), "DPS")
T.type(W.nameBox, "Alt")
W.saveButton:Click()
check("second preset", search().preset, "Alt")
T.type(W.nameBox, "Twink")
W.saveButton:Click()
check("another preset's name is refused", { ns.db.presets.Twink.str, search().preset, W.status:GetText():find("already") ~= nil }, { 4, "Alt", true })

ns.db.chars.Other = { search = { preset = "Alt" } }
T.type(W.nameBox, "Main spec")
W.renameButton:Click()
check("renamed", { ns.db.presets.Alt, ns.db.presets["Main spec"] ~= nil, search().preset }, { nil, true, "Main spec" })
check("other characters follow a rename", ns.db.chars.Other.search.preset, "Main spec")

W.deleteButton:Click()
check("delete asks first", { ns.db.presets["Main spec"] ~= nil, W.deleteButton:GetText() }, { true, "Sure?" })
W.deleteButton:Click()
check("deleted, weights kept", { ns.db.presets["Main spec"], search().preset, search().weights.str }, { nil, false, 1 })
check("other characters keep the weights too", { ns.db.chars.Other.search.preset, ns.db.chars.Other.search.weights.str }, { false, 1 })
check("menu: unsaved weights", T.menuOf(UI.Main.dropdowns.weights).entries[1].text, "Unsaved weights")
check("no preset to undo back to", W.undoButton:IsEnabled(), false)
check("delete button reset", W.deleteButton:GetText(), "Delete")
T.choose(T.menuOf(UI.Main.dropdowns.weights), "Twink")
check("own preset picked", { search().preset, search().weights, UI.Main.query.weights.str }, { "Twink", nil, 4 })

-- Closing keeps what was being typed, and the main window takes the weights window with it.
T.type(wr.str.box, "5")
wf:Hide()
check("closing keeps a half-typed weight", search().weights.str, 5)
UI.Main.editWeightsButton:Click()
check("reopens", wf:IsShown(), true)
main:Hide()
check("weights window closes with the main window", wf:IsShown(), false)
main:Show()
T.runTimers()

-- ------------------------------------------------------------------ item rows: ticks, marks, clicks, sources
-- On a plain item (Lionheart Helm, 12640) and a random-suffix item (Wrangler's Wristbands, 15331).
ns.Profile.Set("level", 60)
T.inventory[9] = nil -- the wristbands worn since the "worn gear" tests
T.fire("PLAYER_EQUIPMENT_CHANGED", 9, true)
UI.Main.Refresh()
local function rowsNow()
    local list = T.render(UI.Main.list)
    return itemRow(list, 15331), itemRow(list, 12640), list
end
local function tooltipOf(row)
    UI.Rows.OnEnter(row)
    return GameTooltip._lines
end
local function hasLine(lines, text)
    return find(lines, function(l) return l == text end) ~= nil
end
local wristR, helmR = rowsNow()
local bestBonus = wristR.element.result.bonus
local otherBonus
for _, b in ipairs(ns.Stats.Pool(ns.data, ns.data.items[15331])) do
    if b ~= bestBonus then otherBonus = b break end
end
check("nothing owned, nothing marked: no ticks", { wristR.tickKind, helmR.tickKind, wristR.tick:IsShown() }, { nil, nil, false })

-- Sources in the tooltip: every source when there are several, else the label. (The wristbands have one.)
check("tooltip: the wristbands' single source", hasLine(tooltipOf(wristR), "  World drop"), true)
ns.data.sources[15331] = { "World drop", "Chests" }
local lines = tooltipOf(wristR)
check("tooltip: comes from", hasLine(lines, "Comes from:"), true)
check("tooltip: every source of the wristbands", { hasLine(lines, "  World drop"), hasLine(lines, "  Chests") }, { true, true })
ns.data.sources[15331] = nil
check("tooltip: a single source is the label", hasLine(tooltipOf(helmR), "  Crafted: Blacksmithing"), true)

-- In the bags with the same suffix: green tick. With another suffix: grey tick.
T.bags[0] = { [3] = ("|cff1eff00|Hitem:15331::::::::60::::1:%d:::|h[x]|h|r"):format(bestBonus) }
T.fire("BAG_UPDATE_DELAYED")
local waiting = 0
for _, t in ipairs(T.timers) do
    if not t.cancelled then waiting = waiting + 1 end
end
check("bags redraw, not search: waits a moment", waiting, 1)
T.runTimers()
wristR = rowsNow()
check("in the bags: green tick", { wristR.tickKind, wristR.tick._texture, wristR.tick._desaturated }, { "owned", UI.Rows.TICKS.owned.texture, false })
check("in the bags: tooltip says so", hasLine(tooltipOf(wristR), "You have this in your bags."), true)
wristR:Click("RightButton")
local haveEntry = T.entry(T.lastMenu, "I have this (in your bags)")
check("in the bags: I have this is ticked and greyed out", { haveEntry ~= nil and haveEntry.isSelected(), haveEntry and haveEntry._disabled }, { true, true })
T.choose(T.lastMenu, "I have this (in your bags)")
check("in the bags: it cannot be unticked or marked", ns.db.chars.Iva.have[("15331:%d"):format(bestBonus)], nil)
T.bags[0] = { [3] = ("|cff1eff00|Hitem:15331::::::::60::::1:%d:::|h[x]|h|r"):format(otherBonus) }
T.fire("BAG_UPDATE_DELAYED")
T.runTimers()
wristR = rowsNow()
check("another suffix: grey tick", { wristR.tickKind, wristR.tick._desaturated }, { "other", true })
wristR:Click("RightButton")
haveEntry = T.entry(T.lastMenu, "I have this")
check("another suffix: I have this is free to tick", { haveEntry ~= nil and haveEntry.isSelected(), haveEntry and haveEntry._disabled }, { false, nil })
check("another suffix: tooltip names it", hasLine(tooltipOf(wristR),
    ("You have it with another suffix: %s."):format(ns.data.bonuses[otherBonus][1])), true)

-- In the bank: noted while the bank is open, and still counted after it closes.
T.bags[-1] = { [5] = ("|cff1eff00|Hitem:15331::::::::60::::1:%d:::|h[x]|h|r"):format(bestBonus) }
T.fire("BAG_UPDATE_DELAYED")
check("bank: not read while it is closed", ns.db.chars.Iva.bank, nil)
T.fire("BANKFRAME_OPENED")
check("bank: noted when it opens", ns.db.chars.Iva.bank, { ("item:15331::::::::60::::1:%d:::"):format(bestBonus) })
T.bags[-1] = nil -- the game cannot read the bank once it is closed
T.fire("BANKFRAME_CLOSED")
T.fire("BAG_UPDATE_DELAYED")
T.runTimers()
wristR = rowsNow()
check("bank: green tick after it closes", wristR.tickKind, "owned")
check("bank: tooltip says so", hasLine(tooltipOf(wristR), "You have this in your bank."), true)
wristR:Click("RightButton")
haveEntry = T.entry(T.lastMenu, "I have this (in your bank)")
check("bank: I have this is ticked and greyed out", { haveEntry ~= nil and haveEntry.isSelected(), haveEntry and haveEntry._disabled }, { true, true })
check("bank: the bags still count first", ns.Owned.Status(ns.data, 15331, otherBonus), "bags")
T.fire("BANKFRAME_OPENED") -- taken out of the bank
T.runTimers()
check("bank: emptied", { ns.db.chars.Iva.bank, (rowsNow()).tickKind }, { {}, "other" })
T.fire("BANKFRAME_CLOSED")
check("bank containers on this client: the bank itself and no bags (the stubs have none)", ns.Owned.BankContainers(), { -1 })
NUM_BANKBAGSLOTS = 6
check("bank containers: the bank and the bags after the bag slots", ns.Owned.BankContainers(), { -1, 5, 6, 7, 8, 9, 10 })
NUM_BANKBAGSLOTS = nil
Enum.BagIndex = { Bank = -1, BankBag_1 = 6, BankBag_2 = 7 }
check("bank containers: numbered bank bags", ns.Owned.BankContainers(), { -1, 6, 7 })
Enum.BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8 }
check("bank containers: bank tabs", ns.Owned.BankContainers(), { 6, 7, 8 })
Enum.BagIndex = nil

-- Auction prices from Auctionator, on the rows of items that bind on equip.
local boeID = ns.HasBit(ns.data.items[15331][F.FLAGS], ns.FLAG.BOE) and 15331 or 12640
check("price: a bind-on-equip item to price", ns.HasBit(ns.data.items[boeID][F.FLAGS], ns.FLAG.BOE), true)
local function detailOf(id) return plain(itemRow(T.render(UI.Main.list), id).detail:GetText()) end
check("price: none without Auctionator", detailOf(boeID):find("AH ", 1, true), nil)
local askedBy = {}
Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(caller) askedBy[#askedBy + 1] = caller return 123456 end } } }
check("price: from Auctionator, on a BoE row", { detailOf(boeID):find("AH 12g 34s", 1, true) ~= nil, detailOf(boeID):find("BoE", 1, true) ~= nil }, { true, true })
check("price: Auctionator is told who asks", askedBy[1], "ItemPlanner")
Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("broken") end
check("price: an error in Auctionator shows no price", detailOf(boeID):find("AH ", 1, true), nil)
Auctionator = nil

-- The game's own stats: checked once the game has loaded the item; a difference shows, the power does not change.
ns.Live.Reset()
local gameKeyOf = {}
for key, stat in pairs(ns.data.gameStatKeys) do gameKeyOf[stat] = gameKeyOf[stat] or key end
local wristStats = ns.Stats.ForItem(ns.data, ns.data.items[15331], bestBonus)
local statName, statValue
for stat, v in pairs(wristStats) do
    if gameKeyOf[stat] and stat ~= "dps" then statName, statValue = stat, v break end
end
local wristGameLink = ns.Stats.Link(15331, bestBonus)
local cachedIDs = {}
C_Item.IsItemDataCachedByID = function(id) return cachedIDs[id] == true end
local askedFor, realRequest = {}, C_Item.RequestLoadItemDataByID
C_Item.RequestLoadItemDataByID = function(id) askedFor[id] = (askedFor[id] or 0) + 1 end
check("live: not loaded yet, asked for, nothing shown", { detailOf(15331):find("differ", 1, true), askedFor[15331] }, { nil, 1 })
detailOf(15331)
check("live: asked for once only", askedFor[15331], 1)
C_Item.RequestLoadItemDataByID = realRequest
T.gameStats[wristGameLink] = { [gameKeyOf[statName]] = statValue }
cachedIDs[15331] = true
T.fire("ITEM_DATA_LOAD_RESULT", 15331, true)
check("live: loaded, the rows redraw a moment later", #T.timers > 0, true)
T.runTimers()
check("live: the game agrees, nothing shown", detailOf(15331):find("differ", 1, true), nil)
ns.Live.Reset()
T.gameStats[wristGameLink] = { [gameKeyOf[statName]] = statValue + 2, ITEM_MOD_SOMETHING_NEW = 5 }
local powerBefore = itemRow(T.render(UI.Main.list), 15331).element.result.power
check("live: a difference on the row", detailOf(15331):find("the game's stats differ", 1, true) ~= nil, true)
local liveRow = itemRow(T.render(UI.Main.list), 15331)
local liveLines = tooltipOf(liveRow)
check("live: the tooltip says what differs", { hasLine(liveLines, ("  %s: game %s, database %s"):format(statName, ns.Format.Number(statValue + 2), ns.Format.Number(statValue))),
    hasLine(liveLines, "  ITEM_MOD_SOMETHING_NEW: game 5, not in the database") }, { true, true })
check("live: the power stays the database's", liveRow.element.result.power, powerBefore)
check("live: compare leaves out what the builder leaves out", ns.Live.Compare(ns.data, 15331, bestBonus, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 99 }), {})
-- A shield: the game's list has the block value it adds (15), not the shield's own block (55); the database has both as 70.
check("live: a shield's own block is not a difference", ns.Live.Compare(ns.data, 21269, nil,
    { ITEM_MOD_BLOCK_VALUE_SHORT = 15, ITEM_MOD_BLOCK_RATING_SHORT = 15, ITEM_MOD_STAMINA_SHORT = 20, RESISTANCE0_NAME = 2964 }), {})
check("live: a shield's added block value is still compared", ns.Live.Compare(ns.data, 21269, nil, { ITEM_MOD_BLOCK_VALUE_SHORT = 20 }),
    { "blockvalue: game 20, database 15" })
T.gameStats[wristGameLink] = nil
C_Item.IsItemDataCachedByID = nil
ns.Live.Reset()

-- Worn: green tick on the plain item.
T.inventory[1] = "|cffa335ee|Hitem:12640::::::::60:::::|h[Lionheart Helm]|h|r"
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
T.runTimers()
local _
_, helmR = rowsNow()
check("worn: green tick", helmR.tickKind, "owned")
check("worn: tooltip says so", hasLine(tooltipOf(helmR), "You are wearing this."), true)
helmR:Click("RightButton")
haveEntry = T.entry(T.lastMenu, "I have this (wearing it)")
check("worn: I have this is ticked and greyed out", { haveEntry ~= nil and haveEntry.isSelected(), haveEntry and haveEntry._disabled }, { true, true })
T.inventory[1] = nil
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.runTimers()

-- "I have this": a gold tick, kept for this suffix only, beating the grey tick.
wristR, helmR = rowsNow()
wristR:Click("RightButton")
check("I have this unticked", T.entry(T.lastMenu, "I have this").isSelected(), false)
T.choose(T.lastMenu, "I have this")
check("mark saved for the item and suffix", ns.db.chars.Iva.have[("15331:%d"):format(bestBonus)], true)
check("a mark only redraws", #T.timers, 0)
wristR = rowsNow()
check("marked: gold tick", { wristR.tickKind, wristR.tick._texture, wristR.tick._desaturated }, { "marked", UI.Rows.TICKS.marked.texture, false })
check("marked: tooltip says so", hasLine(tooltipOf(wristR), "Marked: I have this."), true)
helmR:Click("RightButton")
T.choose(T.lastMenu, "I have this")
check("mark on a plain item", ns.db.chars.Iva.have["12640:0"], true)
check("plain item menu has no suffix entry", T.entry(T.lastMenu, "Show every suffix"), nil)
UI.Slot.Open("wrist")
UI.Slot.everySuffix:SetChecked(true)
UI.Slot.everySuffix:Click()
local tickCount = {}
for _, r in ipairs(T.render(UI.Slot.list)) do
    if r.tickKind then tickCount[r.tickKind] = (tickCount[r.tickKind] or 0) + 1 end
end
check("every suffix: marked one gold, the one in the bags green, the other 24 grey", tickCount, { marked = 1, owned = 1, other = 24 })
UI.Slot.everySuffix:SetChecked(false)
UI.Slot.Hide()
wristR:Click("RightButton")
T.choose(T.lastMenu, "I have this")
check("unmarked", { ns.db.chars.Iva.have[("15331:%d"):format(bestBonus)], (rowsNow()).tickKind }, { nil, "other" })
T.bags[0] = nil
T.fire("BAG_UPDATE_DELAYED")
T.runTimers()

-- Shift-click and Ctrl-click go to the game's handler with the game's own link, once the game has the item.
wristR, helmR = rowsNow()
local printedBefore = #T.printed
wristR:Click("LeftButton")
check("a plain click does nothing", { #T.handled, #T.printed }, { 0, printedBefore })
T.modifier = "CHATLINK"
wristR:Click("LeftButton")
check("item not loaded yet: says so, asks the game", { #T.handled, T.printed[#T.printed]:find("still loading") ~= nil, T.requested }, { 0, true, 15331 })
T.loaded[15331], T.loaded[12640] = true, true
wristR:Click("LeftButton")
check("shift-click links the suffix item", T.handled[1] and T.handled[1]:find(ns.Stats.Link(15331, bestBonus), 1, true) ~= nil, true)
T.modifier = "DRESSUP"
helmR:Click("LeftButton")
check("ctrl-click hands the plain item to the game", T.handled[2] and T.handled[2]:find("|Hitem:12640|h", 1, true) ~= nil, true)
T.inventory[9] = wornWrist
T.fire("PLAYER_EQUIPMENT_CHANGED", 9, false)
T.runTimers()
local _, _, all = rowsNow()
all[select(2, header(UI.Main.elements, "wrist"))]:Click("LeftButton")
check("a modified click on a slot header uses the worn item", T.handled[3], wornWrist)
T.modifier = nil
T.inventory[9] = nil
ns.Profile.Set("level", nil)
UI.Main.Refresh()

SlashCmdList.ITEMPLANNER("minimap")
check("/ip minimap hides the button", { button:IsShown(), ns.db.minimap.hide }, { false, true })
check("hiding says how to bring it back", T.printed[#T.printed]:find("/ip minimap") ~= nil, true)
SlashCmdList.ITEMPLANNER("minimap")
check("/ip minimap shows it again", { button:IsShown(), ns.db.minimap.hide }, { true, false })
button:GetScript("OnDragStart")(button)
button:GetScript("OnUpdate")(button)
check("dragging saves the angle", { ns.db.minimap.minimapPos, UI.MinimapButton.fromLibrary }, { 0, false })
button:GetScript("OnDragStop")(button)
check("drag stops", button:GetScript("OnUpdate"), nil)
button:Click("RightButton")
check("minimap menu", T.lastMenu.entries[2].text, "Open or close the window")
ItemPlanner_OnAddonCompartmentClick()
check("compartment toggles the window", main:IsShown(), false)
