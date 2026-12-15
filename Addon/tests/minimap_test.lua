-- Tests for the minimap button with and without LibDBIcon (UI/MinimapButton.lua), run outside the game by
-- Addon/tests/run.py with ui_stubs.lua, each mode in a fresh game of its own. Called with (ns, T, check, mode):
--   "library"  another addon has brought LibDataBroker and LibDBIcon: the button is LibDBIcon's
--   "broken"   the LibDBIcon that is loaded fails to make a button: the button made here is used
--   "half"     LibDBIcon without LibDataBroker: the button made here is used
-- The stand-ins below have only the parts of the two libraries the addon calls.

local ns, T, check, mode = ...
local UI = ns.UI

local objects, made, calls = {}, {}, {}
local broker = {
    NewDataObject = function(_, name, object)
        if objects[name] then return nil end
        objects[name] = object
        return object
    end,
}
local icons = {
    Register = function(_, name, object, db)
        if mode == "broken" then error("LibDBIcon-1.0: no button today") end
        local b = CreateFrame("Button", "LibDBIcon10_" .. name, Minimap)
        b.dataObject, b.db = object, db
        b:SetScript("OnClick", function(self, mouseButton) object.OnClick(self, mouseButton) end)
        b:SetShown(not db.hide)
        made[name] = b
    end,
    GetMinimapButton = function(_, name) return made[name] end,
    Show = function(_, name) calls[#calls + 1] = "show " .. name made[name]:Show() end,
    Hide = function(_, name) calls[#calls + 1] = "hide " .. name made[name]:Hide() end,
}
local libraries = { ["LibDBIcon-1.0"] = icons }
if mode ~= "half" then
    libraries["LibDataBroker-1.1"] = broker
end
LibStub = {
    GetLibrary = function(_, major, silent)
        if not libraries[major] and not silent then error("no library " .. major) end
        return libraries[major]
    end,
}

-- A place and a hidden state saved by an earlier version, which kept the place as "angle".
ns.db.minimap = { angle = 90, hide = true }
T.fire("PLAYER_LOGIN")
local B = UI.MinimapButton
local button = B.button
local MENU = { "ItemPlanner", "Open or close the window", "Gear list", "Talents (make a gear list first)", "Options", "Hide this button (/ip minimap brings it back)" }
local TOOLTIP = { "ItemPlanner", "Click to open or close the window.", "Right-click for the gear list, talents and options.", "Drag to move this button." }

if mode == "library" then
    check("library: the button is LibDBIcon's, and none is made here", { B.fromLibrary, button == _G.LibDBIcon10_ItemPlanner, _G.ItemPlannerMinimapButton },
        { true, true, nil })
    local object = objects.ItemPlanner
    check("library: a launcher with the addon's icon", { object.type, object.text, object.icon }, { "launcher", "ItemPlanner", "Interface\\AddOns\\ItemPlanner\\Media\\Logo.tga" })
    check("library: it keeps its place and its hiding in the addon's settings, in the library's words", { button.db == ns.db.minimap, ns.db.minimap },
        { true, { minimapPos = 90, hide = true } })
    check("library: hidden as it was saved", { button:IsShown(), B.IsShown() }, { false, false })
    SlashCmdList.ITEMPLANNER("minimap")
    check("library: /ip minimap shows it through the library", { button:IsShown(), ns.db.minimap.hide, calls }, { true, false, { "show ItemPlanner" } })
    button:Click("LeftButton")
    local main = _G.ItemPlannerFrame
    check("library: a click opens the window", main ~= nil and main:IsShown(), true)
    button:Click("MiddleButton")
    check("library: a middle click does nothing", main:IsShown(), true)
    button:Click("LeftButton")
    check("library: a click again closes it", main:IsShown(), false)
    button:Click("RightButton")
    check("library: a right-click opens the menu", T.texts(T.lastMenu), MENU)
    local tooltip = CreateFrame("GameTooltip", "PretendLibDBIconTooltip")
    object.OnTooltipShow(tooltip)
    check("library: the tooltip's lines", tooltip._lines, TOOLTIP)
    local printed = #T.printed
    T.choose(T.lastMenu, "Hide this button (/ip minimap brings it back)")
    check("library: the menu hides it, and says how to bring it back", { button:IsShown(), ns.db.minimap.hide, calls[#calls], T.printed[#T.printed]:find("/ip minimap", 1, true) ~= nil,
        #T.printed - printed }, { false, true, "hide ItemPlanner", true, 1 })
    UI.Options.Open()
    UI.Options.minimapCheck:SetChecked(true)
    UI.Options.minimapCheck:Click()
    check("library: the options page shows it again", { button:IsShown(), ns.db.minimap.hide }, { true, false })
else
    check(mode .. ": the button is the one made here", { B.fromLibrary, button == _G.ItemPlannerMinimapButton, _G.LibDBIcon10_ItemPlanner }, { false, true, nil })
    check(mode .. ": at the saved place, hidden as saved", { ns.db.minimap, button:IsShown() }, { { minimapPos = 90, hide = true }, false })
    SlashCmdList.ITEMPLANNER("minimap")
    check(mode .. ": /ip minimap shows it", { button:IsShown(), ns.db.minimap.hide, #calls }, { true, false, 0 })
    button:Click("RightButton")
    check(mode .. ": the menu", T.texts(T.lastMenu), MENU)
    GameTooltip._lines = nil
    button:GetScript("OnEnter")(button)
    check(mode .. ": the tooltip's lines", GameTooltip._lines, TOOLTIP)
    button:GetScript("OnDragStart")(button)
    button:GetScript("OnUpdate")(button)
    button:GetScript("OnDragStop")(button)
    check(mode .. ": dragging saves the place in the library's words", { ns.db.minimap.minimapPos, ns.db.minimap.angle }, { 0, nil })
end
