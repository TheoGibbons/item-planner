-- The export and import window: text to copy, or a box to paste text into. It does three things:
--   gear lists (Core/Share.lua): an import that has the name of an existing list asks first: replace that
--     list, or keep both;
--   Pawn strings of weights (Core/Pawn.lua), for the weights window's target (the main window's search or a
--     gear list): an import puts the string's weights in use, as unsaved weights;
--   talent calculator links and talent strings (Talents.Read), for the talents window: an import makes one
--     the shown gear list's talent plan.

local _, ns = ...
local UI, Share, Lists, Profile = ns.UI, ns.Share, ns.Lists, ns.Profile

local S = {}
UI.ShareWindow = S

local MAX_NAMED = 6 -- stats named in a message before "and N more"

local frame, info, box, scroll, message, primary, cancel, replace, keepBoth
local mode     -- "export", "import" or "done"
local kind     -- "list", "pawn" or "talents"
local target   -- for a Pawn import: whose weights (nil for the main window's search, or a gear list's id)
local shown    -- the export text, put back if anything changes it
local pending  -- a read list waiting for "Replace" or "Keep both"

-- "a, b and c", or "a, b, c, d, e, f and 3 more".
local function names(list)
    local shownNames = {}
    for i = 1, math.min(#list, MAX_NAMED) do
        shownNames[i] = list[i]
    end
    if #list > MAX_NAMED then
        return table.concat(shownNames, ", ") .. (" and %d more"):format(#list - MAX_NAMED)
    elseif #list > 1 then
        return table.concat(shownNames, ", ", 1, #list - 1) .. " and " .. list[#list]
    end
    return list[1] or ""
end
S.Names = names

local function say(text, ok)
    message:SetText(text or "")
    if ok == false then
        message:SetTextColor(1, 0.4, 0.4)
    else
        message:SetTextColor(0.8, 0.8, 0.8)
    end
end

-- While asking about a list of the same name: Replace and Keep both instead of Import.
local function asking(on)
    replace:SetShown(on)
    keepBoth:SetShown(on)
    primary:SetShown(not on)
end

-- The import is done: the gear list window shows the list, and this window says what came across.
local function imported(text, short)
    pending = nil
    mode = "done"
    UI.List.Show()
    UI.List.ListsChanged()
    UI.List.Say(short, true)
    say(text)
    asking(false)
    primary:SetText("Close")
    cancel:Hide()
end

-- What a Pawn import says it did.
function S.PawnImportText(reading)
    local parts = { ("The weights of %s are in use now, as unsaved weights. To keep them, click Save in the weights window."):format(reading.name) }
    if reading.converted then
        parts[#parts + 1] = "Pawn counts crit, hit and the other ratings per percent; here they are per rating point (1% crit is 14 points, 1% hit 10)."
    end
    if #reading.notUsed > 0 then
        parts[#parts + 1] = ("Not used: %s."):format(names(reading.notUsed))
    end
    return table.concat(parts, " ")
end

-- Reads the pasted Pawn string and puts its weights in use, or says why not.
local function importPawn()
    if target and not Lists.Get(target) then
        say("That gear list has been deleted.", false)
        return
    end
    local reading, why = ns.Pawn.Decode(box:GetText())
    if not reading then
        say(why, false)
        return
    end
    Profile.UseWeights(reading.weights, target)
    UI.Weights.Imported(target, reading.name)
    mode = "done"
    say(S.PawnImportText(reading))
    primary:SetText("Close")
    cancel:Hide()
end

-- Reads the pasted talent string and makes it the shown list's talent plan, or says why not.
local function importTalents()
    local ok, text = UI.Talents.Import(box:GetText())
    if not ok then
        say(text, false)
        return
    end
    mode = "done"
    say(text)
    primary:SetText("Close")
    cancel:Hide()
end

-- Reads the pasted text and imports it, or says why not, or asks what to do about a list of the same name.
function S.Import()
    if kind == "pawn" then
        importPawn()
        return
    elseif kind == "talents" then
        importTalents()
        return
    end
    local data, problem = ns.Data.Load()
    if not data then
        say(problem, false)
        return
    end
    local plan, why = Share.Decode(box:GetText(), data)
    if not plan then
        say(why, false)
        return
    end
    local id, text, short = Share.Import(plan)
    if id then
        imported(text, short)
        return
    end
    pending = plan
    say(("%s Replace it with this one, or keep both? The new one would be called %s."):format(text, Lists.FreeName(plan.name)))
    asking(true)
end

local function answer(how)
    if pending then
        local _, text, short = Share.Import(pending, how)
        imported(text, short)
    end
end

local function create()
    local f = UI.Window("ItemPlannerShareFrame", 420, 330)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")

    info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    info:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -32)
    info:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    info:SetJustifyH("LEFT")
    info:SetWordWrap(true)

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -70)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 100) -- room for four lines of message
    scroll = CreateFrame("ScrollFrame", nil, f.Inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -26, 6)
    box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(360)
    scroll:SetScrollChild(box)
    scroll:HookScript("OnSizeChanged", function(_, width)
        box:SetWidth(width)
    end)
    -- Keep the cursor in sight while typing or pasting.
    box:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local top, offset = -y, scroll:GetVerticalScroll()
        if top < offset then
            scroll:SetVerticalScroll(top)
        elseif top + height > offset + scroll:GetHeight() then
            scroll:SetVerticalScroll(top + height - scroll:GetHeight())
        end
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then
            return
        end
        if mode == "export" then
            -- The export text cannot be changed, only copied.
            if self:GetText() ~= shown then
                self:SetText(shown)
            end
            self:HighlightText()
        else
            -- Something new to import: start over.
            mode, pending = "import", nil
            asking(false)
            say("")
            primary:SetText("Import")
            primary:SetEnabled((self:GetText() or ""):match("%S") ~= nil)
            cancel:Show()
        end
    end)
    box:SetScript("OnEditFocusGained", function(self)
        if mode == "export" then
            self:HighlightText()
        end
    end)
    box:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    -- The edit box is only as tall as its text, so a click below the text misses it. A click anywhere in the
    -- box's area puts the cursor at the end of the text instead (or selects all of an export). It acts when
    -- the mouse button is let go: the game takes the focus away from an edit box when the button goes down
    -- elsewhere. The same as AceGUI's multi-line edit box.
    local function clickedBelow()
        box:SetFocus()
        if mode == "export" then
            box:HighlightText()
        else
            box:SetCursorPosition(box:GetNumLetters())
        end
    end
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseUp", clickedBelow)
    f.Inset:EnableMouse(true)
    f.Inset:SetScript("OnMouseUp", clickedBelow)

    message = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    message:SetPoint("TOPLEFT", f.Inset, "BOTTOMLEFT", 6, -6)
    message:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    message:SetJustifyH("LEFT")
    message:SetJustifyV("TOP")
    message:SetWordWrap(true)

    cancel = UI.Button(f, "Cancel", 80, function()
        f:Hide()
    end)
    cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
    primary = UI.Button(f, "Import", 90, function()
        if mode == "import" then
            S.Import()
        else
            f:Hide()
        end
    end)
    primary:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
    keepBoth = UI.Button(f, "Keep both", 90, function()
        answer("both")
    end)
    keepBoth:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
    replace = UI.Button(f, "Replace", 90, function()
        answer("replace")
    end)
    replace:SetPoint("RIGHT", keepBoth, "LEFT", -6, 0)

    f:SetScript("OnHide", function()
        pending = nil
        box:ClearFocus()
    end)
    frame = f
    S.frame, S.box, S.scroll, S.info, S.message = f, box, scroll, info, message
    S.primary, S.cancel, S.replace, S.keepBoth = primary, cancel, replace, keepBoth
    return f
end

-- Shows text, selected, ready to copy.
local function showText(what, title, infoText, text, note)
    local f = frame or create()
    mode, kind, pending, target = "export", what, nil, nil
    shown = text
    f:SetTitle(title)
    info:SetText(infoText)
    box:SetText(shown)
    say(note)
    asking(false)
    primary:SetText("Close")
    primary:SetEnabled(true)
    cancel:Hide()
    f:Show()
    box:SetFocus()
    box:HighlightText()
end

-- Shows an empty box to paste text into.
local function showBox(what, title, infoText)
    local f = frame or create()
    mode, kind, pending, shown = "import", what, nil, nil
    f:SetTitle(title)
    info:SetText(infoText)
    box:SetText("")
    say("")
    asking(false)
    primary:SetText("Import")
    primary:SetEnabled(false)
    cancel:Show()
    f:Show()
    box:SetFocus()
end

-- Shows the text of the list with this id, selected, ready to copy.
function S.Export(id)
    local list = Lists.Get(id)
    if not list then
        return
    end
    local text = Share.Encode(list)
    local n = Share.Count(list.slots)
    local points = #(Lists.Talents(list))
    showText("list", "Export: " .. list.name,
        "Press Ctrl+C to copy this text. To use the list on another account, click Import in its gear list window and paste the text there.",
        text, ("%d characters: the list's class, level, faction, weights%s and %d %s."):format(#text,
            points > 0 and ", talent plan" or "", n, n == 1 and "item" or "items"))
end

-- Shows an empty box to paste a list's text into.
function S.ShowImport()
    showBox("list", "Import a gear list",
        "Paste a gear list's text here with Ctrl+V, then click Import. It becomes a new list, chosen for this character.")
end

-- The name a Pawn string gets for the weights of weightsTarget: the preset's (with ", changed"), else the
-- gear list's, else ItemPlanner.
function S.PawnName(weightsTarget)
    local q = Profile.Query(weightsTarget)
    if q.preset then
        return q.weightsName
    end
    return q.listName or "ItemPlanner"
end

-- Shows the weights of weightsTarget (nil for the main window's search, or a list id) as a Pawn string.
function S.ExportPawn(weightsTarget)
    local name = S.PawnName(weightsTarget)
    local text, leftOut = ns.Pawn.Encode(name, Profile.Query(weightsTarget).weights)
    showText("pawn", "Pawn string: " .. name,
        "Press Ctrl+C to copy this text, then import it in Pawn. Crit, hit and the other ratings are written per percent, as Pawn counts them.",
        text, #leftOut > 0 and ("Left out, as Pawn has no such stat: %s."):format(names(leftOut)) or "")
end

-- Shows an empty box to paste a Pawn string into, for the weights of weightsTarget.
function S.ShowPawnImport(weightsTarget)
    local q = Profile.Query(weightsTarget)
    showBox("pawn", "Import a Pawn string",
        ("Paste a Pawn scale string here with Ctrl+V, then click Import. Its weights replace the ones in use for %s."):format(
            q.listName or "the main window's search"))
    target = weightsTarget
end

-- Shows an empty box to paste a talent string into, for the gear list the talents window shows.
function S.ShowTalentsImport()
    showBox("talents", "Import talents",
        "Paste a Wowhead talent calculator link here with Ctrl+V, then click Import. It replaces this list's talent plan, in the link's order. A plain talent string works too.")
end

function S.Hide()
    if frame then
        frame:Hide()
    end
end
