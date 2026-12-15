-- The addon's page in the game's options (Esc > Options > AddOns > ItemPlanner). Registered through the
-- Settings API as a canvas drawn here, as Auctionator, Leatrix Plus and Questie register theirs on this
-- client. /ip options and the minimap button's menu open it. Every change applies at once.
--
--   Display        the minimap button; how many items per slot the "By slot" list shows
--   Item tooltips  the item's power against what is worn; the "ItemPlanner: on <list>" line
--   Marks          clear this character's "I have this" marks or ignored items, after a second click

local _, ns = ...
local UI, Options, Profile = ns.UI, ns.Options, ns.Profile

local O = {}
UI.Options = O

local panel, category, minimapCheck, powerCheck, tooltipCheck, perSlotDrop, marksTitle, status
local markRows = {} -- kind => { text, button }
local armed         -- the kind whose Clear button was clicked once

local MARKS = {
    { kind = "have", label = "\"I have this\" marks", one = "\"I have this\" mark", many = "\"I have this\" marks" },
    { kind = "ignored", label = "Ignored items", one = "ignored item", many = "ignored items" },
}

local function plural(n, one, many)
    return ("%d %s"):format(n, n == 1 and one or many)
end

local function setStatus(text)
    status:SetText(text or "")
end

-- Fills the page in from the saved settings.
function O.Refresh()
    if not panel then
        return
    end
    minimapCheck:SetChecked(UI.MinimapButton.IsShown())
    powerCheck:SetChecked(Options.Get("tooltipPower") and true or false)
    tooltipCheck:SetChecked(Options.Get("tooltipLists") and true or false)
    if perSlotDrop.GenerateMenu then
        perSlotDrop:GenerateMenu()
    end
    marksTitle:SetText(("Marks for %s"):format(Profile.CharKey()))
    local have, ignored = Profile.MarkCounts()
    local counts = { have = have, ignored = ignored }
    for _, m in ipairs(MARKS) do
        local row = markRows[m.kind]
        row.text:SetText(("%s: %d"):format(m.label, counts[m.kind]))
        row.button:SetEnabled(counts[m.kind] > 0)
        row.button:SetText(armed == m.kind and "Sure?" or "Clear")
    end
end

local function clear(m)
    local have, ignored = Profile.MarkCounts()
    local n = m.kind == "have" and have or ignored
    if armed ~= m.kind then
        armed = m.kind
        setStatus(("Click Sure? to clear %s's %s. This cannot be undone."):format(Profile.CharKey(), plural(n, m.one, m.many)))
        O.Refresh()
        return
    end
    armed = nil
    Profile.ClearMarks(m.kind)
    setStatus(("Cleared %s's %s."):format(Profile.CharKey(), plural(n, m.one, m.many)))
    O.Refresh()
    UI.RefreshAll()
end

local function heading(f, text, y)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", 16, y)
    fs:SetText(text)
    return fs
end

-- A tick box with its label; clicking the label ticks it too.
local function checkbox(f, text, y, onClick)
    local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    c:SetPoint("TOPLEFT", f, "TOPLEFT", 16, y)
    c:SetHitRectInsets(0, -320, 0, 0)
    local label = UI.Label(f, text, "GameFontHighlight")
    label:SetPoint("LEFT", c, "RIGHT", 2, 1)
    c.label = label
    c:SetScript("OnClick", function(self)
        onClick(self:GetChecked() and true or false)
    end)
    return c
end

local function perSlotMenu(_, root)
    for _, n in ipairs(Options.PER_SLOT_CHOICES) do
        root:CreateRadio(tostring(n), function()
            return Options.Get("perSlot") == n
        end, function()
            Options.Set("perSlot", n)
            UI.RefreshAll()
        end, n)
    end
end

local function build(f)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
    title:SetText("ItemPlanner")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ItemPlanner", "Version")
    local about = UI.Label(f, ("%sType /ip to open the window, or /ip options to come back to this page."):format(
        version and ("Version " .. version .. ". ") or ""), "GameFontHighlightSmall")
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    heading(f, "Display", -70)
    minimapCheck = checkbox(f, "Show the minimap button", -88, function(on)
        UI.MinimapButton.SetShown(on, true)
    end)
    local perSlotLabel = UI.Label(f, "Items per slot in the \"By slot\" list", "GameFontHighlight")
    perSlotLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -130)
    perSlotDrop = UI.Dropdown(f, 70, perSlotMenu)
    perSlotDrop:SetPoint("LEFT", perSlotLabel, "RIGHT", 10, 0)
    local perSlotNote = UI.Label(f, "\"Show all\" on a slot's header lists every item for that slot.", "GameFontDisableSmall")
    perSlotNote:SetPoint("TOPLEFT", perSlotLabel, "BOTTOMLEFT", 0, -10)

    heading(f, "Item tooltips", -186)
    powerCheck = checkbox(f, "Show an item's power against what you wear", -204, function(on)
        Options.Set("tooltipPower", on)
    end)
    local powerNote = UI.Label(f, "A line such as \"ItemPlanner: power 45.5 (+3.2 than worn)\" on gear your class can use, scored with the main window's weights. The first one loads the item database, as opening the window does.", "GameFontDisableSmall")
    powerNote:SetPoint("TOPLEFT", f, "TOPLEFT", 50, -234)
    powerNote:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    powerNote:SetJustifyH("LEFT")
    tooltipCheck = checkbox(f, "Show when an item is on one of your gear lists", -268, function(on)
        Options.Set("tooltipLists", on)
    end)
    local tooltipNote = UI.Label(f, "A line such as \"ItemPlanner: on 19 Twink\" in the tooltip of every item on a list: in your bags, at vendors, in chat links.", "GameFontDisableSmall")
    tooltipNote:SetPoint("TOPLEFT", f, "TOPLEFT", 50, -298)
    tooltipNote:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    tooltipNote:SetJustifyH("LEFT")

    marksTitle = heading(f, "Marks", -338)
    local marksNote = UI.Label(f, "Each character keeps its own marks. Clearing them cannot be undone.", "GameFontDisableSmall")
    marksNote:SetPoint("TOPLEFT", marksTitle, "BOTTOMLEFT", 0, -6)
    for i, m in ipairs(MARKS) do
        local y = -376 - (i - 1) * 30
        local text = UI.Label(f, "", "GameFontHighlight")
        text:SetPoint("TOPLEFT", f, "TOPLEFT", 20, y - 4)
        local button = UI.Button(f, "Clear", 80, function()
            clear(m)
        end)
        button:SetPoint("TOPLEFT", f, "TOPLEFT", 240, y)
        markRows[m.kind] = { text = text, button = button }
    end
    status = UI.Label(f, "", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -444)
    status:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    status:SetJustifyH("LEFT")
end

local function register()
    panel = CreateFrame("Frame")
    panel.name = "ItemPlanner"
    build(panel)
    -- Hidden until the options window shows it, so that showing it runs OnShow, which fills it in.
    panel:Hide()
    panel:SetScript("OnShow", O.Refresh)
    panel:SetScript("OnHide", function()
        armed = nil
        setStatus("")
    end)
    -- The options window calls these: changes apply at once, and Defaults puts back every option (not marks).
    panel.OnCommit = function() end
    panel.OnRefresh = O.Refresh
    panel.OnDefault = function()
        Options.Reset()
        UI.MinimapButton.SetShown(true, true)
        O.Refresh()
        UI.RefreshAll()
    end
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "ItemPlanner")
        Settings.RegisterAddOnCategory(category)
    end
    O.panel, O.category, O.minimapCheck, O.tooltipCheck, O.perSlotDrop = panel, category, minimapCheck, tooltipCheck, perSlotDrop
    O.powerCheck = powerCheck
    O.marksTitle, O.markRows, O.status = marksTitle, markRows, status
end

-- Opens the game's options window at this page.
function O.Open()
    if not category then
        ns.Print("the game's options window cannot show ItemPlanner's page here.")
        return
    end
    Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
end

-- Registered once the player is in the world, when the saved variables exist.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    register()
end)
