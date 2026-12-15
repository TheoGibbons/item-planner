-- The search window, for the character's own search. At the top one row: faction, class, level and weights
-- (UI/SettingsRow.lua), the character's portrait (back to the character's own class, faction and level), and
-- at the right the sort menu and the filter menu; a line along the bottom says what was found. Below, two
-- tabs: "By slot" lists the best items per slot, each with its difference from what is worn, the slots in
-- their usual order or the one with the biggest upgrade first; "Character" lays the best items out like the
-- character screen (UI/PaperDoll.lua); and at the right, in the tabs' style, the gear list window's button.
-- The gear list window sits against this window's right side and moves with it. While it is open,
-- the items on its list are marked and slot headers compare with its picks. Opened by the minimap button,
-- the addon compartment or /ip. The item database loads on first open.

local _, ns = ...
local UI, Rows, Profile, Format = ns.UI, ns.UI.Rows, ns.Profile, ns.Format

local Main = {}
UI.Main = Main

local REFRESH_DELAY = 0.3 -- seconds of quiet after a change before searching again
-- The result groups that hold the hands' items; "Two-hander or a pair?" goes before the first of them on show.
Main.WEAPON_GROUPS = { twohand = true, onehand = true, mainhand = true, offhand = true, shield = true, holdable = true }

-- The tabs at the bottom of the window, in order.
Main.VIEWS = { { key = "slots", text = "By slot" }, { key = "doll", text = "Character" } }

-- The orders the "By slot" list's slots can be in, as the sort button's menu offers them (the user,
-- 2026-12-14: "a sort button that shows two options for now. Default: Show ordered how it currerntly is And a
-- new option to ordder by the highest upgrade value").
Main.SORTS = {
    { key = "slot", text = "Default order (head to feet, then weapons)" },
    { key = "upgrade", text = "Biggest upgrade first" },
}

local frame, list, listBar, status, settingsRow, resetButton
local pendingRefresh, pendingRedraw

local function allKinds()
    local all = 0
    for _, bitValue in pairs(ns.KIND) do
        all = all + bitValue
    end
    return all
end

local function toggleBit(mask, bitValue)
    if ns.HasBit(mask, bitValue) then
        return mask - bitValue
    end
    return mask + bitValue
end

-- Redraws the dropdowns' text and the level after a change made outside them (reset, a weight typed).
function Main.RefreshDropdowns()
    if settingsRow then
        settingsRow.Refresh()
    end
end

local function changed(key, value)
    Profile.Set(key, value)
    Main.Refresh()
end

local function factionName(faction)
    return UI.SettingsRow.FACTION_NAMES[faction] or "either faction"
end

-- The portrait's tooltip: what a click would put back, or that the search is already the character's.
local function portraitTip()
    local me = Profile.Player()
    local who = ("%s, %s, level %d"):format(ns.CLASS_NAMES[me.class] or tostring(me.class), factionName(me.faction), me.level or 0)
    if Profile.IsCharacter() then
        return ("The search is for your character: %s."):format(who)
    end
    return ("Back to your character: %s. Weights and filters stay as they are."):format(who)
end

-- The character's face in a gold ring, like the buttons on the minimap.
local function buildPortrait(f)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(31, 31)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local portrait = b:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(20, 20)
    portrait:SetPoint("TOPLEFT", 7, -5)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    b.portrait = portrait
    -- Greyed while there is nothing to put back, and still showing its tooltip.
    if b.SetMotionScriptsWhileDisabled then
        b:SetMotionScriptsWhileDisabled(true)
    end
    b:SetScript("OnClick", function()
        Profile.ResetToCharacter()
        Main.Refresh()
    end)
    UI.Explain(b, portraitTip)
    b:RegisterEvent("UNIT_PORTRAIT_UPDATE")
    b:RegisterEvent("PLAYER_ENTERING_WORLD")
    b:SetScript("OnEvent", function(_, event, unit)
        if event ~= "UNIT_PORTRAIT_UPDATE" or unit == "player" then
            Main.UpdatePortrait()
        end
    end)
    return b
end

function Main.UpdatePortrait()
    if resetButton and SetPortraitTexture then
        SetPortraitTexture(resetButton.portrait, "player")
    end
end

local function buildHeader(f)
    -- Faction, class, level and weights, for the character's own search.
    settingsRow = UI.SettingsRow.Create(f, function()
        return nil
    end, {
        weightsWidth = 96,
        editTip = "Change the stat weights the search uses, and save your own presets.",
    })
    settingsRow.faction:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -30)

    local filter = UI.IconButton(f, UI.Media("Filter"), function(self)
        MenuUtil.CreateContextMenu(self, Main.SourcesMenu)
    end)
    -- At the right end of the row (the user, 2026-12-10), level with the row's middle.
    local rowHeight = settingsRow.faction:GetHeight()
    if not rowHeight or rowHeight <= 0 or rowHeight > 40 then
        rowHeight = 26
    end
    filter:SetPoint("RIGHT", f, "TOPRIGHT", -10, -30 - rowHeight / 2)
    UI.Explain(filter, "Which kinds of source and which raids to show items from; items with no known source; items that need a rank, reputation or profession; and ignored items.")
    Main.filterButton = filter

    -- The order of the slots, left of the filter. Greyed on the Character tab, which has no order to change.
    local sort = UI.IconButton(f, UI.Media("Sort"), function(self)
        MenuUtil.CreateContextMenu(self, Main.SortMenu)
    end)
    sort:SetPoint("RIGHT", filter, "LEFT", -4, 0)
    if sort.SetMotionScriptsWhileDisabled then
        sort:SetMotionScriptsWhileDisabled(true)
    end
    UI.Explain(sort, function()
        if Main.View() == "doll" then
            return "The order of the slots in the By slot tab."
        end
        return "The order of the slots: the usual one, or the slot with the biggest upgrade first."
    end)
    Main.sortButton = sort

    resetButton = buildPortrait(f)
    resetButton:SetPoint("LEFT", settingsRow.editWeights, "RIGHT", 4, 0)

    -- What was found, along the bottom of the window (the user, 2026-12-10).
    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 9)
    status:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    Main.status = status

    Main.settingsRow = settingsRow
    Main.dropdowns = { class = settingsRow.class, faction = settingsRow.faction, weights = settingsRow.weights }
    Main.levelBox, Main.resetButton, Main.editWeightsButton = settingsRow.levelBox, resetButton, settingsRow.editWeights
end

-- The filter menu: a tick per source kind, a submenu with a tick per raid, items with no known source,
-- requirement filters, and ignored items (with how many there are; greyed when there are none to show).
function Main.SourcesMenu(_, root)
    root:CreateTitle("Show items from")
    for _, name in ipairs(ns.KIND_ORDER) do
        local bitValue = ns.KIND[name]
        root:CreateCheckbox(ns.KIND_LABELS[name], function()
            local kinds = Main.query and Main.query.kinds or allKinds()
            return ns.HasBit(kinds, bitValue)
        end, function()
            local kinds = Main.query and Main.query.kinds or allKinds()
            changed("kinds", toggleBit(kinds, bitValue))
        end, name)
    end
    Main.RaidsMenu(root)
    root:CreateDivider()
    root:CreateCheckbox("Items with no known source", function()
        return Main.query and Main.query.showUnknown
    end, function()
        changed("showUnknown", not (Main.query and Main.query.showUnknown))
    end)
    root:CreateDivider()
    root:CreateTitle("Also show")
    for _, name in ipairs(ns.REQ_ORDER) do
        local bitValue = ns.FLAG[name]
        root:CreateCheckbox(ns.REQ_LABELS[name], function()
            return not ns.HasBit(Main.query and Main.query.hideReq or 0, bitValue)
        end, function()
            changed("hideReq", toggleBit(Main.query and Main.query.hideReq or 0, bitValue))
        end, name)
    end
    local count = Main.ignoredCount or 0
    local ignored = root:CreateCheckbox(("Ignored items (%d)"):format(count), function()
        return Main.query and Main.query.showIgnored
    end, function()
        changed("showIgnored", not (Main.query and Main.query.showIgnored))
    end, "ignored")
    if count == 0 and ignored and ignored.SetEnabled then
        ignored:SetEnabled(false)
    end
end

-- The order chosen for the "By slot" list: "slot" or "upgrade". One choice for every character on the account.
function Main.Sort()
    return ns.db and ns.db.sort == "upgrade" and "upgrade" or "slot"
end

-- Chooses the order and shows the list in it, from its top.
function Main.SetSort(key)
    ns.db.sort = key == "upgrade" and "upgrade" or nil
    Main.Refresh()
    if list and Main.elements then
        Rows.SetScroll(list, 0)
    end
end

-- The sort menu: the orders, with a dot by the one chosen.
function Main.SortMenu(_, root)
    root:CreateTitle("Order the slots by")
    for _, s in ipairs(Main.SORTS) do
        root:CreateRadio(s.text, function()
            return Main.Sort() == s.key
        end, function()
            Main.SetSort(s.key)
        end, s.key)
    end
end

-- The raids submenu, so Naxxramas can go while it is not open yet (the user, 2026-12-10). Its label says how
-- many raids show when some are hidden.
function Main.RaidsMenu(root)
    local hidden = Main.query and Main.query.hideRaids or 0
    local shown = 0
    for _, name in ipairs(ns.RAID_ORDER) do
        if not ns.HasBit(hidden, ns.FLAG[name]) then
            shown = shown + 1
        end
    end
    local label = shown == #ns.RAID_ORDER and "Raids" or ("Raids (%d of %d)"):format(shown, #ns.RAID_ORDER)
    local raids = root:CreateButton(label)
    for _, name in ipairs(ns.RAID_ORDER) do
        local bitValue = ns.FLAG[name]
        raids:CreateCheckbox(ns.RAID_LABELS[name], function()
            return not ns.HasBit(Main.query and Main.query.hideRaids or 0, bitValue)
        end, function()
            changed("hideRaids", toggleBit(Main.query and Main.query.hideRaids or 0, bitValue))
        end, name)
    end
end

-- The tab being shown: "slots" or "doll". One choice for every character on the account.
function Main.View()
    return ns.db and ns.db.view == "doll" and "doll" or "slots"
end

-- The tabs hang below the window, as on the game's own windows. The game's tab template is used when this
-- client has it; otherwise plain buttons, with the chosen one lit.
local function buildTabs(f)
    local template = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("PanelTabButtonTemplate")
        and PanelTemplates_SetNumTabs and PanelTemplates_SetTab and true or false
    local tabs = {}
    for i, v in ipairs(Main.VIEWS) do
        local tab
        if template then
            tab = CreateFrame("Button", "ItemPlannerFrameTab" .. i, f, "PanelTabButtonTemplate")
            tab:SetID(i)
            tab:SetText(v.text)
            if PanelTemplates_TabResize then
                PanelTemplates_TabResize(tab, 0)
            end
        else
            tab = UI.Button(f, v.text, 96)
        end
        if i == 1 then
            tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, template and 2 or -2)
        else
            tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", template and 3 or 4, 0)
        end
        tab.view = v.key
        tab:SetScript("OnClick", function()
            Main.SetView(v.key)
        end)
        tabs[i] = tab
    end
    f.Tabs = tabs
    if template then
        PanelTemplates_SetNumTabs(f, #tabs)
    end
    Main.tabs, Main.tabTemplate = tabs, template

    -- The gear list window's button hangs below the window too, at the right, drawn like a tab (the user,
    -- 2026-12-10). It is not one of the tabs: it opens and closes that window, and is lit while it is open.
    local gearList
    if template then
        gearList = CreateFrame("Button", "ItemPlannerFrameGearListButton", f, "PanelTabButtonTemplate")
        gearList:SetText("Gear list")
        if PanelTemplates_TabResize then
            PanelTemplates_TabResize(gearList, 0)
        end
        if PanelTemplates_DeselectTab then
            PanelTemplates_DeselectTab(gearList)
        end
    else
        gearList = UI.Button(f, "Gear list", 96)
    end
    gearList:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -12, template and 2 or -2)
    gearList:SetScript("OnClick", function()
        UI.List.Toggle()
    end)
    UI.Explain(gearList, "The gear list window: a list's items slot by slot, with their totals, and its own class, level, faction and weights. Drag items onto it from the results, or find them by name.", true)
    Main.showListButton = gearList
end

-- The gear list button is lit while the gear list window is open.
function Main.GearListShown(open)
    local b = Main.showListButton
    if b then
        if open then
            b:LockHighlight()
        else
            b:UnlockHighlight()
        end
    end
end

local function selectTab(view)
    for i, tab in ipairs(Main.tabs) do
        if Main.tabTemplate then
            if tab.view == view then
                PanelTemplates_SetTab(frame, i)
            end
        elseif tab.view == view then
            tab:LockHighlight()
        else
            tab:UnlockHighlight()
        end
    end
end

-- The line along the bottom: what was found, how long the search took, and what is hidden.
local function updateStatus()
    local found = Main.found
    if not found then
        status:SetText("")
        return
    end
    local text
    if Main.View() == "doll" then
        text = ("%d items fit (%.0f ms). Click a slot to see all of its items."):format(found.total, found.ms)
    else
        text = ("%d items fit, best %d per slot%s (%.0f ms)."):format(found.total, ns.Options.Get("perSlot"),
            Main.Sort() == "upgrade" and ", biggest upgrade first" or "", found.ms)
    end
    local raids = found.raids == 1 and "1 raid item" or ("%d raid items"):format(found.raids)
    if found.hidden > 0 and found.raids > 0 then
        text = text .. (" %d with no known source and %s are hidden (see the filter button)."):format(found.hidden, raids)
    elseif found.hidden > 0 then
        text = text .. (" %d with no known source are hidden (see the filter button)."):format(found.hidden)
    elseif found.raids > 0 then
        text = text .. (" %s %s hidden (see the filter button)."):format(raids, found.raids == 1 and "is" or "are")
    end
    status:SetText(text)
end

-- Shows the "By slot" list or the Character tab.
local function applyView()
    local view = Main.View()
    list:SetShown(view == "slots")
    listBar:SetShown(view == "slots")
    UI.Doll.frame:SetShown(view == "doll")
    Main.sortButton:SetEnabled(view == "slots")
    selectTab(view)
    updateStatus()
    if view == "doll" then
        UI.Doll.Refresh(false)
    end
end

function Main.SetView(view)
    ns.db.view = view == "doll" and "doll" or nil
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
    end
    if frame then
        applyView()
    end
end

local function create()
    local f = UI.Window("ItemPlannerFrame", 620, 690, "ItemPlanner")
    f:SetPoint("CENTER")
    frame = f

    buildHeader(f)

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -64)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    list, listBar = Rows.CreateList(f.Inset)
    Main.list = list
    UI.Doll.Create(f.Inset)
    buildTabs(f)

    f:SetScript("OnShow", function()
        Main.UpdatePortrait()
        Main.Refresh()
    end)
    f:SetScript("OnHide", function()
        if UI.Slot and UI.Slot.Hide then
            UI.Slot.Hide()
        end
        if UI.Weights and UI.Weights.Hide then
            UI.Weights.Hide()
        end
        if UI.List and UI.List.Hide then
            UI.List.Hide()
        end
    end)
    f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    f:RegisterEvent("PLAYER_LEVEL_UP")
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:RegisterEvent("BANKFRAME_OPENED")
    f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
    f:SetScript("OnEvent", function(_, event)
        if event ~= "PLAYER_LEVEL_UP" then
            ns.Owned.Invalidate()
        end
        if not f:IsShown() then
            return
        end
        -- Bags and the bank change the ticks only; gear and level change the search.
        if event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
            Main.RedrawSoon()
        else
            Main.RefreshSoon()
        end
    end)
    Main.frame = f
    applyView()
    return f
end

-- What a result group is compared with: while the gear list window is open, its list's pick when the list
-- has items for the slot; otherwise what is worn.
function Main.CompareWith(data, query, slot)
    local _, list = UI.ShownList()
    return (list and ns.Lists.ComparePick(data, list, slot, query.weights)) or ns.Equipped.ForSlot(data, slot, query.weights)
end

Main.WEAPON_EXPLAIN = "The best two-hander against the best one-hander or main-hand weapon with the best "
    .. "shield, off-hand weapon or held item, their power added together. A second one-hander is not counted, "
    .. "as dual wielding depends on class and level. Ignored items are left out. Fill with best and the "
    .. "Character tab choose the same way."

-- What an item is, as the pair's line says it.
local PAIR_NOUNS = {
    onehand = "one-hander", mainhand = "main-hand weapon", offhand = "off-hand weapon", shield = "shield",
    holdable = "held item",
}

-- "Two-hander or a pair?": the best two-hander against the best one-hander or main-hand weapon with the best
-- off-hand item (Lists.WeaponOptions, the choice Fill with best and the Character tab make). The elements for
-- the main list: a header saying which has more power, then a row for each way to fill the hands. nil when
-- the results do not have both a two-hander and a one-hander or main-hand weapon.
function Main.WeaponChoice(results)
    local two, one, off = ns.Lists.WeaponOptions(results)
    if not (two and one) then
        return nil
    end
    local function power(p)
        return Format.Number(Rows.Round(p))
    end
    local function part(r)
        return (PAIR_NOUNS[ns.Lists.GroupOf(r.item)] or "item") .. " " .. power(r.power)
    end
    local pair = one.power + (off and off.power or 0)
    local gap = Rows.Round(math.abs(two.power - pair))
    local verdict
    if gap == 0 then
        verdict = "Both have the same power."
    elseif two.power > pair then
        verdict = ("The two-hander has %s more power."):format(Format.Number(gap))
    else
        verdict = ("The pair has %s more power."):format(Format.Number(gap))
    end
    local pairDetail = off and ("The best pair: %s + %s"):format(part(one), part(off))
        or ("The best pair: %s, nothing for the off hand"):format(part(one))
    return {
        {
            kind = "header", title = "Two-hander or a pair?", info = "|cff1eff00" .. verdict .. "|r",
            explain = { title = "Two-hander or a pair?", text = Main.WEAPON_EXPLAIN },
        },
        {
            kind = "choice", results = { two }, title = "The best two-hander", detail = "The best two-hander",
            power = two.power, best = gap > 0 and two.power > pair, explain = Main.WEAPON_EXPLAIN,
        },
        {
            kind = "choice", results = { one, off }, title = "The best pair", detail = pairDetail,
            power = pair, best = gap > 0 and pair > two.power, explain = Main.WEAPON_EXPLAIN,
        },
    }
end

-- How much the best item of a slot group gains on what the group is compared with: the difference its row
-- shows. nil for a group listed by item level, whose rows show none, and for one with only ignored items.
function Main.Gain(slot, found, equipped)
    if ns.BY_ITEM_LEVEL[slot] then
        return nil
    end
    for _, r in ipairs(found) do
        if not r.ignored then
            return r.power - (equipped and equipped.power or 0)
        end
    end
    return nil
end

-- The rows for the main list: per slot group with results, a header and the best few. sort "upgrade" puts the
-- group that gains the most (Main.Gain) first, and the groups with no gain to show last, in their usual order;
-- any other sort is the usual order. The first weapon group on the list starts with Main.WeaponChoice when
-- there is one.
function Main.Elements(data, query, results, sort)
    local elements, total = {}, 0
    local perSlot = ns.Options.Get("perSlot")
    local weaponChoice = Main.WeaponChoice(results)
    local groups = {}
    for _, slot in ipairs(ns.SLOT_ORDER) do
        local found = results[slot]
        if #found > 0 then
            total = total + #found
            local equipped = Main.CompareWith(data, query, slot)
            groups[#groups + 1] = {
                slot = slot, found = found, equipped = equipped, place = #groups + 1, gain = Main.Gain(slot, found, equipped),
            }
        end
    end
    if sort == "upgrade" then
        table.sort(groups, function(a, b)
            if (a.gain == nil) ~= (b.gain == nil) then
                return a.gain ~= nil
            end
            if a.gain and a.gain ~= b.gain then
                return a.gain > b.gain
            end
            return a.place < b.place
        end)
    end
    for _, g in ipairs(groups) do
        if weaponChoice and Main.WEAPON_GROUPS[g.slot] then
            for _, e in ipairs(weaponChoice) do
                elements[#elements + 1] = e
            end
            weaponChoice = nil
        end
        elements[#elements + 1] = {
            kind = "header", slot = g.slot, count = #g.found, equipped = g.equipped, showMore = #g.found > perSlot,
        }
        for i = 1, math.min(perSlot, #g.found) do
            elements[#elements + 1] = { kind = "item", slot = g.slot, result = g.found[i], equipped = g.equipped }
        end
    end
    if total == 0 then
        elements[#elements + 1] = {
            kind = "note", text = "Nothing fits these filters. Try a higher level, another faction or more sources.",
        }
    end
    return elements, total
end

-- Ignored items that pass every other filter: the ones "Ignored items" in the filter menu would bring back,
-- or has.
function Main.IgnoredCount(results, rejected, showIgnored)
    local count = 0
    if showIgnored then
        for _, found in pairs(results) do
            for _, r in ipairs(found) do
                if r.ignored then
                    count = count + 1
                end
            end
        end
    else
        for _, counts in pairs(rejected) do
            count = count + (counts.ignored or 0)
        end
    end
    return count
end

-- How many ignored items the filter menu could show. With none left to show, showing them turns itself off,
-- so the next item ignored leaves the list as expected.
local function updateIgnored(query, results, rejected)
    local count = Main.IgnoredCount(results, rejected, query.showIgnored)
    if count == 0 and query.showIgnored then
        Profile.Set("showIgnored", false)
        query.showIgnored = false
    end
    Main.ignoredCount = count
end

function Main.Refresh()
    if pendingRefresh then
        pendingRefresh:Cancel()
        pendingRefresh = nil
    end
    if not frame or not frame:IsShown() then
        return
    end
    local query = Profile.Query()
    Main.query = query
    local isCharacter = Profile.IsCharacter()
    resetButton:SetEnabled(not isCharacter)
    resetButton.portrait:SetDesaturated(isCharacter)
    resetButton.portrait:SetAlpha(isCharacter and 0.6 or 1)
    Main.RefreshDropdowns()

    local data, problem = ns.Data.Load()
    if not data then
        -- Said in the "By slot" list, whichever tab was chosen.
        Main.results, Main.found, Main.ignoredCount = nil, nil, 0
        Rows.SetElements(list, { { kind = "note", text = problem } })
        list:Show()
        listBar:Show()
        UI.Doll.frame:Hide()
        status:SetText("")
        return
    end
    local started = debugprofilestop()
    local results, rejected = ns.Search.All(data, query)
    local elements, total = Main.Elements(data, query, results, Main.Sort())
    Main.searchMs = debugprofilestop() - started
    Main.results, Main.rejected = results, rejected
    Rows.SetElements(list, elements, true)
    Main.elements = elements
    updateIgnored(query, results, rejected)

    local hidden, raids = 0, 0
    for _, counts in pairs(rejected) do
        hidden = hidden + (counts["unknown source"] or 0)
        raids = raids + (counts.raid or 0)
    end
    Main.found = { total = total, ms = Main.searchMs, hidden = hidden, raids = raids }
    if Main.View() == "doll" and not UI.Doll.frame:IsShown() then
        applyView() -- back from the note about the database
    else
        updateStatus()
        UI.Doll.Refresh(true)
    end
    if UI.Slot and UI.Slot.Refresh then
        UI.Slot.Refresh(true)
    end
    if UI.Weights and UI.Weights.Refresh then
        UI.Weights.Refresh()
    end
    if UI.List and UI.List.Refresh then
        UI.List.Refresh()
    end
end

-- Draws the rows again from the last search: ticks and marks change, the ranking does not.
function Main.Redraw()
    if pendingRedraw then
        pendingRedraw:Cancel()
        pendingRedraw = nil
    end
    if frame and frame:IsShown() and Main.elements then
        Rows.SetElements(list, Main.elements, true)
        UI.Doll.Redraw()
    end
end

function Main.RedrawSoon()
    if pendingRefresh then
        return -- a search is coming, and it draws the rows
    end
    if pendingRedraw then
        pendingRedraw:Cancel()
    end
    pendingRedraw = C_Timer.NewTimer(REFRESH_DELAY, function()
        pendingRedraw = nil
        UI.RedrawAll()
    end)
end

-- Searches again once the player stops changing things for a moment.
function Main.RefreshSoon()
    if pendingRefresh then
        pendingRefresh:Cancel()
    end
    pendingRefresh = C_Timer.NewTimer(REFRESH_DELAY, function()
        pendingRefresh = nil
        Main.Refresh()
    end)
end

function Main.Toggle()
    local f = frame or create()
    f:SetShown(not f:IsShown())
end

function Main.Show()
    local f = frame or create()
    f:Show()
end

-- The addon compartment (the addons button by the minimap) calls this, named in the TOC.
function ItemPlanner_OnAddonCompartmentClick()
    Main.Toggle()
end
