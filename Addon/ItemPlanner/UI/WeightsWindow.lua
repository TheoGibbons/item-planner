-- The stat weights window: one number box per stat, grouped, with stats that have no weight hidden unless
-- "Show every stat" is ticked. Presets: pick a built-in or saved one, change it, save it under a name,
-- rename or delete your own. The results search again a moment after each weight is changed. Import Pawn and
-- Export Pawn read and write Pawn's scale strings (Core/Pawn.lua, in the share window).
--
-- It shows one set of weights at a time: the main window's search (W.target nil) or a gear list's (its id),
-- whichever window's edit button opened it. The title says which.
--
-- The rows are made once and kept (a scroll frame, not a recycled list), so a box being typed in never
-- turns into another stat's box.

local _, ns = ...
local UI, Profile, Weights = ns.UI, ns.Profile, ns.Weights

local W = {}
UI.Weights = W

local ROW_HEIGHT, GROUP_HEIGHT, NOTE_HEIGHT = 24, 26, 30
local MAX_WEIGHT = 1000

local frame, child, presetDrop, nameBox, saveButton, renameButton, deleteButton, undoButton, showAll, status, emptyNote
local entries = {}   -- in display order: { kind = "group" | "note" | "stat", region, stat }
local rowsByStat = {}
local layoutPreset   -- the preset the rows were laid out for
local deleteArmed    -- the preset name a first click on Delete was for
W.target = nil       -- whose weights: nil for the main window's search, or a gear list's id

local function setStatus(text, ok)
    status:SetText(text or "")
    if ok == false then
        status:SetTextColor(1, 0.4, 0.4)
    else
        status:SetTextColor(0.8, 0.8, 0.8)
    end
end

-- Searches again (or adds up the list again) after the weights changed.
local function weightsChanged()
    UI.SettingsRow.Changed(W.target, "soon")
    UI.Main.RefreshDropdowns()
end

-- After a preset was saved, renamed or deleted: every menu of presets, in both windows.
local function presetsChanged()
    UI.RefreshAll()
    UI.Main.RefreshDropdowns()
    W.Refresh(true)
end

local function commit(row)
    local text = (row.box:GetText() or ""):gsub(",", "."):match("^%s*(.-)%s*$")
    local value = text == "" and 0 or tonumber(text)
    local current = Profile.Query(W.target).weights[row.stat] or 0
    if not value or math.abs(value) > MAX_WEIGHT then
        row.box:SetText(Weights.Text(current))
        setStatus(("A weight is a number from -%d to %d, like 1 or 0.5."):format(MAX_WEIGHT, MAX_WEIGHT), false)
        return
    end
    if value == current then
        row.box:SetText(Weights.Text(value))
        return
    end
    Profile.SetWeight(row.stat, value, W.target)
    setStatus(("%s: %s."):format(Weights.STAT_LABELS[row.stat], Weights.Text(value)))
    weightsChanged()
end

-- The next (or previous) stat box on show, for Tab and Shift-Tab.
local function nextBox(row, backwards)
    local shown = {}
    for _, e in ipairs(entries) do
        if e.kind == "stat" and e.region:IsShown() then
            shown[#shown + 1] = e.region
        end
    end
    for i, r in ipairs(shown) do
        if r == row then
            return shown[(i + (backwards and -2 or 0)) % #shown + 1]
        end
    end
end

local function makeRow(stat)
    local row = CreateFrame("Frame", nil, child)
    row:SetHeight(ROW_HEIGHT)
    row.stat = stat
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.label:SetText(Weights.STAT_LABELS[stat] or stat)
    row.box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.box:SetSize(60, 20)
    row.box:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.box:SetAutoFocus(false)
    row.box:SetMaxLetters(8)
    row.box:SetScript("OnEnterPressed", function(self)
        commit(row)
        self:ClearFocus()
    end)
    row.box:SetScript("OnEditFocusLost", function()
        commit(row)
    end)
    row.box:SetScript("OnEscapePressed", function(self)
        self:SetText(Weights.Text(Profile.Query(W.target).weights[stat] or 0))
        self:ClearFocus()
    end)
    row.box:SetScript("OnTabPressed", function(self)
        local target = nextBox(row, IsShiftKeyDown and IsShiftKeyDown())
        commit(row)
        if target then
            target.box:SetFocus()
        else
            self:ClearFocus()
        end
    end)
    rowsByStat[stat] = row
    return row
end

local function buildRows()
    for _, group in ipairs(Weights.GROUPS) do
        local header = child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        header:SetText(group.name)
        entries[#entries + 1] = { kind = "group", region = header, group = group, height = GROUP_HEIGHT }
        if group.note then
            local note = child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            note:SetText(group.note)
            note:SetJustifyH("LEFT")
            note:SetWordWrap(true)
            note:SetWidth(300)
            entries[#entries + 1] = { kind = "note", region = note, group = group, height = NOTE_HEIGHT }
        end
        for _, stat in ipairs(group.stats) do
            entries[#entries + 1] = { kind = "stat", region = makeRow(stat), stat = stat, group = group, height = ROW_HEIGHT }
        end
    end
end

-- Places the rows on show: every stat, or only stats with a weight.
function W.Layout()
    local weights = Profile.Query(W.target).weights
    local all = ns.db.weightsShowAll == true
    local visibleInGroup = {}
    for _, e in ipairs(entries) do
        if e.kind == "stat" and (all or (weights[e.stat] or 0) ~= 0) then
            visibleInGroup[e.group] = true
        end
    end
    local y = 4
    for _, e in ipairs(entries) do
        local show
        if e.kind == "stat" then
            show = all or (weights[e.stat] or 0) ~= 0
        else
            show = visibleInGroup[e.group] == true
        end
        e.region:SetShown(show)
        if show then
            e.region:ClearAllPoints()
            if e.kind == "stat" then
                e.region:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                e.region:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            else
                e.region:SetPoint("TOPLEFT", child, "TOPLEFT", 6, -(y + (e.kind == "group" and 8 or 2)))
            end
            y = y + e.height
        end
    end
    emptyNote:SetShown(y == 4)
    child:SetHeight(math.max(y, 1))
end

local function create()
    local f = UI.Window("ItemPlannerWeightsFrame", 380, 600, "Stat weights")
    if UI.Main.frame then
        f:SetPoint("TOPRIGHT", UI.Main.frame, "TOPLEFT", -8, 0)
    else
        f:SetPoint("CENTER")
    end

    -- Preset, and undo for unsaved changes.
    local presetLabel = UI.Label(f, "Preset")
    presetLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -30)
    presetDrop = UI.Dropdown(f, 200, UI.SettingsRow.PresetMenu(function()
        return W.target
    end))
    presetDrop:SetPoint("TOPLEFT", presetLabel, "BOTTOMLEFT", -2, -2)
    undoButton = UI.Button(f, "Undo changes", 120, function()
        Profile.UndoWeights(W.target)
        setStatus("Back to the preset's weights.")
        UI.SettingsRow.Changed(W.target, "preset")
        UI.Main.RefreshDropdowns()
    end)
    undoButton:SetPoint("LEFT", presetDrop, "RIGHT", 10, 0)

    -- Name, save, rename, delete.
    local nameLabel = UI.Label(f, "Name")
    nameLabel:SetPoint("TOPLEFT", presetLabel, "BOTTOMLEFT", 0, -34)
    nameBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    nameBox:SetSize(150, 20)
    nameBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 6, -3)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(40)
    nameBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    nameBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    saveButton = UI.Button(f, "Save", 56, function()
        local ok, message = Profile.SavePreset(nameBox:GetText(), W.target)
        setStatus(message, ok)
        if ok then
            presetsChanged()
        end
    end)
    saveButton:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    UI.Explain(saveButton, "Save these weights as a preset with this name. Saving under the name of the preset in use updates it.")
    renameButton = UI.Button(f, "Rename", 64, function()
        local ok, message = Profile.RenamePreset(nameBox:GetText(), W.target)
        setStatus(message, ok)
        if ok then
            presetsChanged()
        end
    end)
    renameButton:SetPoint("LEFT", saveButton, "RIGHT", 4, 0)
    UI.Explain(renameButton, "Give the preset in use the name typed here.")
    deleteButton = UI.Button(f, "Delete", 60, function(self)
        local name = Profile.Query(W.target).preset
        if deleteArmed ~= name then
            deleteArmed = name
            self:SetText("Sure?")
            setStatus(("Click Delete again to delete %s."):format(name))
            return
        end
        deleteArmed = nil
        local ok, message = Profile.DeletePreset(W.target)
        setStatus(message, ok)
        presetsChanged()
    end)
    deleteButton:SetPoint("LEFT", renameButton, "RIGHT", 4, 0)

    showAll = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    showAll:SetSize(24, 24)
    showAll:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", -4, -28)
    local showAllLabel = UI.Label(f, "Show every stat", "GameFontHighlightSmall")
    showAllLabel:SetPoint("LEFT", showAll, "RIGHT", 2, 0)
    showAll:SetScript("OnClick", function(self)
        ns.db.weightsShowAll = self:GetChecked() and true or nil
        W.Refresh(true)
    end)

    -- Pawn strings, under Save, Rename and Delete.
    local exportPawn = UI.Button(f, "Export Pawn", 96, function()
        UI.ShareWindow.ExportPawn(W.target)
    end)
    exportPawn:SetPoint("TOPRIGHT", deleteButton, "BOTTOMRIGHT", 0, -6)
    UI.Explain(exportPawn, "These weights as a Pawn scale string, to copy into Pawn or share.")
    local importPawn = UI.Button(f, "Import Pawn", 96, function()
        UI.ShareWindow.ShowPawnImport(W.target)
    end)
    importPawn:SetPoint("RIGHT", exportPawn, "LEFT", -4, 0)
    UI.Explain(importPawn, "Paste a Pawn scale string to use its weights here.")

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -140)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    local scroll = CreateFrame("ScrollFrame", nil, f.Inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -26, 4)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(330, 1)
    scroll:SetScrollChild(child)
    scroll:HookScript("OnSizeChanged", function(_, width)
        child:SetWidth(width)
    end)
    emptyNote = f.Inset:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyNote:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 12, -12)
    emptyNote:SetPoint("RIGHT", f.Inset, "RIGHT", -12, 0)
    emptyNote:SetJustifyH("LEFT")
    emptyNote:SetText("No stat has a weight yet. Tick \"Show every stat\" to give some a weight.")
    buildRows()

    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    status:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    status:SetJustifyH("LEFT")

    f:SetScript("OnShow", function()
        setStatus("")
        W.Refresh(true)
    end)
    f:SetScript("OnHide", function()
        deleteArmed = nil
    end)
    frame = f
    W.frame, W.presetDrop, W.nameBox, W.showAll, W.rows, W.status = f, presetDrop, nameBox, showAll, rowsByStat, status
    W.saveButton, W.renameButton, W.deleteButton, W.undoButton, W.emptyNote = saveButton, renameButton, deleteButton,
        undoButton, emptyNote
    W.importPawnButton, W.exportPawnButton = importPawn, exportPawn
    return f
end

-- After a Pawn string's weights were put in use for target: everything showing them searches or draws again,
-- and this window, when it shows them, offers the string's name for saving.
function W.Imported(target, name)
    UI.SettingsRow.Changed(target, "preset")
    UI.Main.RefreshDropdowns()
    if frame and frame:IsShown() and W.target == target then
        nameBox:SetText(name)
        setStatus("Pawn's weights are in use. Click Save to keep them as a preset.")
    end
end

-- Shows the weights in use. relayout: place the rows again (a preset was picked, "Show every stat"
-- changed). The rows are also placed again when the preset changed elsewhere or a weighted stat is hidden.
function W.Refresh(relayout)
    if not frame or not frame:IsShown() then
        return
    end
    if W.target and not ns.Lists.Get(W.target) then
        -- Its list was deleted.
        W.target = nil
        frame:Hide()
        return
    end
    local q = Profile.Query(W.target)
    frame:SetTitle(q.listName and ("Stat weights: " .. q.listName) or "Stat weights")
    local presetMoved = q.preset ~= layoutPreset
    if not relayout and not presetMoved then
        for stat, value in pairs(q.weights) do
            local row = rowsByStat[stat]
            if row and value ~= 0 and not row:IsShown() then
                relayout = true
                break
            end
        end
    end
    if relayout or presetMoved then
        layoutPreset = q.preset
        W.Layout()
    end
    if presetMoved and deleteArmed then
        deleteArmed = nil
    end
    for stat, row in pairs(rowsByStat) do
        local value = q.weights[stat] or 0
        if not row.box:HasFocus() then
            row.box:SetText(Weights.Text(value))
        end
        if value ~= 0 then
            row.label:SetTextColor(1, 1, 1)
        else
            row.label:SetTextColor(0.6, 0.6, 0.6)
        end
    end
    local own = q.preset and ns.db.presets[q.preset] ~= nil
    if (relayout or presetMoved) and not nameBox:HasFocus() then
        nameBox:SetText(own and q.preset or "")
    end
    renameButton:SetEnabled(own)
    deleteButton:SetEnabled(own)
    deleteButton:SetText(deleteArmed and "Sure?" or "Delete")
    undoButton:SetEnabled(q.changed and q.preset ~= nil)
    showAll:SetChecked(ns.db.weightsShowAll == true)
    if presetDrop.GenerateMenu then
        presetDrop:GenerateMenu()
    end
end

-- The edit buttons: shows the weights of target (nil for the main window's search, or a list id), or hides the
-- window when it shows them already.
function W.Open(target)
    local f = frame or create()
    if f:IsShown() and W.target == target then
        f:Hide()
        return
    end
    W.Show(target)
end

function W.Show(target)
    local f = frame or create()
    local changedTarget = W.target ~= target
    W.target = target
    if f:IsShown() then
        if changedTarget then
            deleteArmed = nil
            setStatus("")
        end
        W.Refresh(true)
    else
        f:Show()
    end
end

function W.Hide()
    if frame then
        frame:Hide()
    end
end
