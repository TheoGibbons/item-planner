-- The talents window: the talent plan of the gear list the gear list window shows (Core/Talents.lua), opened
-- by that window's Talents button.
--
-- The three trees side by side, small. Left-click a talent to give it the next level's point, right-click to
-- take its last one back, so the order of the clicks is the order of the plan. The level slider under the
-- trees is how the order is read: the trees show the build at the slider's level, the talent taken at that
-- level is ringed, and a talent with a point still to come shows that point's level in its top corner. A
-- talent that can take a point at the slider's level is in colour and one that cannot is grey, as in the
-- game's own talent window (the user, 2026-12-13: "The availiable talents are greyed just like the rest of
-- the unatainable talents so you can't visually disiguish them"). It opens at the list's level.
-- A click while the slider is before the plan's end puts the point in at that level and moves the later ones
-- one level on. Under the slider, the plan as rows, ranks in a row folded into one ("10-14 Deadly Aspects 1-5");
-- a click on a row moves the slider there. Import takes a Wowhead talent calculator link with its order, or a
-- talent string (Talents.Read, pasted in the share window); Use my talents takes the character's own.
--
-- The user, 2026-12-13, with Wowhead's 51-row talent order as the example: "That is probably too much screen
-- realestate for us though. Any ideas? Have it as an extra window? Or a slider when the user can roll the
-- level and it auto selects what talent".

local _, ns = ...
local UI, Lists, Profile, Talents = ns.UI, ns.Lists, ns.Profile, ns.Talents

local T = {}
UI.Talents = T

local WIDTH, HEIGHT = 500, 572
local CELL, ICON = 38, 30
local TREE_GAP, MARGIN = 10, 12
local TREE_WIDTH = Talents.COLUMNS * CELL
local TREES_TOP = -50
-- Eight rows of the plan show without scrolling, in two columns (the user, 2026-12-13: "The bottom box with
-- the talent plan could be smaller").
local ROW_HEIGHT, ORDER_ROWS = 15, 8
local UNKNOWN_ICON = 134400 -- the question mark
local GOLD, GREEN, GREY, WHITE, PALE = { 1, 0.82, 0 }, { 0.1, 1, 0.1 }, { 0.6, 0.6, 0.6 }, { 1, 1, 1 }, { 0.85, 0.85, 0.85 }

local frame, slider, levelText, pickText, status, scroll, orderChild, useMine, clear, minus, plus, import
local headers, buttons, lines, rows = {}, { {}, {}, {} }, {}, {}
local picks, index = {}, nil
local shown = {}    -- what the window was drawn for: the list id, its class, its saved plan and its level
local level = Talents.FIRST_LEVEL - 1
local armed         -- "clear" or "mine": the button a first click was on
local alone         -- opened from the minimap button's menu, without the gear list window
T.runs = {}

local function setStatus(text, ok)
    status:SetText(text or "")
    if ok == false then
        status:SetTextColor(1, 0.4, 0.4)
    else
        status:SetTextColor(0.8, 0.8, 0.8)
    end
end

local function maxPicks()
    return Talents.PicksAt(Profile.MaxLevel())
end

-- The picks a character of the slider's level has taken.
local function taken()
    return math.min(Talents.PicksAt(level), #picks)
end

local function icon(spell)
    return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell) or UNKNOWN_ICON
end

local function colour(fontString, c)
    fontString:SetTextColor(c[1], c[2], c[3])
end

-- ------------------------------------------------------------------ changing the plan

local function save()
    local _, list = Lists.Active()
    if list then
        Lists.SetTalents(list, picks)
        shown.text = list.talents
        if UI.List and UI.List.TalentsChanged then
            UI.List.TalentsChanged()
        end
    end
end

local function disarm()
    armed = nil
end

-- Moves the slider; the trees follow.
function T.SetLevel(value)
    level = math.max(Talents.FIRST_LEVEL - 1, math.min(Profile.MaxLevel(), math.floor((value or level) + 0.5)))
    if slider and slider:GetValue() ~= level then
        slider:SetValue(level)
    end
    T.Draw()
end

-- A left click: the talent gets the point of the level after the slider's (the plan's next level, when the
-- slider is at or past its end).
function T.Add(talent)
    disarm()
    local at = taken() + 1
    local ok, why = Talents.Add(index, picks, at, talent, maxPicks())
    if not ok then
        setStatus(why, false)
        return false
    end
    local moved = #picks - at
    setStatus(moved > 0 and ("%s at level %d. The %s after it moved one level on."):format(
        Talents.PickText(talent, Talents.State(picks, at).ranks[talent]), Talents.LevelOf(at),
        moved == 1 and "talent" or (moved .. " talents")) or "")
    save()
    T.SetLevel(Talents.LevelOf(at))
    return true
end

-- A right click: the talent's last point at the slider's level comes out, and the slider steps back a level,
-- so the trees show the same build with one point fewer.
function T.TakeBack(talent)
    disarm()
    local count = taken()
    local at = Talents.LastOf(picks, talent, count)
    if not at then
        if Talents.LastOf(picks, talent) then
            setStatus(("%s has no point yet at level %d. Move the slider on to take one back."):format(talent.name, level), false)
        end
        return false
    end
    local ok, why = Talents.Remove(index, picks, at)
    if not ok then
        setStatus(why, false)
        return false
    end
    setStatus("")
    save()
    T.SetLevel(Talents.LevelOf(count - 1))
    return true
end

-- The Clear button: a second click empties the plan.
function T.Clear()
    if #picks == 0 then
        return
    end
    if armed ~= "clear" then
        armed = "clear"
        setStatus("Click Clear again to take every talent out of the plan.")
        T.Draw()
        return
    end
    disarm()
    picks = {}
    save()
    setStatus("The plan is empty.")
    T.SetLevel(Talents.FIRST_LEVEL - 1)
end

-- The "Use my talents" button: the character's own talents become the plan (a second click, when there is
-- a plan to replace).
function T.UseMine()
    local _, list = Lists.Active()
    if not list then
        return
    end
    if #picks > 0 and armed ~= "mine" then
        armed = "mine"
        setStatus("Click again to replace this plan with your character's talents.")
        T.Draw()
        return
    end
    disarm()
    local mine, why = Talents.OfCharacter(list.class, maxPicks())
    if not mine then
        setStatus(why, false)
        T.Draw()
        return
    end
    picks = mine
    save()
    if #picks == 0 then
        setStatus("Your character has no talent points spent.")
    else
        setStatus(("Took your character's %d talent %s. The game does not say what order they were taken in, so the order here is made up: the biggest tree first, from the top row down."):format(
            #picks, #picks == 1 and "point" or "points"))
    end
    T.SetLevel(math.min(list.level, Talents.LevelOf(#picks)))
end

-- The Import button's window: a talent string or a talent calculator link (Talents.Read) becomes the plan.
-- Returns true and what to say, or false and why not.
function T.Import(text)
    local _, list = Lists.Active()
    if not list or not index then
        return false, "That gear list has been deleted."
    end
    disarm()
    local read, why = Talents.Read(list.class, text)
    if not read then
        return false, why
    end
    -- The link's own order when it has one that the rules allow from first pick to last; else a made-up one.
    local leftOut, ordered = 0, read.order ~= nil and #read.order <= maxPicks() and not Talents.Check(index, read.order)
    if ordered then
        picks = read.order
    else
        picks, leftOut = Talents.InOrder(index, read.ranks, maxPicks())
    end
    save()
    local message = ("Imported %d talent %s"):format(#picks, #picks == 1 and "point" or "points")
    if ordered then
        message = message .. ", in the order the link gives."
    else
        message = message .. (read.hadOrder and ". The link's order could not be used, so" or ". It does not say what order they are taken in, so")
            .. " the order here is made up: the biggest tree first, from the top row down."
    end
    if leftOut > 0 then
        message = message .. (" Left out %d %s the game's rules do not allow."):format(leftOut, leftOut == 1 and "point" or "points")
    end
    setStatus(("Imported %d talent %s."):format(#picks, #picks == 1 and "point" or "points"))
    T.SetLevel(math.min(list.level, Talents.LevelOf(#picks)))
    return true, message
end

-- ------------------------------------------------------------------ the trees

local function talentTooltip(self)
    local talent = self.talent
    if not talent then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(talent.spell)
    end
    GameTooltip:AddLine(" ")
    local count = taken()
    local state = Talents.State(picks, count)
    GameTooltip:AddLine(("%s: rank %d of %d at level %d"):format(talent.name, state.ranks[talent] or 0, talent.ranks, level), 1, 1, 1)
    local levels = Talents.LevelsOf(picks, talent)
    if #levels > 0 then
        GameTooltip:AddLine(("In the plan at %s %s"):format(#levels == 1 and "level" or "levels", table.concat(levels, ", ")), 1, 0.82, 0, true)
    end
    local why = Talents.Blocked(index, state, talent)
    if why and (state.ranks[talent] or 0) < talent.ranks then
        GameTooltip:AddLine(why, 1, 0.4, 0.4, true)
    elseif not why and #picks < maxPicks() and (Talents.State(picks).ranks[talent] or 0) < talent.ranks then
        GameTooltip:AddLine(("Left-click: a point at level %d"):format(Talents.LevelOf(count + 1)), 0.6, 0.6, 0.6, true)
    end
    if Talents.LastOf(picks, talent, count) then
        GameTooltip:AddLine("Right-click: take its last point back", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function makeButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    b.ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b.ring:SetColorTexture(1, 0.82, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.rank = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
    b.coming = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.coming:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 3)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function(self, mouseButton)
        if not self.talent then
            return
        end
        if mouseButton == "RightButton" then
            T.TakeBack(self.talent)
        else
            T.Add(self.talent)
        end
        if self:IsMouseOver() then
            talentTooltip(self)
        end
    end)
    b:SetScript("OnEnter", talentTooltip)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return b
end

local function treeLeft(treeIndex)
    return MARGIN + (treeIndex - 1) * (TREE_WIDTH + TREE_GAP)
end

local function place(region, talent, treeIndex)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", frame, "TOPLEFT", treeLeft(treeIndex) + (talent.column - 1) * CELL + (CELL - ICON) / 2,
        TREES_TOP - (talent.row - 1) * CELL - (CELL - ICON) / 2)
end

-- Puts a class's talents in their places, and a line from each talent to the one that needs it (always
-- straight down, or to the talent on its right).
local function layout()
    local lineCount = 0
    for treeIndex = 1, 3 do
        local tree = index and index.trees[treeIndex]
        headers[treeIndex]:SetShown(tree ~= nil)
        local used = 0
        for _, talent in ipairs(tree and tree.talents or {}) do
            used = used + 1
            local b = buttons[treeIndex][used] or makeButton(frame)
            buttons[treeIndex][used] = b
            b.talent = talent
            b.icon:SetTexture(icon(talent.spell))
            place(b, talent, treeIndex)
            b:Show()
            local needs = talent.needs
            if needs then
                lineCount = lineCount + 1
                local line = lines[lineCount] or frame:CreateTexture(nil, "BORDER")
                lines[lineCount] = line
                line.from, line.to = needs, talent
                line:ClearAllPoints()
                local x = treeLeft(treeIndex) + (needs.column - 1) * CELL + CELL / 2
                local y = TREES_TOP - (needs.row - 1) * CELL - CELL / 2
                if needs.row == talent.row then
                    line:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y + 1)
                    line:SetSize((talent.column - needs.column) * CELL, 3)
                else
                    line:SetPoint("TOPLEFT", frame, "TOPLEFT", x - 1, y)
                    line:SetSize(3, (talent.row - needs.row) * CELL)
                end
                line:Show()
            end
        end
        for i = used + 1, #buttons[treeIndex] do
            buttons[treeIndex][i].talent = nil
            buttons[treeIndex][i]:Hide()
        end
    end
    for i = lineCount + 1, #lines do
        lines[i]:Hide()
    end
end

-- ------------------------------------------------------------------ the order rows

local function makeRow()
    local r = CreateFrame("Button", nil, orderChild)
    r:SetHeight(ROW_HEIGHT)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.text:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r:SetScript("OnClick", function(self)
        if self.run then
            disarm()
            setStatus("")
            T.SetLevel(self.run.last)
        end
    end)
    return r
end

-- The plan's rows in two columns, the first filled before the second. The row of the slider's level is gold,
-- later ones grey.
local function drawOrder()
    local runs = Talents.Runs(picks)
    T.runs = runs
    local perColumn = math.max(ORDER_ROWS, math.ceil(#runs / 2))
    local columnWidth = math.floor((orderChild:GetWidth() or 440) / 2)
    local current
    for i, run in ipairs(runs) do
        local r = rows[i] or makeRow()
        rows[i] = r
        r.run = run
        local column, line = math.floor((i - 1) / perColumn), (i - 1) % perColumn
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", orderChild, "TOPLEFT", column * columnWidth, -line * ROW_HEIGHT)
        r:SetWidth(columnWidth - 4)
        r.text:SetText(Talents.RunText(run))
        if level >= run.first and level <= run.last then
            colour(r.text, GOLD)
            current = line
        elseif run.first > level then
            colour(r.text, GREY)
        else
            colour(r.text, WHITE)
        end
        r:Show()
    end
    for i = #runs + 1, #rows do
        rows[i].run = nil
        rows[i]:Hide()
    end
    orderChild:SetHeight(math.max(1, math.min(perColumn, #runs) * ROW_HEIGHT))
    -- Keep the slider's row in sight when the plan is long enough to scroll.
    if current and perColumn > ORDER_ROWS then
        local top, offset, height = current * ROW_HEIGHT, scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
        if top < offset then
            scroll:SetVerticalScroll(top)
        elseif height > 0 and top + ROW_HEIGHT > offset + height then
            scroll:SetVerticalScroll(top + ROW_HEIGHT - height)
        end
    end
end

-- ------------------------------------------------------------------ drawing

-- What the line under the slider says: the talent of the slider's level, and what comes next.
function T.PickLine()
    local count, first = taken(), Talents.FIRST_LEVEL
    local parts = {}
    if #picks == 0 then
        parts[1] = "No talents planned yet."
    elseif level < first then
        parts[1] = ("The first talent point comes at level %d."):format(first)
    elseif Talents.LevelOf(count) == level then
        local talent = picks[count]
        parts[1] = ("Level %d: %s."):format(level, Talents.PickText(talent, Talents.State(picks, count).ranks[talent]))
    else
        parts[1] = ("The plan ends at level %d."):format(Talents.LevelOf(#picks))
    end
    if count < #picks then
        local talent = picks[count + 1]
        parts[2] = ("Next, level %d: %s."):format(Talents.LevelOf(count + 1),
            Talents.PickText(talent, Talents.State(picks, count + 1).ranks[talent]))
    elseif #picks < maxPicks() then
        parts[2] = ("Left-click a talent to plan level %d's point."):format(Talents.LevelOf(#picks + 1))
    end
    return table.concat(parts, " ")
end

-- Shows the plan at the slider's level.
function T.Draw()
    if not frame or not frame:IsShown() or not index then
        return
    end
    local count = taken()
    local state = Talents.State(picks, count)
    -- The level of each talent's next point after the slider's level.
    local coming = {}
    for i = count + 1, #picks do
        coming[picks[i]] = coming[picks[i]] or Talents.LevelOf(i)
    end
    local atLevel = count > 0 and Talents.LevelOf(count) == level and picks[count] or nil
    for treeIndex, tree in ipairs(index.trees) do
        headers[treeIndex]:SetText(("%s  |cffffffff%d|r"):format(tree.name, state.trees[treeIndex]))
        for _, b in ipairs(buttons[treeIndex]) do
            local talent = b.talent
            if talent then
                -- In colour: a talent with points, or one that can take a point at this level.
                local rank = state.ranks[talent] or 0
                local open = rank > 0 or not Talents.Blocked(index, state, talent)
                b.icon:SetDesaturated(not open)
                b.icon:SetAlpha(open and 1 or 0.6)
                b.ring:SetShown(talent == atLevel)
                b.rank:SetText(rank .. "/" .. talent.ranks)
                colour(b.rank, rank == talent.ranks and GOLD or (open and GREEN or GREY))
                b.coming:SetText(coming[talent] and tostring(coming[talent]) or "")
                colour(b.coming, PALE)
            end
        end
    end
    for _, line in ipairs(lines) do
        if line:IsShown() then
            local met = (state.ranks[line.from] or 0) >= line.from.ranks
            line:SetColorTexture(met and 1 or 0.35, met and 0.82 or 0.35, met and 0 or 0.35, met and 0.9 or 0.7)
        end
    end
    levelText:SetText(("Level %d: %d of %d planned %s"):format(level, count, #picks, #picks == 1 and "point" or "points"))
    pickText:SetText(T.PickLine())
    minus:SetEnabled(level > Talents.FIRST_LEVEL - 1)
    plus:SetEnabled(level < Profile.MaxLevel())
    clear:SetEnabled(#picks > 0)
    clear:SetText(armed == "clear" and "Sure?" or "Clear")
    useMine:SetText(armed == "mine" and "Sure?" or "Use my talents")
    drawOrder()
end

-- Reads the shown list's plan again when the list, its class, its level or the saved plan changed, and draws.
function T.Refresh()
    if not frame or not frame:IsShown() then
        return
    end
    local id, list = Lists.Active()
    if not list then
        frame:Hide()
        return
    end
    frame:SetTitle("Talents: " .. list.name)
    local sameList = shown.id == id and shown.class == list.class
    if not sameList or shown.text ~= list.talents then
        local leftOut
        index = Talents.For(list.class)
        picks, leftOut = Lists.Talents(list)
        disarm()
        layout()
        setStatus(leftOut > 0 and ("%d saved talent %s not fit this class's trees and %s not shown. They are kept until the plan is changed."):format(
            leftOut, leftOut == 1 and "point does" or "points do", leftOut == 1 and "is" or "are") or "")
    end
    local moved = not sameList or shown.level ~= list.level
    shown = { id = id, class = list.class, text = list.talents, level = list.level }
    local own = Profile.Player().class == list.class
    useMine:SetEnabled(own)
    T.useMineTip = own and "Make your character's own talents this list's plan."
        or ("This list is for a %s, and your character is not one."):format(ns.CLASS_NAMES[list.class] or "class")
    if moved then
        -- Open at the list's level, or at the plan's end when it stops before that.
        T.SetLevel(math.min(list.level, Talents.LevelOf(#picks)))
    else
        T.Draw()
    end
end

local function create()
    local f = UI.Window("ItemPlannerTalentsFrame", WIDTH, HEIGHT, "Talents")
    f:SetPoint("CENTER")
    frame = f

    for treeIndex = 1, 3 do
        local header = UI.Label(f, "", "GameFontNormal")
        header:SetPoint("TOP", f, "TOPLEFT", treeLeft(treeIndex) + TREE_WIDTH / 2, -30)
        headers[treeIndex] = header
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetPoint("TOPLEFT", f, "TOPLEFT", treeLeft(treeIndex), TREES_TOP)
        back:SetSize(TREE_WIDTH, Talents.ROWS * CELL)
        back:SetColorTexture(0, 0, 0, 0.45)
    end

    -- The level: minus, the slider, plus; the mouse wheel over the slider or the trees does the same.
    local sliderTop = TREES_TOP - Talents.ROWS * CELL - 10
    local function wheel(_, delta)
        disarm()
        T.SetLevel(level + (delta > 0 and 1 or -1))
    end
    minus = UI.Button(f, "-", 22, function()
        disarm()
        T.SetLevel(level - 1)
    end)
    minus:SetPoint("TOPLEFT", f, "TOPLEFT", MARGIN, sliderTop)
    slider = CreateFrame("Slider", nil, f)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(180, 18)
    slider:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    slider:SetMinMaxValues(Talents.FIRST_LEVEL - 1, Profile.MaxLevel())
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetHeight(6)
    track:SetColorTexture(0, 0, 0, 0.7)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= level then
            disarm()
            T.SetLevel(value)
        end
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", wheel)
    UI.Explain(slider, "The level the trees are shown at. Drag it, click - and +, or turn the mouse wheel over the trees.")
    plus = UI.Button(f, "+", 22, function()
        disarm()
        T.SetLevel(level + 1)
    end)
    plus:SetPoint("LEFT", slider, "RIGHT", 6, 0)
    levelText = UI.Label(f, "", "GameFontHighlight")
    levelText:SetPoint("LEFT", plus, "RIGHT", 10, 0)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", wheel)

    -- Two lines: two long talent names do not fit on one.
    pickText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pickText:SetPoint("TOPLEFT", f, "TOPLEFT", MARGIN + 2, sliderTop - 26)
    pickText:SetPoint("RIGHT", f, "RIGHT", -MARGIN, 0)
    pickText:SetHeight(24)
    pickText:SetJustifyH("LEFT")
    pickText:SetJustifyV("TOP")
    pickText:SetWordWrap(true)

    -- The plan's rows.
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, sliderTop - 54)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 60)
    scroll = CreateFrame("ScrollFrame", nil, f.Inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -5)
    scroll:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -26, 5)
    orderChild = CreateFrame("Frame", nil, scroll)
    orderChild:SetSize(WIDTH - 44, 1)
    scroll:SetScrollChild(orderChild)
    scroll:HookScript("OnSizeChanged", function(_, width)
        orderChild:SetWidth(width)
    end)

    clear = UI.Button(f, "Clear", 60, T.Clear)
    clear:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
    UI.Explain(clear, "Take every talent out of the plan.")
    useMine = UI.Button(f, "Use my talents", 116, T.UseMine)
    useMine:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    import = UI.Button(f, "Import", 60, function()
        disarm()
        T.Draw()
        UI.ShareWindow.ShowTalentsImport()
    end)
    import:SetPoint("RIGHT", useMine, "LEFT", -4, 0)
    UI.Explain(import, "Make a Wowhead talent calculator link, with its talent order, or a talent string this list's plan.")
    -- Disabled, it still says why in its tooltip.
    UI.Explain(useMine, function()
        return T.useMineTip or ""
    end)
    useMine:SetMotionScriptsWhileDisabled(true)
    -- Messages have the two lines above the buttons.
    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 32)
    status:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    status:SetHeight(24)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("BOTTOM")
    status:SetWordWrap(true)

    f:SetScript("OnShow", function()
        shown = {}
        T.Refresh()
    end)
    f:SetScript("OnHide", function()
        disarm()
        alone = nil
    end)
    T.frame, T.slider, T.levelText, T.pickText, T.status = f, slider, levelText, pickText, status
    T.headers, T.buttons, T.lines, T.rows = headers, buttons, lines, rows
    T.useMine, T.clear, T.minus, T.plus, T.import = useMine, clear, minus, plus, import
    return f
end

-- The picks and the slider's level, for the tests.
function T.Plan()
    return picks, level
end

-- The gear list window's Talents button: shows the window, or hides it when it is open.
function T.Toggle()
    local f = frame or create()
    alone = nil
    f:SetShown(not f:IsShown())
end

-- The minimap button's menu: the talent plan of the character's gear list (Lists.Choose), in this window on
-- its own (the user, 2026-12-14: "a talents option that opens straight to the talents ... Maybe it's dependant
-- on a gearlist being selected?"). Returns false when there is no gear list to have one.
function T.Open()
    if not Lists.Choose() then
        return false
    end
    local wasShown = frame and frame:IsShown()
    T.Show()
    alone = alone or not wasShown
    return true
end

-- The gear list window closed. A talents window opened from it closes with it; one opened on its own stays.
function T.ListClosed()
    if not alone then
        T.Hide()
    end
end

function T.Show()
    local f = frame or create()
    f:Show()
    T.Refresh()
end

function T.Hide()
    if frame then
        frame:Hide()
    end
end
