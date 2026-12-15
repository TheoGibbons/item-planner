-- Dragging an item row onto the gear list window. The game's cursor only carries items the character has,
-- so it is left alone: a small copy of the row (icon and name) follows the mouse instead, and the gear list
-- window takes the item when the button is let go over it. Rows of the gear list window can be dragged
-- within it to reorder them.
--
-- The drag ends when the left button is let go, wherever the mouse is: the copy watches the button every
-- frame, as Auctionator does for its own drags. The game's own end of the drag (OnDragStop on the row) can
-- come early, once the mouse is out of the window the row is in, and is only trusted when the button is up.
-- The right button, pressed during a drag, cancels it.

local _, ns = ...
local UI = ns.UI

local Drag = {}
UI.Drag = Drag

local ghost

local function buttonDown(button)
    return IsMouseButtonDown and IsMouseButtonDown(button) and true or false
end

local function follow(self)
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / scale + 14, y / scale)
end

local function update(self)
    if not Drag.element then
        self:Hide()
        return
    end
    if buttonDown("RightButton") then
        Drag.Cancel()
    elseif not buttonDown("LeftButton") then
        Drag.Stop()
    else
        follow(self)
    end
end

local function makeGhost()
    ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(260, 26)
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetSize(24, 24)
    ghost.icon:SetPoint("LEFT")
    ghost.text = ghost:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ghost.text:SetPoint("LEFT", ghost.icon, "RIGHT", 6, 0)
    ghost:SetScript("OnUpdate", update)
    ghost:Hide()
    Drag.ghost = ghost
end

-- The element being dragged, or nil.
function Drag.Current()
    return Drag.element
end

function Drag.Start(element)
    local r = element and element.result
    if not r then
        return
    end
    if not ghost then
        makeGhost()
    end
    Drag.element = element
    ghost.icon:SetTexture((C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.id)) or 134400)
    ghost.text:SetText(ns.Format.ColoredName(ns.data, r.item, r.bonus))
    follow(ghost)
    ghost:Show()
    GameTooltip:Hide()
    if UI.List and UI.List.DragStarted then
        UI.List.DragStarted(element)
    end
end

-- Lets go: the gear list window takes the item if the mouse is over it.
function Drag.Stop()
    local element = Drag.element
    Drag.element = nil
    if ghost then
        ghost:Hide()
    end
    if element and UI.List and UI.List.DragStopped then
        UI.List.DragStopped(element)
    end
end

-- Ends the drag without putting the item anywhere.
function Drag.Cancel()
    local element = Drag.element
    Drag.element = nil
    if ghost then
        ghost:Hide()
    end
    if element and UI.List and UI.List.DragStopped then
        UI.List.DragStopped(element, true)
    end
end

-- The row's OnDragStop: ends the drag only when the left button is up already. While it is still held, the
-- copy following the mouse ends the drag when it is let go.
function Drag.RowStopped()
    if Drag.element and not buttonDown("LeftButton") then
        Drag.Stop()
    end
end
