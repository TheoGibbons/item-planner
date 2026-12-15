-- Tests for the options page (Core/Options.lua, UI/OptionsPanel.lua), run outside the game by
-- Addon/tests/run.py with ui_stubs.lua, in a fresh game of their own. Called with (ns, T, check).
-- The pretend character is Iva, a level 19 Alliance warrior.

local ns, T, check = ...
local UI, Options, Profile, Lists = ns.UI, ns.Options, ns.Profile, ns.Lists

local function plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

T.fire("PLAYER_LOGIN")
SlashCmdList.ITEMPLANNER("")
local data = ns.data
local O = UI.Options

-- ------------------------------------------------------------------ the page
check("options: one page in the game's options", { #T.settings.categories, T.settings.categories[1].name, T.settings.categories[1].frame == O.panel },
    { 1, "ItemPlanner", true })
check("options: hidden until opened", O.panel:IsShown(), false)
SlashCmdList.ITEMPLANNER("options")
check("/ip options opens it", { T.settings.opened == O.category, O.panel:IsShown() }, { true, true })
check("options: filled in", { O.minimapCheck:GetChecked(), O.tooltipCheck:GetChecked(), O.marksTitle:GetText() }, { true, true, "Marks for Iva" })
check("options: nothing saved yet", next(ns.db.options), nil)
local start = #T.printed
SlashCmdList.ITEMPLANNER("help")
local helpText = table.concat(T.printed, "\n", start + 1)
check("help lists /ip options", helpText:find("/ip options", 1, true) ~= nil, true)

-- ------------------------------------------------------------------ the minimap button
local printed = #T.printed
O.minimapCheck:SetChecked(false)
O.minimapCheck:Click()
check("minimap: hidden, with nothing said in chat", { UI.MinimapButton.button:IsShown(), ns.db.minimap.hide, #T.printed }, { false, true, printed })
O.minimapCheck:SetChecked(true)
O.minimapCheck:Click()
check("minimap: back", { UI.MinimapButton.button:IsShown(), ns.db.minimap.hide }, { true, false })
SlashCmdList.ITEMPLANNER("minimap")
O.panel:Hide()
O.panel:Show()
check("minimap: hidden with /ip minimap, the page shows it unticked", O.minimapCheck:GetChecked(), false)
SlashCmdList.ITEMPLANNER("minimap")

UI.MinimapButton.button:Click("RightButton")
check("minimap menu: with no gear list, Talents says what it needs", { T.texts(T.lastMenu), T.entry(T.lastMenu, "Talents (make a gear list first)")._disabled },
    { { "ItemPlanner", "Open or close the window", "Gear list", "Talents (make a gear list first)", "Options", "Hide this button (/ip minimap brings it back)" }, true })
T.choose(T.lastMenu, "Talents (make a gear list first)")
check("minimap menu: and does nothing", UI.Talents.frame == nil or not UI.Talents.frame:IsShown(), true)
O.panel:Hide()
T.settings.opened = nil
T.choose(T.lastMenu, "Options")
check("minimap menu: opens the page", { T.settings.opened == O.category, O.panel:IsShown() }, { true, true })

-- ------------------------------------------------------------------ items per slot
-- Two more helms, so the head slot has three items at level 60.
for i, id in ipairs({ 900101, 900102 }) do
    local row = {}
    for k, v in pairs(data.items[12640]) do row[k] = v end
    row[ns.F.NAME], row[ns.F.STATS], row[ns.F.POOL] = "Helm Copy " .. i, { str = i }, 0
    data.items[id] = row
end
Profile.Set("level", 60)
UI.Main.Refresh()
local menu = T.menuOf(O.perSlotDrop)
check("per slot: the choices", T.texts(menu), { "1", "2", "3", "4", "5", "6", "8", "10" })
check("per slot: 3 at first", T.entry(menu, "3").isSelected(), true)
local function mostShown()
    local most, n = 0, 0
    for _, e in ipairs(UI.Main.elements) do
        if e.kind == "header" then n = 0 elseif e.kind == "item" then n = n + 1 end
        most = math.max(most, n)
    end
    return most
end
check("per slot: some slot shows more than 1 at 3", mostShown() > 1, true)
T.choose(menu, "1")
check("per slot: saved", { Options.Get("perSlot"), ns.db.options.perSlot }, { 1, 1 })
check("per slot: the main window shows 1 per slot", { mostShown(), plain(UI.Main.status:GetText()):match("best 1 per slot") ~= nil }, { 1, true })
check("per slot: the menu shows it", T.entry(T.menuOf(O.perSlotDrop), "1").isSelected(), true)
T.choose(T.menuOf(O.perSlotDrop), "3")
check("per slot: back to the default, which is not saved", { Options.Get("perSlot"), ns.db.options.perSlot, mostShown() > 1 }, { 3, nil, true })

-- ------------------------------------------------------------------ the tooltip line
local listID = Lists.Create("Tips")
Options.Set("tooltipPower", false) -- tested on its own below
Lists.Add(data, Lists.Get(listID), "head", 12640)
local function tooltipLines()
    local tip = { lines = {} }
    function tip:GetItem() return "x", "|cff1eff00|Hitem:12640::::::::19:::::::|h[x]|h|r" end
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    T.tooltipHooks[1].fn(tip, nil)
    return tip.lines
end
check("tooltip: the line is there", tooltipLines(), { "ItemPlanner: on Tips" })
O.tooltipCheck:SetChecked(false)
O.tooltipCheck:Click()
check("tooltip: turned off", { tooltipLines(), ns.db.options.tooltipLists }, { {}, false })
O.tooltipCheck:SetChecked(true)
O.tooltipCheck:Click()
check("tooltip: back on, the default not saved", { tooltipLines(), ns.db.options.tooltipLists }, { { "ItemPlanner: on Tips" }, nil })
Options.Set("tooltipPower", true)

-- ------------------------------------------------------------------ the power line
local wrist = data.items[15331]
local weights = Profile.Query().weights
local function round(v) return math.floor(v * 10 + 0.5) / 10 end
local function powerOf(bonus) return round(ns.Score.Of(ns.Stats.ForItem(data, wrist, bonus), weights)) end
local bestPower, best = ns.Score.Best(data, wrist, weights)
bestPower = round(bestPower)
local low
for _, b in ipairs(ns.Stats.Pool(data, wrist)) do
    if powerOf(b) < bestPower and (not low or powerOf(b) > powerOf(low)) then low = b end
end
local function wristLink(bonus) return ("|cff1eff00|Hitem:15331::::::::19::::1:%d:::|h[x]|h|r"):format(bonus) end
local function tipFor(link, owner)
    local tip = { lines = {} }
    function tip:GetItem() return "x", link end
    function tip:GetOwner() return owner end
    function tip:AddLine(text) self.lines[#self.lines + 1] = plain(text) end
    T.tooltipHooks[1].fn(tip, nil)
    return tip.lines
end
local n = ns.Format.Number
check("power: on by default, ticked", { Options.Get("tooltipPower"), O.powerCheck:GetChecked() }, { true, true })
check("power: a weaker suffix to wear", low ~= nil, true)
check("power: nothing worn", tipFor(wristLink(best)), { ("ItemPlanner: power %s (nothing worn there)"):format(n(bestPower)) })
T.inventory[9] = wristLink(low)
check("power: against what is worn", tipFor(wristLink(best)),
    { ("ItemPlanner: power %s (+%s than worn)"):format(n(bestPower), n(round(bestPower - powerOf(low)))) })
check("power: the worn item itself", tipFor(wristLink(low)), { ("ItemPlanner: power %s (worn)"):format(n(powerOf(low))) })
check("power: no suffix in the link, the best one", tipFor("|Hitem:15331::::::::19:::::|h"),
    { ("ItemPlanner: power up to %s (+%s than worn)"):format(n(bestPower), n(round(bestPower - powerOf(low)))) })
check("power: plate at 60", #tipFor("|Hitem:12640::::::::19:::::|h"), 2)
Profile.Set("level", 19)
check("power: not for gear the class cannot use yet (plate at 19)", tipFor("|Hitem:12640::::::::19:::::|h"), { "ItemPlanner: on Tips" })
Profile.Set("level", 60)
check("power: not for an item the database lacks", tipFor("|Hitem:999999::::::::19:::::|h"), {})
check("power: not on the addon's own rows, which show it", tipFor(wristLink(best), { itemPlannerShowsPower = true }), {})
Profile.SetWeight("agi", 0)
Profile.SetWeight("sta", 0)
Profile.SetWeight("str", 0)
check("power: the main window's weights", tipFor(wristLink(best))[1]:match("^ItemPlanner: power (%S+)") ~= n(bestPower), true)
Profile.UndoWeights()
-- The database loads with the first tooltip that needs it, but not in combat.
ns.data = nil
InCombatLockdown = function() return true end
check("power: in combat, no loading", { tipFor(wristLink(best)), ns.data }, { {}, nil })
InCombatLockdown = nil
check("power: out of combat, loaded", { #tipFor(wristLink(best)), ns.data ~= nil }, { 1, true })
data = ns.data
O.powerCheck:SetChecked(false)
O.powerCheck:Click()
check("power: turned off", { tipFor(wristLink(best)), ns.db.options.tooltipPower }, { {}, false })
O.powerCheck:SetChecked(true)
O.powerCheck:Click()
check("power: back on, the default not saved", { #tipFor(wristLink(best)), ns.db.options.tooltipPower }, { 1, nil })
T.inventory[9] = nil

-- ------------------------------------------------------------------ marks
local bonus = ns.Stats.Pool(data, data.items[15331])[1]
Profile.SetHave(15331, bonus, true)
Profile.SetHave(12640, nil, true)
Profile.SetIgnored(12640, true)
O.panel:Hide()
O.panel:Show()
local have, ignored = O.markRows.have, O.markRows.ignored
check("marks: counted", { have.text:GetText(), ignored.text:GetText(), have.button:IsEnabled(), ignored.button:IsEnabled() },
    { "\"I have this\" marks: 2", "Ignored items: 1", true, true })
have.button:Click()
check("marks: asks first", { have.button:GetText(), O.status:GetText(), Profile.MarkCounts() },
    { "Sure?", "Click Sure? to clear Iva's 2 \"I have this\" marks. This cannot be undone.", 2, 1 })
ignored.button:Click()
check("marks: the other Clear asks instead", { have.button:GetText(), ignored.button:GetText(), O.status:GetText() },
    { "Clear", "Sure?", "Click Sure? to clear Iva's 1 ignored item. This cannot be undone." })
O.panel:Hide()
O.panel:Show()
check("marks: leaving the page forgets the question", { ignored.button:GetText(), O.status:GetText() }, { "Clear", "" })
have.button:Click()
have.button:Click()
check("marks: \"I have this\" cleared", { have.text:GetText(), have.button:IsEnabled(), have.button:GetText(), O.status:GetText(), Profile.HasMark(15331, bonus), Profile.MarkCounts() },
    { "\"I have this\" marks: 0", false, "Clear", "Cleared Iva's 2 \"I have this\" marks.", false, 0, 1 })
check("marks: ignored items stay", Profile.IsIgnored(12640), true)
ignored.button:Click()
ignored.button:Click()
check("marks: ignored items cleared", { Profile.IsIgnored(12640), ignored.text:GetText(), O.status:GetText() },
    { false, "Ignored items: 0", "Cleared Iva's 1 ignored item." })
check("marks: the main window searched again", UI.Main.ignoredCount, 0)

-- ------------------------------------------------------------------ defaults
Options.Set("perSlot", 5)
Options.Set("tooltipLists", false)
UI.MinimapButton.SetShown(false, true)
O.panel.OnDefault()
check("Defaults: every option back", { Options.Get("perSlot"), Options.Get("tooltipLists"), UI.MinimapButton.IsShown(), O.minimapCheck:GetChecked(), O.tooltipCheck:GetChecked() },
    { 3, true, true, true, true })
check("Defaults: nothing saved", next(ns.db.options), nil)
