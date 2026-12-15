-- The full ranked list for one slot group ("Show all" on a slot header), or every suffix of one item
-- (the row's right-click menu). It uses the main window's latest search, so the filters are the same. A
-- name filter narrows the slot's list, and a tick beside it lists the items of every level.

local _, ns = ...
local UI, Rows = ns.UI, ns.UI.Rows

local Slot = {}
UI.Slot = Slot

local frame, list, everySuffix, everySuffixLabel, back, status, filterBox, filterLabel, anyLevel
-- slot, itemID (every suffix of one item), backScroll (where the slot list was), wide (the every-level search)
local state = {}

Slot.ANY_LEVEL_EXPLAIN = "Every level: also list the items above the level chosen in the main window, with their "
    .. "level in red. The other filters stay as they are."

-- The name filter as typed, without spaces at the ends.
local function filterText()
    return (filterBox:GetText() or ""):match("^%s*(.-)%s*$")
end

local function create()
    local f = UI.Window("ItemPlannerSlotFrame", 540, 600)
    -- Against the main window's left side: the gear list window has its right (the user, 2026-12-14).
    if UI.Main.frame then
        f:SetPoint("TOPRIGHT", UI.Main.frame, "TOPLEFT", -8, 0)
    else
        f:SetPoint("CENTER")
    end

    everySuffix = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    everySuffix:SetSize(24, 24)
    everySuffix:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
    everySuffixLabel = UI.Label(f, "Every suffix as its own row", "GameFontHighlightSmall")
    everySuffixLabel:SetPoint("LEFT", everySuffix, "RIGHT", 2, 0)
    everySuffix:SetScript("OnClick", function()
        Slot.Refresh(false)
    end)

    -- Lists the slot's items of every level, to find one that is still out of reach. It has no label: the
    -- tooltip says what it does.
    anyLevel = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    anyLevel:SetSize(24, 24)
    anyLevel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -28)
    anyLevel:SetHitRectInsets(0, 0, 0, 0)
    anyLevel:SetScript("OnClick", function()
        Slot.Refresh(false)
    end)
    UI.Explain(anyLevel, Slot.ANY_LEVEL_EXPLAIN)

    -- Narrows the list to names holding the text, as it is typed.
    filterBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    filterBox:SetSize(170, 20)
    filterBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, -30)
    filterBox:SetAutoFocus(false)
    filterBox:SetMaxLetters(60)
    filterLabel = UI.Label(f, "Filter by name")
    filterLabel:SetPoint("RIGHT", filterBox, "LEFT", -10, 0)
    filterBox:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            Slot.Refresh(false)
        end
    end)
    filterBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    filterBox:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then
            Slot.ClearFilter()
        else
            self:ClearFocus()
        end
    end)
    UI.Explain(filterBox, "Type part of a name, like Sentry or Monkey. To find one suffix, tick \"Every suffix as its own row\" too. "
        .. "To find an item above your level, tick the box on the right. Escape clears it.")

    -- In the every-suffix view, back to the slot's list where it was.
    back = UI.Button(f, "Back", 80, function()
        Slot.Back()
    end)
    back:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -29)

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -56)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    list = Rows.CreateList(f.Inset)
    Slot.list, Slot.everySuffix, Slot.backButton, Slot.filterBox, Slot.anyLevel = list, everySuffix, back, filterBox, anyLevel

    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    status:SetJustifyH("LEFT")
    Slot.status = status
    frame = f
    Slot.frame = f
    return f
end

-- The rows: a header with what is worn, then every result (or every suffix of every result, or of one item).
-- filter: only names holding this text (any case). wide: the results are of every level, so each row marks a
-- level above the query's. Returns the elements, the rows shown, and the rows there would be without the filter.
function Slot.Elements(data, query, results, slot, itemID, expand, filter, wide)
    local equipped = UI.Main.CompareWith(data, query, slot)
    local rows = {}
    for _, r in ipairs(results or {}) do
        if not itemID or r.id == itemID then
            if expand or itemID then
                for _, v in ipairs(ns.Search.Variants(data, r.id, r.item, query.weights, r.ignored)) do
                    rows[#rows + 1] = v
                end
            else
                rows[#rows + 1] = r
            end
        end
    end
    if expand and not itemID then
        ns.Search.Sort(rows, ns.BY_ITEM_LEVEL[slot])
    end
    local all = #rows
    local needle = filter and filter ~= "" and filter:lower() or nil
    if needle then
        local kept = {}
        for _, r in ipairs(rows) do
            if ns.Search.NameHas(data, r, needle) then
                kept[#kept + 1] = r
            end
        end
        rows = kept
    end
    local elements = { { kind = "header", slot = slot, count = #rows, equipped = equipped } }
    for _, r in ipairs(rows) do
        elements[#elements + 1] = { kind = "item", slot = slot, result = r, equipped = equipped, level = wide and query.level or nil }
    end
    if #rows == 0 then
        local text = "Nothing fits these filters."
        if needle and all > 0 then
            text = ("No name here holds \"%s\"."):format(filter)
        end
        elements[#elements + 1] = { kind = "note", text = text }
    end
    return elements, #rows, all
end

-- Empties the name filter and shows the whole list again.
function Slot.ClearFilter()
    if filterBox then
        filterBox:SetText("")
        Slot.Refresh(false)
    end
end

-- The slot's items of every level: the main window's search with its level limit lifted. Kept until the main
-- window searches again, so typing in the name filter does not search each time.
local function everyLevel(data, query, slot)
    local w = state.wide
    if not (w and w.slot == slot and w.from == UI.Main.results) then
        local q = {}
        for k, v in pairs(query) do
            q[k] = v
        end
        q.slot, q.level = slot, ns.Profile.MaxLevel()
        w = { slot = slot, from = UI.Main.results, results = ns.Search.Slot(data, q) }
        state.wide = w
    end
    return w.results
end

-- Shows the latest search. keepScroll: stay where the list was (the filters changed, not the view).
function Slot.Refresh(keepScroll)
    if not frame or not frame:IsShown() then
        return
    end
    local data, query, results = ns.data, UI.Main.query, UI.Main.results
    if not (data and query and results) then
        frame:Hide()
        return
    end
    local slot, itemID = state.slot, state.itemID
    local expand = everySuffix:GetChecked() and true or false
    local wide = anyLevel:GetChecked() and true or false
    if not wide then
        state.wide = nil
    end
    -- The name filter is for the slot's list; every suffix of one item shows them all.
    local filter = not itemID and filterText() or nil
    local found = wide and everyLevel(data, query, slot) or results[slot]
    local elements, count, all = Slot.Elements(data, query, found, slot, itemID, expand, filter, wide)
    Rows.SetElements(list, elements, keepScroll)
    Slot.elements = elements
    local item = itemID and data.items[itemID]
    local slotName = (ns.SLOT_LABELS[slot] or slot):lower()
    local className = ns.CLASS_NAMES[query.class] or tostring(query.class)
    if item then
        frame:SetTitle(("%s: every suffix"):format(item[ns.F.NAME]))
    elseif wide then
        frame:SetTitle(("Best %s for a %s, every level"):format(slotName, className))
    else
        frame:SetTitle(("Best %s for a level %d %s"):format(slotName, query.level, className))
    end
    everySuffix:SetShown(item == nil)
    everySuffixLabel:SetShown(item == nil)
    filterBox:SetShown(item == nil)
    filterLabel:SetShown(item == nil)
    anyLevel:SetShown(item == nil)
    back:SetShown(item ~= nil)
    UI.Explain(back, ("Back to every %s item."):format(slotName))
    if item and count == 0 then
        status:SetText("This item no longer fits the filters.")
    elseif filter and filter ~= "" then
        status:SetText(("%d of %d rows%s hold \"%s\"."):format(count, all, wide and " of every level" or "", filter))
    else
        status:SetText(("%d rows%s."):format(count, wide and " of every level" or ""))
    end
end

-- The whole ranked list for a slot group. Another slot than before starts with no name filter and at the main
-- window's level.
function Slot.Open(slot)
    local f = frame or create()
    if state.slot ~= slot then
        filterBox:SetText("")
        anyLevel:SetChecked(false)
    end
    state.slot, state.itemID, state.backScroll = slot, nil, nil
    f:Show()
    Slot.Refresh(false)
end

-- Every suffix of one item, ranked. From the slot's own list, Back returns to the same place in it.
function Slot.OpenItem(slot, itemID)
    local f = frame or create()
    local fromList = f:IsShown() and state.itemID == nil and state.slot == slot
    state.backScroll = fromList and Rows.GetScroll(list) or nil
    state.slot, state.itemID = slot, itemID
    f:Show()
    Slot.Refresh(false)
end

-- From every suffix of one item back to the slot's list.
function Slot.Back()
    local scroll = state.backScroll
    state.itemID, state.backScroll = nil, nil
    Slot.Refresh(false)
    Rows.SetScroll(list, scroll)
end

-- Draws the rows again without changing them (a tick changed).
function Slot.Redraw()
    if frame and frame:IsShown() and Slot.elements then
        Rows.SetElements(list, Slot.elements, true)
    end
end

function Slot.Hide()
    if frame then
        frame:Hide()
    end
end
