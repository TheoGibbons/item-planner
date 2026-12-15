-- Stand-ins for the game's UI and unit functions, enough to run ItemPlanner's windows outside the game.
-- Loaded by run.py before the addon. Returns a table T of helpers for the tests:
--   T.printed           every line printed
--   T.fire(event, ...)  sends a game event to every frame registered for it
--   T.runTimers()       runs timers that are due (all of them; time does not pass)
--   T.render(box)       builds a row frame for every element of a list and returns the rows
--   T.menuOf(dropdown)  the entries a dropdown's menu would show
--   T.lastMenu          the entries of the last right-click menu opened
--   T.choose(menu, text) picks an entry by its text
--   T.inventory[slotID] the item link worn in a slot
--   T.level, T.class, T.faction   the pretend character
--   T.focus             the edit box with the keyboard focus; T.shift   Shift held
--   T.type(box, text)   clicks into an edit box and types text (replacing what was there)
--   T.press(key)        presses ENTER, ESCAPE or TAB in the focused edit box
--   T.bags[bag][slot]   item links in the bags; T.loaded[itemID] items the game has loaded
--   T.modifier          "CHATLINK" (Shift) or "DRESSUP" (Ctrl) held; T.handled  links the game's click handler got
--   T.texts(menu)       the texts of a menu's entries; T.tooltipHooks  the item tooltip hooks the addon added
--   T.hover(...)        puts the mouse over these frames; T.cursor = { "item", id, link }  an item on the cursor
--   T.buttons[name]     mouse buttons held down ("LeftButton", "RightButton")
--   T.settings          the pages registered with the game's options window, and the one opened last
--
-- Frames remember text, shown state, scripts, checked state and size. Any other widget method (a name
-- starting with a capital letter) does nothing, so layout calls need no stand-in. A field a template
-- would add (Inset, CloseButton) exists only when CreateFrame adds it here, so a missing one fails loudly.

local T = { printed = {}, frames = {}, timers = {}, inventory = {}, gameStats = {}, equipLoc = {}, level = 19, class = "WARRIOR", faction = "Alliance" }

function print(...)
    local t = {}
    for i = 1, select("#", ...) do
        t[i] = tostring((select(i, ...)))
    end
    T.printed[#T.printed + 1] = table.concat(t, " ")
end

local Methods = {}
local Meta = {}
Meta.__index = function(_, key)
    local m = Methods[key]
    if m then
        return m
    end
    if type(key) == "string" and key:match("^%u") then
        return function() end
    end
    return nil
end

local function new(kind, name, parent, template)
    local o = setmetatable({
        _kind = kind, _name = name, _parent = parent, _template = template, _scripts = {}, _events = {},
        _shown = true, _width = 100, _height = 100,
    }, Meta)
    T.frames[#T.frames + 1] = o
    if name then
        _G[name] = o
    end
    return o
end
T.new = new

function Methods:SetScript(script, fn) self._scripts[script] = fn end
function Methods:GetScript(script) return self._scripts[script] end
function Methods:HookScript(script, fn)
    local old = self._scripts[script]
    self._scripts[script] = function(...) if old then old(...) end fn(...) end
end
function Methods:Show()
    if not self._shown then
        self._shown = true
        local s = self._scripts.OnShow
        if s then s(self) end
    end
end
function Methods:Hide()
    if self._shown then
        self._shown = false
        -- A hidden edit box loses the focus.
        local f = T.focus
        while f do
            if f == self then T.focus:ClearFocus() break end
            f = f._parent
        end
        local s = self._scripts.OnHide
        if s then s(self) end
    end
end
function Methods:SetShown(show) if show then self:Show() else self:Hide() end end
function Methods:IsShown() return self._shown end
function Methods:IsVisible()
    local f = self
    while f do
        if not f._shown then return false end
        f = f._parent
    end
    return true
end
function Methods:SetText(text) self._text = text end
function Methods:GetText() return self._text end
function Methods:SetFormattedText(fmt, ...) self._text = fmt:format(...) end
function Methods:SetWordWrap(on) self._wordWrap = on and true or false end
-- A font string's height once its text wraps to its width: 6 units a letter, 12 a line. Colour codes take no room.
function Methods:GetStringHeight()
    local text = tostring(self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return math.max(1, math.ceil(#text * 6 / math.max(self._width or 1, 1))) * 12
end
function Methods:SetChecked(v) self._checked = v and true or false end
function Methods:GetChecked() return self._checked or false end
function Methods:SetAlpha(a) self._alpha = a end
function Methods:GetAlpha() return self._alpha or 1 end
function Methods:SetTexture(t) self._texture = t end
function Methods:SetDesaturated(v) self._desaturated = v and true or false end
function Methods:GetFrameLevel() return self._level or 1 end
function Methods:SetFrameLevel(level) self._level = level end
-- The mouse is over a frame when the test says so (T.hover).
function Methods:IsMouseOver() return self._mouseOver == true end
-- The rows a list showed in its last T.render.
function Methods:ForEachFrame(fn) for _, row in ipairs(self._frames or {}) do fn(row, row.element) end end
function Methods:SetTitle(t) self._title = t end
function Methods:SetSize(w, h) self._width, self._height = w, h end
function Methods:SetWidth(w) self._width = w end
function Methods:SetHeight(h) self._height = h end
function Methods:GetWidth() return self._width end
function Methods:GetHeight() return self._height end
function Methods:GetParent() return self._parent end
function Methods:GetName() return self._name end
function Methods:GetCenter() return 0, 0 end
function Methods:GetEffectiveScale() return 1 end
function Methods:CreateFontString(name) return new("FontString", name, self) end
function Methods:CreateTexture(name) return new("Texture", name, self) end
function Methods:RegisterEvent(event) self._events[event] = true end
function Methods:UnregisterEvent(event) self._events[event] = nil end
-- A disabled button ignores clicks, as in the game. (SetEnabled is above.)
function Methods:Enable() self._disabled = false end
function Methods:Disable() self._disabled = true end
function Methods:IsEnabled() return not self._disabled end
function Methods:Click(button)
    local s = self._scripts.OnClick
    if s and not self._disabled then s(self, button or "LeftButton") end
end
-- Edit box focus: one box at a time; losing it runs OnEditFocusLost.
function Methods:SetFocus()
    if T.focus and T.focus ~= self then T.focus:ClearFocus() end
    T.focus = self
end
function Methods:ClearFocus()
    if T.focus == self then
        T.focus = nil
        local s = self._scripts.OnEditFocusLost
        if s then s(self) end
    end
end
function Methods:HasFocus() return T.focus == self end
function Methods:SetupMenu(generator) self._menu = generator end
-- Where a frame is anchored: its SetPoint calls since the last ClearAllPoints.
function Methods:SetPoint(...) self._points = self._points or {} self._points[#self._points + 1] = { ... } end
function Methods:ClearAllPoints() self._points = {} end
-- Moving, by the player's drag; the clamp's insets; a lit button.
function Methods:StartMoving() self._moving = true end
function Methods:StopMovingOrSizing() self._moving = false end
function Methods:SetClampRectInsets(l, r, t, b) self._clampInsets = { l, r, t, b } end
function Methods:SetMovable(on) self._movable = on and true or false end
function Methods:IsMovable() return self._movable == true end
function Methods:LockHighlight() self._lit = true end
function Methods:UnlockHighlight() self._lit = false end
-- What a dropdown says when closed, from its translator (T.closedText).
function Methods:SetSelectionTranslator(fn) self._translator = fn end
function T.closedText(dropdown) return dropdown._translator and dropdown._translator() end
-- The character's face on a texture.
function SetPortraitTexture(texture, unit) texture._portrait = unit end
function Methods:SetVertexColor(r, g, b) self._color = { r, g, b } end
function Methods:SetTextColor(r, g, b) self._textColor = { r, g, b } end
-- The game runs OnEnable and OnDisable when a button's state changes.
function Methods:SetEnabled(on)
    local was = not self._disabled
    self._disabled = not on
    if was ~= (on and true or false) then
        local s = self._scripts and self._scripts[on and "OnEnable" or "OnDisable"]
        if s then s(self) end
    end
end
-- A list starts at the top unless asked to keep its place.
function Methods:SetDataProvider(provider, retain)
    self._provider = provider
    if not retain then self._scroll = 0 end
end
function Methods:GetDataProvider() return self._provider end
function Methods:GetScrollPercentage() return self._scroll or 0 end
function Methods:SetScrollPercentage(p) self._scroll = p end
-- A slider keeps its value within its limits, and runs OnValueChanged when the value changes.
function Methods:SetMinMaxValues(min, max) self._min, self._max = min, max end
function Methods:SetValue(v)
    v = math.max(self._min or v, math.min(self._max or v, v))
    if v ~= self._value then
        self._value = v
        local s = self._scripts.OnValueChanged
        if s then s(self, v, false) end
    end
end
function Methods:GetValue() return self._value or self._min or 0 end
-- Tooltip lines, for GameTooltip.
function Methods:AddLine(text) self._lines = self._lines or {} self._lines[#self._lines + 1] = text end
function Methods:SetHyperlink(link) self._lines = {} self._link = link end
function Methods:SetOwner(owner, anchor) self._owner, self._anchor = owner, anchor end

function CreateFrame(kind, name, parent, template)
    local f = new(kind, name, parent, template)
    if template == "ButtonFrameTemplate" then
        f.Inset = new("Frame", nil, f)
        f.CloseButton = new("Button", nil, f)
    end
    return f
end

UIParent = new("Frame", "UIParent")
Minimap = new("Frame", "Minimap")
Minimap._width = 140
GameTooltip = new("GameTooltip", "GameTooltip")
UISpecialFrames = {}
function ButtonFrameTemplate_HidePortrait() end

-- ScrollBox lists.
function CreateScrollBoxListLinearView()
    local view = setmetatable({}, Meta)
    function view:SetElementInitializer(template, init) self._template, self._init = template, init end
    function view:SetElementExtentCalculator(fn) self._extent = fn end
    return view
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) box._view = view end }
ScrollBoxConstants = { RetainScrollPosition = 1 }
function CreateDataProvider(list)
    local p = { items = {} }
    for i, v in ipairs(list or {}) do p.items[i] = v end
    function p:Insert(...) for i = 1, select("#", ...) do self.items[#self.items + 1] = (select(i, ...)) end end
    function p:GetSize() return #self.items end
    function p:Flush() self.items = {} end
    return p
end
-- Builds rows the way the ScrollBox would. Pass rows from an earlier render to reuse them (recycling).
function T.render(box, reuse)
    local view, rows = box._view, {}
    for i, element in ipairs(box._provider.items) do
        local row = reuse and reuse[i] or new(view._template, nil, box)
        assert(view._extent(i, element) > 0, "row height")
        view._init(row, element)
        rows[i] = row
    end
    box._frames = rows
    return rows
end

-- Puts the mouse over these frames, and nowhere else.
function T.hover(...)
    for _, f in ipairs(T.frames) do f._mouseOver = nil end
    for i = 1, select("#", ...) do
        local f = select(i, ...)
        if f then f._mouseOver = true end
    end
end

-- The game's cursor: T.cursor = { "item", itemID, link } while it holds an item from the bags.
function GetCursorPosition() return 500, 400 end
function GetCursorInfo()
    if T.cursor then return T.cursor[1], T.cursor[2], T.cursor[3] end
end
function CursorHasItem() return T.cursor ~= nil and T.cursor[1] == "item" end
-- Mouse buttons held down: T.buttons.LeftButton = true while a drag is under way.
T.buttons = {}
function IsMouseButtonDown(button) return T.buttons[button] == true end
function ClearCursor() T.cursor = nil end

-- Menus. Every entry can hold entries of its own (a submenu), as in the game; T.entry and T.choose work on
-- an entry as on a menu.
local function holdsEntries(holder)
    holder.entries = {}
    local function add(kind, text, isSelected, setSelected, data)
        local e = setmetatable({ kind = kind, text = text, isSelected = isSelected, setSelected = setSelected, data = data }, Meta)
        holdsEntries(e)
        holder.entries[#holder.entries + 1] = e
        return e
    end
    function holder:CreateRadio(text, isSelected, setSelected, data) return add("radio", text, isSelected, setSelected, data) end
    function holder:CreateCheckbox(text, isSelected, setSelected, data) return add("checkbox", text, isSelected, setSelected, data) end
    function holder:CreateButton(text, callback, data) return add("button", text, nil, callback, data) end
    function holder:CreateTitle(text) return add("title", text) end
    function holder:CreateDivider() return add("divider") end
    return holder
end
local function newMenu()
    return holdsEntries({})
end
-- The texts of a menu's entries (dividers as "-"), for checking a whole menu at once.
function T.texts(menu)
    local out = {}
    for _, e in ipairs(menu.entries) do
        out[#out + 1] = e.kind == "divider" and "-" or e.text
    end
    return out
end

-- Item tooltips: the addon's post-call hooks, run by the test with a tooltip of its own.
T.tooltipHooks = {}
Enum = { TooltipDataType = { Item = 0 } }
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn) T.tooltipHooks[#T.tooltipHooks + 1] = { kind = kind, fn = fn } end,
}
MenuUtil = {
    CreateContextMenu = function(owner, generator)
        local menu = newMenu()
        generator(owner, menu)
        T.lastMenu = menu
        return menu
    end,
}
function T.menuOf(dropdown)
    local menu = newMenu()
    dropdown._menu(dropdown, menu)
    return menu
end
function T.entry(menu, text)
    for _, e in ipairs(menu.entries) do
        if e.text == text then return e end
    end
end
-- Clicks a menu entry. A disabled entry (SetEnabled(false)) ignores the click, as in the game.
function T.choose(menu, text)
    local e = T.entry(menu, text)
    if not e then error("no menu entry " .. tostring(text)) end
    if e._disabled then return end
    e.setSelected(e.data)
end

-- The game's options window: T.settings.categories are the pages addons registered, T.settings.opened the
-- page opened last. Opening a page shows its frame, as the options window does.
T.settings = { categories = {} }
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        local c = { frame = frame, name = name, ID = name }
        function c:GetID() return self.ID end
        return c
    end,
    RegisterAddOnCategory = function(c) T.settings.categories[#T.settings.categories + 1] = c end,
    OpenToCategory = function(id)
        for _, c in ipairs(T.settings.categories) do
            if c.ID == id then
                T.settings.opened = c
                c.frame:Show()
            end
        end
    end,
}

-- Timers: they run when the test says so.
C_Timer = {
    After = function(_, fn) T.timers[#T.timers + 1] = { fn = fn } end,
    NewTimer = function(_, fn)
        local t = { fn = fn }
        function t:Cancel() self.cancelled = true end
        T.timers[#T.timers + 1] = t
        return t
    end,
}
function T.runTimers(rounds)
    for _ = 1, rounds or 1 do
        local due = T.timers
        T.timers = {}
        for _, t in ipairs(due) do
            if not t.cancelled then t.fn() end
        end
    end
end

function T.type(box, text)
    box:SetFocus()
    box:SetText(text)
    local s = box._scripts.OnTextChanged
    if s then s(box, true) end
end

-- Presses a key in the focused edit box: "ENTER", "ESCAPE" or "TAB".
function T.press(key)
    local box = T.focus
    assert(box, "no edit box has the focus")
    local script = ({ ENTER = "OnEnterPressed", ESCAPE = "OnEscapePressed", TAB = "OnTabPressed" })[key]
    local s = box._scripts[script]
    if s then s(box) end
end

function T.fire(event, ...)
    for _, f in ipairs(T.frames) do
        if f._events[event] and f._scripts.OnEvent then
            f._scripts.OnEvent(f, event, ...)
        end
    end
end

-- The pretend character and game.
function UnitName() return "Iva" end
function GetRealmName() return "" end
function UnitClass() return T.class:sub(1, 1) .. T.class:sub(2):lower(), T.class, 1 end
function UnitLevel() return T.level end
function UnitFactionGroup() return T.faction, T.faction end
function GetMaxPlayerLevel() return 60 end
function GetInventoryItemLink(_, slotID) return T.inventory[slotID] end
-- Bags: T.bags[bag][slot] = link. Every bag the test fills has 16 slots.
T.bags = {}
NUM_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function(bag) return T.bags[bag] and 16 or 0 end,
    GetContainerItemLink = function(bag, slot) return T.bags[bag] and T.bags[bag][slot] end,
}
-- Modified clicks: T.modifier is the action held ("CHATLINK" for Shift, "DRESSUP" for Ctrl); links handled
-- by the game's click handler go to T.handled.
T.handled = {}
function IsModifiedClick(action) return T.modifier ~= nil and T.modifier == action end
function HandleModifiedItemClick(link) T.handled[#T.handled + 1] = link return true end
-- Items the game has loaded: T.loaded[itemID] = true. Until then C_Item.GetItemInfo returns nothing.
T.loaded = {}
function GetCursorPosition() return 0, 0 end
function IsShiftKeyDown() return T.shift == true end
-- The pretend game is on the build the sample database was made for (the newest tables in Source/).
function GetBuildInfo()
    local version, number = (ItemPlannerData and ItemPlannerData.build or "1.60.1.71309"):match("^(.*)%.(%d+)$")
    return version, number, "Dec 1 2026", 16001
end
function debugprofilestop() return os.clock() * 1000 end
local memoryKB = 3072
function UpdateAddOnMemoryUsage() end
function GetAddOnMemoryUsage() local kb = memoryKB memoryKB = 2048 return kb end
C_AddOns = { LoadAddOn = function() return ItemPlannerData ~= nil, ItemPlannerData and nil or "MISSING" end }
C_Item = {
    GetItemIconByID = function(id) return 1000 + id end,
    GetItemStats = function(link) return T.gameStats[link] end,
    -- Only the equip location is used: T.equipLoc[link].
    GetItemInfoInstant = function(link) return nil, nil, nil, T.equipLoc[link] end,
    RequestLoadItemDataByID = function(id) T.requested = id end,
    GetItemInfo = function(item)
        local id = tonumber(tostring(item):match("item:(%d+)") or item)
        if T.loaded[id] then
            return "Item " .. id, "|cff1eff00|H" .. item .. "|h[Item " .. id .. "]|h|r"
        end
    end,
}
SlashCmdList = {}

return T
