-- The gear list window, beside the main window. At the top, the list menu (every list, a new one, an import)
-- with New, Copy, Rename and Delete; Rename opens a name box in the menu's place. Under it the list's own
-- faction, class, level and weights (UI/SettingsRow.lua), which the main window's search does not share. Then
-- an item can be found by name, or the list filled with the best items for its settings. Below, the list's
-- items slot by slot (picks first, then alternatives), each with its planned enchant, and the totals of the
-- picks and their enchants. At the bottom, the Talents button opens the list's talent plan (UI/TalentsWindow.lua)
-- and the words beside it say what the plan comes to at the list's level.

local _, ns = ...
local UI, Rows, Lists, Profile, Format = ns.UI, ns.UI.Rows, ns.Lists, ns.Profile, ns.Format

local L = {}
UI.List = L

local FIND_DELAY = 0.3 -- seconds of quiet in the find box before searching
L.FIND_LIMIT = 50
-- Weapon damage, speed and DPS mean nothing added up across slots (nor do their copies per kind of weapon).
local NOT_TOTALLED = { dps = true, speed = true, weapondmg = true }

local frame, list, listDrop, renameBox, settingsRow, findBox, newButton, renameButton, copyButton, deleteButton
local clearButton, fillButton, totals, status, dropOverlay, exportButton, importButton, talentsButton, talentsText
local deleteArmed   -- the list id a first click on Delete was for
local renaming      -- the name box is open in the list menu's place
local pendingFind
local shownMode     -- what the list showed last ("find", or a list id), to keep its scroll place only for the same
L.findText = ""

local function setStatus(text, ok)
    status:SetText(text or "")
    if ok == false then
        status:SetTextColor(1, 0.4, 0.4)
    else
        status:SetTextColor(0.8, 0.8, 0.8)
    end
end

-- After a list was made, renamed, copied, deleted or chosen: every window shows it.
local function listsChanged()
    UI.RefreshAll()
    if UI.Main and UI.Main.RefreshDropdowns then
        UI.Main.RefreshDropdowns()
    end
    if UI.Weights and UI.Weights.Refresh then
        UI.Weights.Refresh(true)
    end
end
L.ListsChanged = listsChanged

-- A message on the window's bottom line; ok false shows it in red.
function L.Say(text, ok)
    if status then
        setStatus(text, ok)
    end
end

-- The rows for a list: per slot with items, a header, then the items in the player's order.
function L.Elements(data, gearList, weights)
    local elements = {}
    for _, def in ipairs(Lists.SLOTS) do
        local entries = gearList.slots[def.key]
        if entries and #entries > 0 then
            local extra = #entries - def.picks
            elements[#elements + 1] = {
                kind = "header", title = def.label, listSlot = def.key,
                info = extra > 0 and ("|cff9d9d9d%d %s|r"):format(extra, extra == 1 and "alternative" or "alternatives") or "",
            }
            for i, e in ipairs(entries) do
                local item = data.items[e.id]
                local entry = {
                    list = gearList, slot = def.key, index = i, role = Lists.RoleText(def.key, i),
                    why = Lists.NotCounted(data, gearList, def.key, i), weights = weights,
                    enchant = e.enchant, enchantWhy = Lists.EnchantProblem(data, e, gearList),
                    enchantPower = e.enchant and ns.Score.Of(ns.Enchants.Stats(data, e.enchant), weights) or 0,
                }
                if item then
                    local stats = ns.Stats.ForItem(data, item, e.bonus)
                    elements[#elements + 1] = {
                        kind = "item", slot = Lists.GroupOf(item), noDiff = true, listEntry = entry,
                        result = { id = e.id, item = item, bonus = e.bonus, stats = stats, power = ns.Score.Of(stats, weights) },
                    }
                else
                    elements[#elements + 1] = {
                        kind = "note", listEntry = entry,
                        text = ("|cff9d9d9dItem %d is not in this database. Right-click to remove it.|r"):format(e.id),
                    }
                end
            end
        end
    end
    if #elements == 0 then
        elements[1] = {
            kind = "note",
            text = "Nothing on this list yet. Right-click an item in the results, or find one by name above.",
        }
    end
    return elements
end

-- The rows for a name search.
function L.FindElements(data, text, weights)
    local found, total = ns.Search.ByName(data, text, weights, L.FIND_LIMIT)
    local note
    if total == 0 then
        note = ("No item's name holds \"%s\"."):format(text)
    elseif total > #found then
        note = ("The first %d of %d items. Right-click one to put it on a list."):format(#found, total)
    else
        note = ("%d %s. Right-click one to put it on a list."):format(total, total == 1 and "item" or "items")
    end
    local elements = { { kind = "note", text = note } }
    for _, r in ipairs(found) do
        elements[#elements + 1] = { kind = "item", slot = Lists.GroupOf(r.item), result = r, noDiff = true }
    end
    return elements
end

-- "Total power 41.5 from 3 picks." ("and 2 enchants" when they have some) and the stats of the picks and their
-- enchants added up, in the weights window's order.
function L.TotalsText(data, gearList, weights)
    local stats, power, count, enchanted = Lists.Totals(data, gearList, weights)
    if count == 0 then
        return "Nothing picked yet: the first item in each slot is its pick (the first two for rings and trinkets)."
    end
    local parts = {}
    for _, group in ipairs(ns.Weights.GROUPS) do
        for _, stat in ipairs(group.stats) do
            local v = stats[stat]
            if v and v ~= 0 and not NOT_TOTALLED[stat] and not ns.Stats.WEAPON_KIND_KEYS[stat] then
                parts[#parts + 1] = ns.Weights.STAT_LABELS[stat] .. " " .. Format.Number(Rows.Round(v))
            end
        end
    end
    local enchantText = enchanted > 0 and (" and %d %s"):format(enchanted, enchanted == 1 and "enchant" or "enchants") or ""
    return ("Total power %s from %d %s%s.\n%s"):format(Format.Number(Rows.Round(power)), count,
        count == 1 and "pick" or "picks", enchantText, table.concat(parts, ", "))
end

-- "21/10/0 at level 40, Beast Mastery": the list's talent plan as far as the list's level; "No talents planned".
function L.TalentsText(gearList)
    local picks = Lists.Talents(gearList)
    local index = ns.Talents.For(gearList.class)
    if #picks == 0 or not index then
        return "No talents planned"
    end
    local split, main = ns.Talents.Split(index, ns.Talents.State(picks, ns.Talents.PicksAt(gearList.level)))
    return ("%s at level %d%s"):format(split, gearList.level, main and (", " .. main) or "")
end

-- The talents window changed the plan: the words beside the Talents button follow.
function L.TalentsChanged()
    if frame and frame:IsShown() and talentsText then
        local _, active = Lists.Active()
        talentsText:SetText(active and L.TalentsText(active) or "")
    end
end

-- ------------------------------------------------------------------ choosing, naming

-- The window always shows a list while there is one: with none chosen (the first time, or after a delete),
-- the first by name. Returns the chosen id and list.
local chooseOne = Lists.Choose

-- Closes the name box, back to the list menu.
local function stopRename()
    renaming = false
    if renameBox then
        renameBox:ClearFocus()
        renameBox:Hide()
        listDrop:Show()
        renameButton:SetText("Rename")
    end
end

-- Opens the name box in the list menu's place, with the chosen list's name selected to type over.
function L.StartRename()
    local _, active = Lists.Active()
    if not active or not renameBox then
        return
    end
    renaming = true
    listDrop:Hide()
    renameBox:SetText(active.name)
    renameBox:Show()
    renameBox:SetFocus()
    renameBox:HighlightText()
    renameButton:SetText("Save")
end

-- Gives the chosen list the name typed; on a refusal the box stays open to try again.
function L.SaveName()
    local id, active = Lists.Active()
    if not active then
        stopRename()
        return
    end
    local typed = (renameBox:GetText() or ""):match("^%s*(.-)%s*$")
    if typed == active.name then
        stopRename()
        return
    end
    local ok, message = Lists.Rename(id, typed)
    setStatus(message, ok)
    if ok then
        stopRename()
        listsChanged()
    else
        renameBox:SetFocus()
    end
end

-- Shows another list.
function L.Choose(id)
    stopRename()
    deleteArmed = nil
    Lists.Select(id)
    setStatus("")
    listsChanged()
end

-- The list menu: every list, then a new one and an import.
function L.ListMenu(_, root)
    local current = Lists.Active()
    local all = Lists.All()
    for _, e in ipairs(all) do
        root:CreateRadio(e.list.name, function()
            return current == e.id
        end, function()
            L.Choose(e.id)
        end, e.id)
    end
    if #all > 0 then
        root:CreateDivider()
    end
    root:CreateButton("New list", function()
        L.NewList()
    end)
    root:CreateButton("Import a list...", function()
        UI.ShareWindow.ShowImport()
    end)
end

-- A new list with the main window's class, level, faction and weights, chosen. Without a name it is called
-- "New list" and the name box opens to name it.
function L.NewList(name)
    local typed = (name or ""):match("^%s*(.-)%s*$")
    local id, message = Lists.Create(typed ~= "" and typed or Lists.FreeName("New list"))
    L.Show()
    stopRename()
    if not id then
        setStatus(message, false)
        return nil
    end
    listsChanged()
    if typed == "" then
        L.StartRename()
        message = message .. " Type a name for it and press Enter."
    end
    setStatus(message, true)
    return id
end

-- ------------------------------------------------------------------ dropping items on the window

-- True when the row is one of this window's.
function L.OwnsRow(row)
    for _, e in ipairs(L.elements or {}) do
        if e == row.element then
            return true
        end
    end
    return false
end

-- The row of this window under the mouse, if any.
local function rowUnderMouse()
    local found
    if list.ForEachFrame then
        list:ForEachFrame(function(row)
            if row:IsShown() and row:IsMouseOver() and L.OwnsRow(row) then
                found = row
            end
        end)
    end
    return found
end

-- Puts a dragged or dropped item on the chosen list (a new list when none is chosen), in the slot and at the
-- place of the row it was let go on when it goes there. A row of the list itself moves within its slot.
function L.Drop(element, targetRow)
    local data = ns.data
    local target = targetRow and targetRow.element
    local _, gearList = Lists.Active()
    local from = element.listEntry
    if from then
        local to = target and target.listEntry
        if to and to.list == from.list and to.slot == from.slot and target.kind == "item" and Lists.Move(from.list, from.slot, from.index, to.index) then
            setStatus(("Moved to %s %d of %s."):format(Lists.SLOT[from.slot].label, to.index, from.list.name))
            UI.RefreshAll()
        end
        return
    end
    local r = element.result
    if not gearList then
        local id = Lists.Create(Lists.FreeName("New list"))
        gearList = Lists.Get(id)
    end
    local slot = target and ((target.listEntry and target.listEntry.slot) or target.listSlot)
    local at = target and target.kind == "item" and target.listEntry and target.listEntry.index or nil
    local ok, message = Lists.AddAnywhere(data, gearList, r.id, r.bonus, slot, at)
    setStatus(message, ok)
    listsChanged()
end

function L.DragStarted(element)
    if not frame or not frame:IsShown() or element.listEntry then
        return
    end
    local _, gearList = Lists.Active()
    dropOverlay.text:SetText(gearList and ("Let go here to put it on %s."):format(gearList.name)
        or "Let go here to make a new list with it.")
    dropOverlay:Show()
end

-- The drag ended: over this window, the item goes on the list. cancelled: it goes nowhere.
function L.DragStopped(element, cancelled)
    if dropOverlay then
        dropOverlay:Hide()
    end
    if cancelled or not frame or not frame:IsShown() or not frame:IsMouseOver() then
        return
    end
    L.Drop(element, rowUnderMouse())
end

-- An item from the bags on the cursor, let go on the window or one of its rows.
function L.ReceiveCursor(targetRow)
    local kind, _, link = GetCursorInfo()
    if kind ~= "item" or not link then
        return false
    end
    ClearCursor()
    local data = ns.data or ns.Data.Load()
    local id, bonuses = ns.Equipped.ParseLink(link)
    local item = data and id and data.items[id]
    if not item then
        setStatus("That item is not in the database.", false)
        return true
    end
    local bonus = ns.Equipped.SuffixOf(data, item, bonuses)
    L.Drop({ kind = "item", result = { id = id, item = item, bonus = bonus } }, targetRow)
    return true
end

-- Fills the chosen list's empty slots with the best items for the list's own class, level, faction and
-- weights, with the character's source filters.
function L.Fill()
    local id, gearList = Lists.Active()
    local data = ns.data
    if not gearList or not data then
        return
    end
    local results = ns.Search.All(data, Profile.Query(id))
    local added = Lists.FillBest(data, gearList, results)
    if added == 0 then
        setStatus("Nothing to add: every slot has its picks, or nothing fits the list's settings.")
    else
        setStatus(("Put %d %s on %s. Slots that had items keep them."):format(added, added == 1 and "item" or "items", gearList.name))
    end
    listsChanged()
end

-- The window sits against the main window's right side and moves with it (the user, 2026-12-10: "the
-- gearlist window should move with the main window"). The main window's clamp takes it in, so the two stay on
-- the screen together; insets are offsets of each edge, so a positive right one widens the rect to the right.
local GAP = 8
local function attach(f)
    local main = UI.Main.frame
    f:ClearAllPoints()
    if main then
        f:SetPoint("TOPLEFT", main, "TOPRIGHT", GAP, 0)
        main:SetClampRectInsets(0, f:GetWidth() + GAP, 0, 0)
    else
        f:SetPoint("CENTER")
    end
end

local function detach()
    if UI.Main.frame then
        UI.Main.frame:SetClampRectInsets(0, 0, 0, 0)
    end
end

local function create()
    local f = UI.Window("ItemPlannerListFrame", 420, 640, "Gear lists")
    -- Dragging it drags the main window, which takes this one along. Not movable itself, and not placed by the
    -- player (an earlier version let it be dragged on its own, and the game may have kept that place).
    if f.SetUserPlaced then
        f:SetUserPlaced(false)
    end
    f:SetMovable(false)
    f:SetScript("OnDragStart", function()
        local main = UI.Main.frame
        if main and main:IsShown() then
            main:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function()
        if UI.Main.frame then
            UI.Main.frame:StopMovingOrSizing()
        end
    end)
    attach(f)

    -- The list menu, or the name box in its place; new, copy, rename, delete.
    listDrop = UI.Dropdown(f, 156, L.ListMenu)
    listDrop:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -30)
    if listDrop.SetDefaultText then
        listDrop:SetDefaultText("No lists yet")
    end
    renameBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    renameBox:SetSize(148, 20)
    renameBox:SetPoint("LEFT", listDrop, "LEFT", 6, 0)
    renameBox:SetAutoFocus(false)
    renameBox:SetMaxLetters(Lists.MAX_NAME)
    renameBox:Hide()
    renameBox:SetScript("OnEnterPressed", function()
        L.SaveName()
    end)
    renameBox:SetScript("OnEscapePressed", function()
        stopRename()
        setStatus("")
    end)
    newButton = UI.Button(f, "New", 48, function()
        L.NewList()
    end)
    newButton:SetPoint("LEFT", listDrop, "RIGHT", 4, 0)
    UI.Explain(newButton, "Make an empty list for the main window's class, level, faction and weights, and name it.")
    copyButton = UI.Button(f, "Copy", 52, function()
        stopRename()
        local id, message = Lists.Copy((Lists.Active()))
        setStatus(message, id ~= nil)
        if id then
            listsChanged()
            L.StartRename()
        end
    end)
    copyButton:SetPoint("LEFT", newButton, "RIGHT", 4, 0)
    UI.Explain(copyButton, "Copy the chosen list with all its items, and name the copy.")
    renameButton = UI.Button(f, "Rename", 64, function()
        if renaming then
            L.SaveName()
        else
            L.StartRename()
        end
    end)
    renameButton:SetPoint("LEFT", copyButton, "RIGHT", 4, 0)
    UI.Explain(renameButton, "Type a new name for the chosen list, then press Enter (or click Save). Escape keeps the old one.")
    deleteButton = UI.Button(f, "Delete", 60, function(self)
        stopRename()
        local id, active = Lists.Active()
        if deleteArmed ~= id then
            deleteArmed = id
            self:SetText("Sure?")
            setStatus(("Click Delete again to delete %s and everything on it."):format(active.name))
            return
        end
        deleteArmed = nil
        local ok, message = Lists.Delete(id)
        chooseOne()
        setStatus(message, ok)
        listsChanged()
    end)
    deleteButton:SetPoint("LEFT", renameButton, "RIGHT", 4, 0)

    -- The list's own faction, class, level and weights.
    settingsRow = UI.SettingsRow.Create(f, function()
        return (Lists.Active())
    end, {
        weightsWidth = 100,
        editTip = "Change this list's stat weights, and save your own presets.",
    })
    settingsRow.faction:SetPoint("TOPLEFT", listDrop, "BOTTOMLEFT", 0, -6)

    -- Find an item by name.
    local findLabel = UI.Label(f, "Find an item by name")
    findLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -94)
    findBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    findBox:SetSize(200, 20)
    findBox:SetPoint("TOPLEFT", findLabel, "BOTTOMLEFT", 6, -3)
    findBox:SetAutoFocus(false)
    findBox:SetMaxLetters(60)
    findBox:SetScript("OnTextChanged", function(self, userInput)
        clearButton:SetEnabled((self:GetText() or "") ~= "")
        if not userInput then
            return
        end
        if pendingFind then
            pendingFind:Cancel()
        end
        pendingFind = C_Timer.NewTimer(FIND_DELAY, function()
            pendingFind = nil
            L.findText = self:GetText() or ""
            L.Refresh()
        end)
    end)
    findBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    findBox:SetScript("OnEscapePressed", function(self)
        L.ClearFind()
        self:ClearFocus()
    end)
    clearButton = UI.Button(f, "Clear", 56, function()
        L.ClearFind()
    end)
    clearButton:SetPoint("LEFT", findBox, "RIGHT", 8, 0)
    clearButton:SetEnabled(false)
    UI.Explain(findBox, "Type part of a name, like Sentry Cloak. Add \"of the Monkey\" to pick that suffix.")
    fillButton = UI.Button(f, "Fill with best", 110, L.Fill)
    fillButton:SetPoint("LEFT", clearButton, "RIGHT", 8, 0)
    UI.Explain(fillButton, "Put the best item for this list's class, level, faction and weights into every slot that has no pick yet (two for rings and trinkets), from the sources the main window's filter shows. Slots that have items keep them.")

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -134)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 110)
    list = Rows.CreateList(f.Inset, "ANCHOR_LEFT")

    -- Shown while an item is dragged from the results: where to let go.
    dropOverlay = CreateFrame("Frame", nil, f.Inset)
    dropOverlay:SetAllPoints()
    dropOverlay:SetFrameLevel(f.Inset:GetFrameLevel() + 20)
    local tint = dropOverlay:CreateTexture(nil, "OVERLAY")
    tint:SetAllPoints()
    tint:SetColorTexture(0.4, 0.73, 1, 0.18)
    dropOverlay.text = dropOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    dropOverlay.text:SetPoint("CENTER")
    dropOverlay.text:SetWidth(360)
    dropOverlay:Hide()

    -- Items from the bags can be let go anywhere on the window.
    local function receive()
        L.ReceiveCursor(rowUnderMouse())
    end
    f:SetScript("OnReceiveDrag", receive)
    f.Inset:EnableMouse(true)
    f.Inset:SetScript("OnReceiveDrag", receive)
    f.Inset:SetScript("OnMouseUp", function()
        if CursorHasItem() then
            receive()
        end
    end)

    totals = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totals:SetPoint("TOPLEFT", f.Inset, "BOTTOMLEFT", 6, -6)
    totals:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    totals:SetHeight(44)
    totals:SetJustifyH("LEFT")
    totals:SetJustifyV("TOP")
    totals:SetWordWrap(true)

    -- Sharing: the chosen list as text, or a list from text.
    exportButton = UI.Button(f, "Export", 60, function()
        UI.ShareWindow.Export(Lists.Active())
    end)
    exportButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
    UI.Explain(exportButton, "The chosen list as text to copy: its class, level, faction, weights and items. Import it on another account.")
    importButton = UI.Button(f, "Import", 60, function()
        UI.ShareWindow.ShowImport()
    end)
    importButton:SetPoint("RIGHT", exportButton, "LEFT", -4, 0)
    UI.Explain(importButton, "Make a list from text that Export gave, on this account or another.")

    -- The list's talent plan: the button opens it, the words say what it comes to at the list's level.
    talentsButton = UI.Button(f, "Talents", 70, function()
        UI.Talents.Toggle()
    end)
    talentsButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 6)
    UI.Explain(talentsButton, "Plan this list's talents, in the order to take them level by level.")
    talentsText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    talentsText:SetPoint("LEFT", talentsButton, "RIGHT", 6, 0)
    talentsText:SetPoint("RIGHT", importButton, "LEFT", -6, 0)
    talentsText:SetJustifyH("LEFT")
    talentsText:SetWordWrap(false)

    -- Messages have the two lines above the buttons.
    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 32)
    status:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    status:SetHeight(24)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("BOTTOM")
    status:SetWordWrap(true)

    -- Open, the window shows a list (the first, when this character has none chosen), and the main window marks
    -- its items and compares with its picks; closed, the main window is the character's own again.
    f:SetScript("OnShow", function(self)
        attach(self)
        UI.Main.GearListShown(true)
        chooseOne()
        setStatus("")
        if UI.Main.frame and UI.Main.frame:IsShown() then
            UI.Main.Refresh()
        else
            L.Refresh()
        end
    end)
    f:SetScript("OnHide", function()
        deleteArmed = nil
        stopRename()
        detach()
        UI.Talents.ListClosed()
        UI.Main.GearListShown(false)
        UI.Main.Refresh()
    end)
    frame = f
    L.frame, L.list, L.listDrop, L.renameBox, L.settingsRow, L.findBox = f, list, listDrop, renameBox, settingsRow, findBox
    L.totals, L.status = totals, status
    L.newButton, L.renameButton, L.copyButton, L.deleteButton, L.clearButton = newButton, renameButton, copyButton,
        deleteButton, clearButton
    L.fillButton, L.dropOverlay, L.exportButton, L.importButton = fillButton, dropOverlay, exportButton, importButton
    L.talentsButton, L.talentsText = talentsButton, talentsText
    return f
end

function L.ClearFind()
    if pendingFind then
        pendingFind:Cancel()
        pendingFind = nil
    end
    findBox:SetText("")
    L.findText = ""
    L.Refresh()
end

function L.Refresh()
    if not frame or not frame:IsShown() then
        return
    end
    local id, active = chooseOne()
    local q = Profile.Query(id)
    frame:SetTitle(active and ("Gear list: " .. active.name) or "Gear lists")
    if renaming and not active then
        stopRename()
    end
    if listDrop.GenerateMenu then
        listDrop:GenerateMenu()
    end
    settingsRow.SetEnabled(active ~= nil)
    if active then
        settingsRow.Refresh()
    end
    renameButton:SetEnabled(active ~= nil)
    copyButton:SetEnabled(active ~= nil)
    deleteButton:SetEnabled(active ~= nil)
    fillButton:SetEnabled(active ~= nil)
    exportButton:SetEnabled(active ~= nil)
    talentsButton:SetEnabled(active ~= nil)
    talentsText:SetText(active and L.TalentsText(active) or "")
    UI.Talents.Refresh()
    clearButton:SetEnabled((findBox:GetText() or "") ~= "")
    if deleteArmed and deleteArmed ~= id then
        deleteArmed = nil
    end
    deleteButton:SetText(deleteArmed and "Sure?" or "Delete")

    local data, problem = ns.Data.Load()
    if not data then
        L.elements = { { kind = "note", text = problem } }
        Rows.SetElements(list, L.elements)
        totals:SetText("")
        return
    end
    local text = L.findText:match("^%s*(.-)%s*$")
    local mode
    if #text >= 2 then
        mode = "find"
        L.elements = L.FindElements(data, text, q.weights)
    elseif active then
        mode = id
        L.elements = L.Elements(data, active, q.weights)
    else
        mode = "none"
        L.elements = { {
            kind = "note",
            text = "No gear list yet. Click New to make one for the main window's class, level and faction, or Import one.",
        } }
    end
    Rows.SetElements(list, L.elements, mode == shownMode)
    shownMode = mode
    totals:SetText(active and L.TotalsText(data, active, q.weights) or "")
end

-- Draws the rows again without changing them (a tick changed).
function L.Redraw()
    if frame and frame:IsShown() and L.elements then
        Rows.SetElements(list, L.elements, true)
    end
end

-- Shows the window; focusName: open the name box with the list's name selected, to name a new list.
function L.Show(focusName)
    local f = frame or create()
    f:Show()
    L.Refresh()
    if focusName then
        L.StartRename()
    end
end

function L.Toggle()
    local f = frame or create()
    f:SetShown(not f:IsShown())
end

-- The minimap button's menu: the main window with the gear list window, which sits against it.
function L.Open()
    UI.Main.Show()
    L.Show()
end

function L.Hide()
    if frame then
        frame:Hide()
    end
end
