-- A button on the minimap's edge that opens and closes the window. Drag it around the edge to move it;
-- right-click for a menu: the window, the gear list window, the talents of the character's gear list, the
-- options. /ip minimap shows or hides it.
--
-- The button is LibDBIcon's when another addon has brought that library and LibDataBroker into the game, and
-- one made here when none has. Addons that gather the minimap's buttons know LibDBIcon's and treat any other
-- as a stranger: Leatrix Plus put the one made here in its button frame with the tooltip "This is a custom
-- button. Please ask the addon author to use the standard LibDBIcon library instead." (the user's picture,
-- 2026-12-14). The library is not shipped with ItemPlanner: its own files give its licence as All Rights
-- Reserved (LibDBIcon-1.0.toc, v12.1.2) and LibDataBroker's give none. Using a copy that is already loaded
-- needs no copy of ours. Both buttons keep their place and whether they are hidden in ItemPlannerDB.minimap,
-- in LibDBIcon's words (minimapPos, hide), so the button stays where it is when the library comes or goes.

local _, ns = ...
local UI = ns.UI

local Button = {}
UI.MinimapButton = Button

local NAME = "ItemPlanner" -- LibDBIcon calls its button LibDBIcon10_ItemPlanner
local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local DEFAULT_ANGLE = 200 -- degrees, measured from the right, anticlockwise

local button -- the button on the minimap, whichever made it
local icons  -- LibDBIcon, when it made the button

local function settings()
    ns.db.minimap = ns.db.minimap or {}
    local s = ns.db.minimap
    -- The place was kept as "angle" until 2026-12-14; the number means the same.
    s.minimapPos = s.minimapPos or s.angle or DEFAULT_ANGLE
    s.angle = nil
    return s
end

local function menu(owner)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("ItemPlanner")
        root:CreateButton("Open or close the window", UI.Main.Toggle)
        root:CreateButton("Gear list", UI.List.Open)
        -- A talent plan belongs to a gear list, so the entry names the one it opens: the list the gear list
        -- window shows for this character. With no gear list it is greyed.
        local _, list = ns.Lists.Choose()
        local talents = root:CreateButton(list and ("Talents: " .. list.name) or "Talents (make a gear list first)", function()
            UI.Talents.Open()
        end)
        talents:SetEnabled(list ~= nil)
        root:CreateButton("Options", function()
            UI.Options.Open()
        end)
        root:CreateButton("Hide this button (/ip minimap brings it back)", function()
            Button.SetShown(false)
        end)
    end)
end

local function click(self, mouseButton)
    if mouseButton == "RightButton" then
        menu(self)
    elseif mouseButton == "LeftButton" then
        UI.Main.Toggle()
    end
end

local function tooltipLines(tooltip)
    tooltip:AddLine("ItemPlanner")
    tooltip:AddLine("Click to open or close the window.", 1, 1, 1)
    tooltip:AddLine("Right-click for the gear list, talents and options.", 1, 1, 1)
    tooltip:AddLine("Drag to move this button.", 0.7, 0.7, 0.7)
end

-- ------------------------------------------------------------------ LibDBIcon's button

-- Makes the button with LibDBIcon when another addon has loaded it. Returns false when none has, or when the
-- copy that is loaded does not make one; the button made here is used then.
local function createWithLibrary()
    local stub = _G.LibStub
    if type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then
        return false
    end
    local broker, library = stub:GetLibrary("LibDataBroker-1.1", true), stub:GetLibrary("LibDBIcon-1.0", true)
    if not broker or not library then
        return false
    end
    local ok, made = pcall(function()
        local object = broker:NewDataObject(NAME, {
            type = "launcher",
            text = "ItemPlanner",
            icon = ICON,
            OnClick = click,
            OnTooltipShow = tooltipLines,
        })
        library:Register(NAME, object, settings())
        return library:GetMinimapButton(NAME)
    end)
    if not ok or not made then
        return false
    end
    icons, button = library, made
    return true
end

-- ------------------------------------------------------------------ the button made here

local function place(angle)
    local radians = math.rad(angle)
    local radius = Minimap:GetWidth() / 2 + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(radians) * radius, math.sin(radians) * radius)
end

-- The angle from the minimap's centre to the cursor, in degrees.
local function cursorAngle()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    return math.deg(math.atan2(py / scale - my, px / scale - mx)) % 360
end

local function createOwn()
    local b = CreateFrame("Button", "ItemPlannerMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", click)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local angle = cursorAngle()
            settings().minimapPos = angle
            place(angle)
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        tooltipLines(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button = b
    place(settings().minimapPos)
    b:SetShown(not settings().hide)
end

-- ------------------------------------------------------------------ either

local function create()
    if not createWithLibrary() then
        createOwn()
    end
    Button.button, Button.fromLibrary = button, icons ~= nil
end

-- quiet: say nothing in chat (the options page shows the change itself).
function Button.SetShown(show, quiet)
    settings().hide = not show
    if icons then
        if show then
            icons:Show(NAME)
        else
            icons:Hide(NAME)
        end
    elseif button then
        button:SetShown(show)
    end
    if not show and not quiet then
        ns.Print("minimap button hidden. Type /ip minimap to bring it back, or use the addons button by the minimap.")
    end
end

function Button.IsShown()
    return not settings().hide
end

function Button.Toggle()
    Button.SetShown(settings().hide == true)
end

-- Made once the player is in the world, when the minimap and the saved variables both exist.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        create()
    end
end)
