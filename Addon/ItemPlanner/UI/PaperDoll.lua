-- The main window's Character tab: the best item for each slot, laid out like the character screen. Head to
-- wrist go down the left, hands to trinkets down the right, and the weapons sit below. Clicking a slot lists
-- all of its items in the middle. It uses the main window's latest search, so the filters are the same.
-- A slot's item has the same tooltip, right-click menu, Shift- and Ctrl-click and dragging as a row.

local _, ns = ...
local UI, Rows, F = ns.UI, ns.UI.Rows, ns.F

local Doll = {}
UI.Doll = Doll

local SIZE, GAP = 40, 8
local QUESTION_MARK = 134400
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"

-- Each slot: key, the search groups it shows, which of the results it shows (rings and trinkets have two),
-- the game's name for the slot (for its empty-slot picture) and a label when the group's own does not fit.
Doll.LEFT = {
    { key = "head", groups = { "head" }, inv = "HeadSlot" },
    { key = "neck", groups = { "neck" }, inv = "NeckSlot" },
    { key = "shoulder", groups = { "shoulder" }, inv = "ShoulderSlot" },
    { key = "back", groups = { "back" }, inv = "BackSlot" },
    { key = "chest", groups = { "chest" }, inv = "ChestSlot" },
    { key = "shirt", groups = { "shirt" }, inv = "ShirtSlot" },
    { key = "wrist", groups = { "wrist" }, inv = "WristSlot" },
}
Doll.RIGHT = {
    { key = "hands", groups = { "hands" }, inv = "HandsSlot" },
    { key = "waist", groups = { "waist" }, inv = "WaistSlot" },
    { key = "legs", groups = { "legs" }, inv = "LegsSlot" },
    { key = "feet", groups = { "feet" }, inv = "FeetSlot" },
    { key = "finger1", groups = { "finger" }, nth = 1, inv = "Finger0Slot", label = "Ring" },
    { key = "finger2", groups = { "finger" }, nth = 2, inv = "Finger1Slot", label = "Second ring" },
    { key = "trinket1", groups = { "trinket" }, nth = 1, inv = "Trinket0Slot", label = "Trinket" },
    { key = "trinket2", groups = { "trinket" }, nth = 2, inv = "Trinket1Slot", label = "Second trinket" },
}
Doll.WEAPONS = {
    { key = "mainhand", groups = { "twohand", "onehand", "mainhand" }, inv = "MainHandSlot", label = "Main hand" },
    { key = "offhand", groups = { "offhand", "shield", "holdable" }, inv = "SecondaryHandSlot", label = "Off hand" },
    { key = "ranged", groups = { "ranged", "relic" }, inv = "RangedSlot", label = "Ranged or relic" },
}
Doll.DEF = {}
for _, side in ipairs({ Doll.LEFT, Doll.RIGHT, Doll.WEAPONS }) do
    for _, def in ipairs(side) do
        def.label = def.label or ns.SLOT_LABELS[def.groups[1]]
        Doll.DEF[def.key] = def
    end
end

Doll.selected = "chest"

local frame, list, buttons

-- The item each slot shows, from Search.All's results: the best that is not ignored (the second best for the
-- second ring and trinket); weapons as Lists.BestWeapons chooses them; a ranged weapon, or else a relic.
-- Returns key => result, and key => why a slot is empty when the reason is not "nothing fits".
function Doll.Picks(results)
    local picks, why = {}, {}
    for key, def in pairs(Doll.DEF) do
        if #def.groups == 1 then
            picks[key] = ns.Lists.Usable(results, def.groups[1])[def.nth or 1]
        end
    end
    local main, off, two = ns.Lists.BestWeapons(results)
    picks.mainhand, picks.offhand = main, off
    if two then
        why.offhand = "The main hand is a two-hander."
    end
    picks.ranged = ns.Lists.Usable(results, "ranged")[1] or ns.Lists.Usable(results, "relic")[1]
    return picks, why
end

-- The rows in the middle for a slot: each of its groups with results, as the slot window shows them.
function Doll.Elements(data, query, results, def)
    local elements = {}
    for _, group in ipairs(def.groups) do
        local found = results[group] or {}
        if #found > 0 then
            local equipped = UI.Main.CompareWith(data, query, group)
            elements[#elements + 1] = { kind = "header", slot = group, count = #found, equipped = equipped }
            for _, r in ipairs(found) do
                elements[#elements + 1] = { kind = "item", slot = group, result = r, equipped = equipped }
            end
        end
    end
    if #elements == 0 then
        elements[1] = { kind = "header", slot = def.groups[1], title = def.label, info = "" }
        elements[2] = { kind = "note", text = "Nothing fits this slot for these filters." }
    end
    return elements
end

local function qualityColor(quality)
    local hex = ns.QUALITY_COLORS[quality] or "ffffffff"
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

-- The game's picture of an empty slot, as on the character screen.
local function emptyTexture(inv)
    if GetInventorySlotInfo then
        local ok, _, texture = pcall(GetInventorySlotInfo, inv)
        if ok and texture then
            return texture
        end
    end
    return EMPTY_SLOT
end

function Doll.OnEnter(button)
    if UI.Drag.Current() then
        return
    end
    local def = button.def
    if button.element then
        Rows.OnEnter(button)
        GameTooltip:AddLine(("Click to list every item for %s."):format(def.label:lower()), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    else
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:AddLine(def.label, 1, 0.82, 0)
        GameTooltip:AddLine(button.why or "Nothing fits this slot for these filters.", 1, 1, 1, true)
        GameTooltip:Show()
    end
end

-- A plain click shows the slot's items; right-click, Shift- and Ctrl-click act on its item as on a row.
function Doll.OnClick(button, mouse)
    if mouse == "LeftButton" and not (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
        Doll.Select(button.def.key)
    elseif button.element then
        Rows.OnClick(button, mouse)
    end
end

local function makeSlot(parent, def)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIZE, SIZE)
    b.def = def
    b.itemPlannerShowsPower = true -- its tooltip is a row's, which shows the power
    b.empty = emptyTexture(def.inv)
    -- Gold around the slot whose items are listed.
    b.selected = b:CreateTexture(nil, "BACKGROUND")
    b.selected:SetPoint("TOPLEFT", -3, 3)
    b.selected:SetPoint("BOTTOMRIGHT", 3, -3)
    b.selected:SetColorTexture(1, 0.82, 0, 0.9)
    -- The item's quality colour shows as a thin frame around its icon.
    b.border = b:CreateTexture(nil, "BORDER")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetSize(16, 16)
    b.tick:SetPoint("BOTTOMRIGHT", 4, -4)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnEnter", Doll.OnEnter)
    b:SetScript("OnLeave", Rows.OnLeave)
    b:SetScript("OnClick", Doll.OnClick)
    b:SetScript("OnDragStart", Rows.OnDragStart)
    b:SetScript("OnDragStop", Rows.OnDragStop)
    return b
end

-- Builds the tab inside parent (the main window's inset). Hidden until the tab is chosen.
function Doll.Create(parent)
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    buttons = {}
    for i, def in ipairs(Doll.LEFT) do
        local b = makeSlot(frame, def)
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -10 - (i - 1) * (SIZE + GAP))
        buttons[#buttons + 1] = b
    end
    for i, def in ipairs(Doll.RIGHT) do
        local b = makeSlot(frame, def)
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -10 - (i - 1) * (SIZE + GAP))
        buttons[#buttons + 1] = b
    end
    for i, def in ipairs(Doll.WEAPONS) do
        local b = makeSlot(frame, def)
        b:SetPoint("BOTTOM", frame, "BOTTOM", (i - 2) * (SIZE + GAP + 4), 10)
        buttons[#buttons + 1] = b
    end

    local center = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    center:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + SIZE + 12, -10)
    center:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(10 + SIZE + 12), 10 + SIZE + 12)
    list = Rows.CreateList(center)

    frame:Hide()
    Doll.frame, Doll.list, Doll.buttons = frame, list, buttons
    return frame
end

-- The slot's button, by key.
function Doll.Button(key)
    for _, b in ipairs(buttons or {}) do
        if b.def.key == key then
            return b
        end
    end
end

-- Shows the latest search. keepScroll: stay where the middle list was.
function Doll.Refresh(keepScroll)
    if not frame or not frame:IsShown() then
        return
    end
    local data, query, results = ns.data, UI.Main.query, UI.Main.results
    if not (data and query and results) then
        return
    end
    local picks, why = Doll.Picks(results)
    for _, b in ipairs(buttons) do
        local r = picks[b.def.key]
        b.why = why[b.def.key]
        b.selected:SetShown(b.def.key == Doll.selected)
        b.tick:Hide()
        if r then
            local group = ns.Lists.GroupOf(r.item)
            b.element = { kind = "item", slot = group, result = r, equipped = UI.Main.CompareWith(data, query, group) }
            b.icon:SetTexture((C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.id)) or QUESTION_MARK)
            b.icon:SetAlpha(1)
            b.border:SetColorTexture(qualityColor(r.item[F.QUALITY]))
            local tick = Rows.TICKS[Rows.TickOf(data, r)]
            if tick then
                b.tick:SetTexture(tick.texture)
                b.tick:SetDesaturated(tick.grey)
                b.tick:Show()
            end
        else
            b.element = nil
            b.icon:SetTexture(b.empty)
            b.icon:SetAlpha(0.6)
            b.border:SetColorTexture(0.2, 0.2, 0.2, 1)
        end
    end
    local elements = Doll.Elements(data, query, results, Doll.DEF[Doll.selected])
    Rows.SetElements(list, elements, keepScroll)
    Doll.elements = elements
end

-- Lists every item for one slot in the middle.
function Doll.Select(key)
    if Doll.DEF[key] then
        Doll.selected = key
        Doll.Refresh(false)
    end
end

-- Draws again from the last search (a tick changed).
function Doll.Redraw()
    Doll.Refresh(true)
end
