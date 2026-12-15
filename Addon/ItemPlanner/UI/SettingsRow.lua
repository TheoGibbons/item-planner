-- The row of search settings both windows have: faction (a crest), class, level, and the stat weights with a
-- button that opens the weights window. The main window's row is the character's own search; the gear list
-- window's is the shown list's, and the two never change each other (the user, 2026-12-10: "They can be
-- separate"). A row reads and writes through Profile with its target: nil for the character, or a list id.

local _, ns = ...
local UI, Profile = ns.UI, ns.Profile

local Row = {}
UI.SettingsRow = Row

Row.FACTIONS = { { ns.FACTION.ALLIANCE, "Alliance" }, { ns.FACTION.HORDE, "Horde" } }
Row.FACTION_NAMES = { [ns.FACTION.ALLIANCE] = "Alliance", [ns.FACTION.HORDE] = "Horde" }

-- The crests: the map's, where this client has them (OPie uses them on Classic clients), else the faction
-- achievement icons (achievement_pvp_a_a and achievement_pvp_h_h; ForeverAuras lists both for this client).
local CREST_ATLAS = { [ns.FACTION.ALLIANCE] = "poi-alliance", [ns.FACTION.HORDE] = "poi-horde" }
local CREST_ICON = { [ns.FACTION.ALLIANCE] = 236593, [ns.FACTION.HORDE] = 236629 }

-- A faction's crest as text for a font string, size pixels high.
function Row.Crest(faction, size)
    size = size or 16
    local atlas = CREST_ATLAS[faction]
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if info and (info.height or 0) > 0 then
        return ("|A:%s:%d:%d|a"):format(atlas, size, math.floor(size * info.width / info.height + 0.5))
    end
    local icon = CREST_ICON[faction]
    return icon and ("|T%d:%d:%d|t"):format(icon, size, size) or "?"
end

-- After a target's settings changed: the windows showing them search or draw again. how: "soon" to wait for
-- a pause (a level being clicked through), "preset" when the preset changed (the weights window lays out its
-- rows again).
function Row.Changed(target, how)
    if target == nil then
        if how == "soon" then
            UI.Main.RefreshSoon()
        else
            UI.Main.Refresh()
        end
    elseif UI.List and UI.List.Refresh then
        UI.List.Refresh()
    end
    if UI.Weights and UI.Weights.Refresh then
        UI.Weights.Refresh(how == "preset")
    end
end

-- The weights menu for the target getTarget gives when the menu opens: a line for weights that have been
-- changed and not saved, the presets of the target's class, the other classes' presets in a menu of their
-- own, and the player's own presets. Another class's preset that is in use is listed with the class's, not
-- in the other menu: the dropdown then shows it when closed however the game reads nested menus.
function Row.PresetMenu(getTarget)
    return function(_, root)
        local target = getTarget()
        local q = Profile.Query(target)
        local W = ns.Weights
        local function radio(menu, key, text)
            menu:CreateRadio(text, function()
                return not q.changed and q.preset == key
            end, function()
                Profile.ChoosePreset(key, target)
                Row.Changed(target, "preset")
            end, key)
        end
        if q.changed then
            root:CreateRadio(q.weightsLabel, function()
                return true
            end, function() end, "changed")
        end
        for _, key in ipairs(W.BY_CLASS[q.class] or {}) do
            radio(root, key, W.SHORT[key])
        end
        local inUse = not q.changed and W.CLASS[q.preset] and W.CLASS[q.preset] ~= q.class and q.preset
        if inUse then
            radio(root, inUse, W.LABELS[inUse])
        end
        local others = root:CreateButton("Other classes")
        for _, key in ipairs(W.ORDER) do
            if W.CLASS[key] ~= q.class and key ~= inUse then
                radio(others, key, W.LABELS[key])
            end
        end
        local own = Profile.OwnPresets()
        if #own > 0 then
            root:CreateDivider()
            root:CreateTitle("Your presets")
            for _, name in ipairs(own) do
                radio(root, name, name)
            end
        end
    end
end

-- Makes a row's controls on parent, each to the right of the one before. The caller places row.faction, the
-- first. getTarget gives nil (the character) or a list id. options: weightsWidth, and the tooltips
-- weightsTip and editTip.
function Row.Create(parent, getTarget, options)
    options = options or {}
    local row = {}

    local function set(key, value, how)
        local target = getTarget()
        Profile.Set(key, value, target)
        Row.Changed(target, how)
    end

    -- Faction: the menu says "Alliance" and "Horde" beside their crests; closed, the crest alone.
    local faction = UI.Dropdown(parent, 54, function(_, root)
        local q = Profile.Query(getTarget())
        for _, f in ipairs(Row.FACTIONS) do
            root:CreateRadio(Row.Crest(f[1]) .. " " .. f[2], function()
                return q.factionChoice == f[1]
            end, function()
                set("faction", f[1])
            end, f[1])
        end
    end)
    if faction.SetSelectionTranslator then
        faction:SetSelectionTranslator(function()
            return Row.Crest(Profile.Query(getTarget()).factionChoice)
        end)
    end
    UI.Explain(faction, function()
        return Row.FACTION_NAMES[Profile.Query(getTarget()).factionChoice] or "Faction"
    end, true)

    local class = UI.Dropdown(parent, 100, function(_, root)
        local q = Profile.Query(getTarget())
        for _, token in ipairs(ns.CLASS_ORDER) do
            root:CreateRadio(ns.CLASS_NAMES[token], function()
                return q.class == token
            end, function()
                set("class", token)
            end, token)
        end
    end)
    class:SetPoint("LEFT", faction, "RIGHT", 6, 0)

    -- Level: minus, a box, plus. No label: the tooltip says what it is.
    local levelBox
    local function setLevel(value)
        if not value then
            return
        end
        local target = getTarget()
        Profile.Set("level", value, target)
        levelBox:SetText(tostring(Profile.Query(target).level))
        Row.Changed(target, "soon")
    end
    local minus = UI.Button(parent, "-", 22, function()
        setLevel(Profile.Query(getTarget()).level - 1)
    end)
    minus:SetPoint("LEFT", class, "RIGHT", 8, 0)
    levelBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    levelBox:SetSize(28, 20)
    levelBox:SetPoint("LEFT", minus, "RIGHT", 8, 0)
    levelBox:SetAutoFocus(false)
    levelBox:SetNumeric(true)
    levelBox:SetMaxLetters(2)
    levelBox:SetJustifyH("CENTER")
    local plus = UI.Button(parent, "+", 22, function()
        setLevel(Profile.Query(getTarget()).level + 1)
    end)
    plus:SetPoint("LEFT", levelBox, "RIGHT", 4, 0)
    levelBox:SetScript("OnEnterPressed", function(self)
        setLevel(tonumber(self:GetText()))
        self:ClearFocus()
    end)
    levelBox:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(Profile.Query(getTarget()).level))
        self:ClearFocus()
    end)
    levelBox:SetScript("OnEditFocusLost", function(self)
        self:SetText(tostring(Profile.Query(getTarget()).level))
    end)
    levelBox:EnableMouseWheel(true)
    levelBox:SetScript("OnMouseWheel", function(_, delta)
        setLevel(Profile.Query(getTarget()).level + (delta > 0 and 1 or -1))
    end)
    UI.Explain(levelBox, "Level. Type one, click - and +, or turn the mouse wheel over it.")

    local weights = UI.Dropdown(parent, options.weightsWidth or 96, Row.PresetMenu(getTarget))
    weights:SetPoint("LEFT", plus, "RIGHT", 10, 0)
    if options.weightsTip then
        UI.Explain(weights, options.weightsTip, true)
    end
    local editWeights = UI.IconButton(parent, UI.Media("Edit"), function()
        UI.Weights.Open(getTarget())
    end)
    editWeights:SetPoint("LEFT", weights, "RIGHT", 2, 0)
    UI.Explain(editWeights, options.editTip or "Change the stat weights.")

    row.faction, row.class, row.minus, row.levelBox, row.plus = faction, class, minus, levelBox, plus
    row.weights, row.editWeights = weights, editWeights
    row.dropdowns = { faction, class, weights }

    -- Shows the target's settings.
    function row.Refresh()
        local q = Profile.Query(getTarget())
        if not levelBox:HasFocus() then
            levelBox:SetText(tostring(q.level))
        end
        for _, d in ipairs(row.dropdowns) do
            if d.GenerateMenu then
                d:GenerateMenu()
            end
        end
        if not faction.SetSelectionTranslator and faction.OverrideText then
            faction:OverrideText(Row.Crest(q.factionChoice))
        end
    end

    -- The gear list window's row has nothing to show while no list is chosen.
    function row.SetEnabled(on)
        for _, control in ipairs({ faction, class, minus, plus, weights, editWeights }) do
            control:SetEnabled(on)
        end
        if levelBox.SetEnabled then
            levelBox:SetEnabled(on)
        end
        if not on then
            levelBox:SetText("")
        end
    end

    return row
end
