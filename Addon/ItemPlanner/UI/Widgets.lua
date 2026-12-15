-- Small helpers shared by the windows. Loaded before the other UI files; makes ns.UI.

local addonName, ns = ...

local UI = {}
ns.UI = UI

-- A picture shipped in the addon's Media folder (drawn by the scripts in Addon/tools).
function UI.Media(name)
    return ("Interface\\AddOns\\%s\\Media\\%s.tga"):format(addonName, name)
end

-- The gear list the gear list window shows, while it is open: id, list. The main window marks the items on it
-- and compares with its picks only then; closed, the main window is the character's own again.
function UI.ShownList()
    local window = UI.List and UI.List.frame
    if window and window:IsShown() then
        return ns.Lists.Active()
    end
    return nil
end

function UI.Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    fs:SetText(text)
    return fs
end

-- A dropdown in the game's own style, as Questie makes them on this client.
function UI.Dropdown(parent, width, generator)
    local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    d:SetWidth(width)
    d:SetupMenu(generator)
    return d
end

function UI.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- A small button with a picture instead of words, tinted gold like the buttons' words.
function UI.IconButton(parent, texture, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(26, 22)
    b:SetScript("OnClick", onClick)
    local icon = b:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("CENTER")
    icon:SetTexture(texture)
    icon:SetVertexColor(1, 0.82, 0)
    b.icon = icon
    b:HookScript("OnEnable", function()
        icon:SetVertexColor(1, 0.82, 0)
    end)
    b:HookScript("OnDisable", function()
        icon:SetVertexColor(0.5, 0.5, 0.5)
    end)
    return b
end

-- A tooltip of one wrapped line for any frame. text can be a function, asked each time. hook: add to the
-- frame's own OnEnter and OnLeave (a dropdown lights up with them) instead of replacing them.
function UI.Explain(frame, text, hook)
    local set = hook and frame.HookScript or frame.SetScript
    set(frame, "OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(type(text) == "function" and text() or text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    set(frame, "OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- A movable window with the game's standard frame, closed by Escape.
function UI.Window(name, width, height, title)
    local f = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(f)
    if title then
        f:SetTitle(title)
    end
    f:SetSize(width, height)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    table.insert(UISpecialFrames, name)
    return f
end
