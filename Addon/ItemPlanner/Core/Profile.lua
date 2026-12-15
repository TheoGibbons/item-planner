-- The current character's search settings, and a gear list's.
--
-- The main window searches with the character's own settings. A gear list (Core/Lists.lua) keeps its own
-- class, level, faction and weights, changed in the gear list window; the two never change each other.
-- So the functions that read or change class, level, faction or weights take an optional list id: with
-- one they work on that list, without one on the character's own settings. The other settings (sources,
-- raids, requirements, ignored items) are always the character's own.
--
-- Saved per character in ItemPlannerDB.chars[<name>].search. A setting left nil follows the character,
-- so the level keeps up as the character levels unless the player picked a level (a list stores its
-- class, level and faction as they are):
--   class     class token, nil = the character's class
--   level     nil = the character's level
--   faction   ns.FACTION value, nil = the character's faction. "Either faction" was taken out on
--             2026-12-10; a saved BOTH is read as the character's faction (on a list: as the faction of
--             the first character to open it)
--   preset    the preset the weights come from: a built-in key ("druid_bear") or the name of one of the
--             player's own presets (ItemPlannerDB.presets). nil = the class's built-in preset;
--             false = an own preset that has since been deleted
--   weights   the weights when they differ from the preset's (edited and not saved), else nil
--   kinds     bit mask of ns.KIND to show, nil = all kinds
--   showUnknown, showIgnored   booleans
--   hideReq   bit mask of ns.FLAG.REQ_* to leave out
--   hideRaids bit mask of ns.FLAG.RAID_* to leave out
-- ItemPlannerDB.chars[<name>].ignored = { [itemID] = true }            every suffix of the item
-- ItemPlannerDB.chars[<name>].have = { ["itemID:bonusID"] = true }      "I have this", one suffix (0 for none)
-- ItemPlannerDB.chars[<name>].list = list id                             the list the gear list window shows

local _, ns = ...

local Profile = {}
ns.Profile = Profile

local DEFAULT_MAX_LEVEL = 60

-- "Name", or "Name-Realm" where the game has realms (Forever has none).
function Profile.CharKey()
    local name = UnitName("player") or "?"
    local realm = GetRealmName and GetRealmName() or ""
    if realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

-- The character as the game sees it now.
function Profile.Player()
    local _, class = UnitClass("player")
    local faction = UnitFactionGroup("player")
    return {
        class = class,
        level = UnitLevel("player"),
        faction = (faction == "Alliance" and ns.FACTION.ALLIANCE) or (faction == "Horde" and ns.FACTION.HORDE) or nil,
    }
end

-- The character's faction; Alliance when the game gives none.
function Profile.OwnFaction()
    return Profile.Player().faction or ns.FACTION.ALLIANCE
end

function Profile.MaxLevel()
    local max = GetMaxPlayerLevel and GetMaxPlayerLevel()
    return (type(max) == "number" and max > 0) and max or DEFAULT_MAX_LEVEL
end

-- This character's saved table, made on first use.
function Profile.Get()
    local chars = ns.db.chars
    local key = Profile.CharKey()
    local c = chars[key]
    if not c then
        c = {}
        chars[key] = c
    end
    c.search = c.search or {}
    c.ignored = c.ignored or {}
    c.have = c.have or {}
    return c
end

-- Where class, level, faction, preset and weights are read and written: the gear list listID, or with none
-- (or one that no longer exists) this character's own search settings. The second value is true for a list.
function Profile.Settings(listID)
    local list = listID and ns.Lists.Get(listID)
    if list then
        if list.faction ~= ns.FACTION.ALLIANCE and list.faction ~= ns.FACTION.HORDE then
            list.faction = Profile.OwnFaction()
        end
        return list, true
    end
    local search = Profile.Get().search
    if search.faction == ns.FACTION.BOTH then
        search.faction = nil
    end
    return search, false
end

-- A preset's weights, built-in or the player's own; nil when there is none by that name.
function Profile.PresetWeights(key)
    if type(key) ~= "string" then
        return nil
    end
    return ns.Weights.PRESETS[key] or ns.db.presets[key]
end

-- A preset's name. With the class it is shown beside, a built-in preset of that class goes by its spec
-- alone ("Feral Cat"); otherwise by class and spec ("Druid: Feral Cat"). An own preset goes by its name.
function Profile.PresetLabel(key, class)
    return ns.Weights.Label(key, class) or key
end

-- The player's own preset names, sorted.
function Profile.OwnPresets()
    local names = {}
    for name in pairs(ns.db.presets) do
        names[#names + 1] = name
    end
    table.sort(names, function(a, b)
        return a:lower() < b:lower()
    end)
    return names
end

-- The weights that settings (a character's search settings or a gear list) rank with for a class: the
-- preset in effect (nil after an own preset was deleted), the preset's weights, and the weights in use.
function Profile.WeightsOf(s, class)
    local classWeights, classPreset = ns.Weights.ForClass(class)
    local preset, presetWeights
    if s.preset == nil then
        preset, presetWeights = classPreset, classWeights
    else
        presetWeights = Profile.PresetWeights(s.preset)
        preset = presetWeights and s.preset or nil
    end
    local weights = s.weights or presetWeights
    if not weights then
        -- A deleted preset with nothing kept: back to the class's preset.
        preset, presetWeights, weights = classPreset, classWeights, classWeights
    end
    return preset, presetWeights, weights
end

-- The search settings with the character's values filled in, ready for ns.Search: the character's own, or
-- with listID that list's class, level, faction and weights (and the character's source filters).
-- Also: preset (the preset in effect, or nil after its own preset was deleted), presetWeights, changed
-- (the weights differ from the preset's), weightsLabel (for the menus, beside the class) and weightsName (the
-- same where no class is shown, or nil with no preset), list and listName (the list's id and name, or nil).
function Profile.Query(listID)
    local c = Profile.Get()
    local search = c.search
    local s, isList = Profile.Settings(listID)
    local me = Profile.Player()
    local class = s.class or me.class
    local preset, presetWeights, weights = Profile.WeightsOf(s, class)
    local changed = s.weights ~= nil
    local label, name
    if not changed then
        label, name = Profile.PresetLabel(preset, class), Profile.PresetLabel(preset)
    elseif preset then
        label, name = Profile.PresetLabel(preset, class) .. ", changed", Profile.PresetLabel(preset) .. ", changed"
    else
        label = "Unsaved weights"
    end
    local faction = s.faction or me.faction
    return {
        class = class,
        level = s.level or me.level,
        faction = faction,
        factionChoice = faction,
        preset = preset,
        presetWeights = presetWeights,
        weights = weights,
        changed = changed,
        weightsLabel = label,
        weightsName = name,
        kinds = search.kinds,
        showUnknown = search.showUnknown or false,
        showIgnored = (not isList and search.showIgnored) or false,
        hideReq = search.hideReq or 0,
        hideRaids = search.hideRaids or 0,
        ignored = c.ignored,
        list = isList and listID or nil,
        listName = isList and s.name or nil,
    }
end

-- True when class, faction and level are the character's own (what the portrait button would set).
function Profile.IsCharacter(listID)
    local s, isList = Profile.Settings(listID)
    if isList then
        local me = Profile.Player()
        return s.class == me.class and s.level == me.level and s.faction == me.faction
    end
    return s.class == nil and s.level == nil and s.faction == nil
end

-- Uses a preset's weights as they are, dropping any unsaved changes. The class's own built-in preset is
-- stored as nil, so it follows the class.
function Profile.ChoosePreset(key, listID)
    local s = Profile.Settings(listID)
    local _, classPreset = ns.Weights.ForClass(s.class or Profile.Player().class)
    s.preset = (key ~= classPreset) and key or nil
    s.weights = nil
end

-- Changes one weight. Weights that end up the same as the preset's are not kept separately.
function Profile.SetWeight(stat, value, listID)
    local s = Profile.Settings(listID)
    local q = Profile.Query(listID)
    local w = ns.Weights.Copy(q.weights)
    w[stat] = value
    ns.Weights.Normalize(w)
    if q.presetWeights and ns.Weights.Equal(w, q.presetWeights) then
        s.weights = nil
    else
        s.weights = w
        -- Keep the name of the preset the changes started from, even if the class changes later.
        if s.preset == nil then
            s.preset = q.preset
        end
    end
end

-- Uses weights that come from no preset (a Pawn string), as unsaved weights.
function Profile.UseWeights(weights, listID)
    local s = Profile.Settings(listID)
    s.weights = ns.Weights.Normalize(ns.Weights.Copy(weights))
    s.preset = false
end

-- Drops unsaved changes to the weights.
function Profile.UndoWeights(listID)
    Profile.Settings(listID).weights = nil
end

local MAX_NAME = 40

local function checkName(name)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then
        return nil, "Type a name for the preset first."
    elseif #name > MAX_NAME then
        return nil, ("Keep the name under %d letters."):format(MAX_NAME)
    elseif ns.Weights.IsBuiltInName(name) then
        return nil, "A preset with that name is built in. Pick another name."
    end
    return name
end

-- Every character's search settings and every gear list, for renaming or deleting a preset they use.
local function eachSearch()
    local list = {}
    for _, c in pairs(ns.db.chars) do
        if type(c.search) == "table" then
            list[#list + 1] = c.search
        end
    end
    for _, gearList in pairs(ns.db.lists) do
        list[#list + 1] = gearList
    end
    return ipairs(list)
end

-- Saves the weights in use as one of the player's own presets. Saving under the name of the preset in use
-- updates it; another existing name is refused, so nothing is overwritten by accident.
-- Returns true and a message, or false and why not.
function Profile.SavePreset(name, listID)
    local clean, problem = checkName(name)
    if not clean then
        return false, problem
    end
    local s = Profile.Settings(listID)
    local q = Profile.Query(listID)
    if ns.db.presets[clean] and clean ~= q.preset then
        return false, ("There is already a preset called %s. Pick another name."):format(clean)
    end
    ns.db.presets[clean] = ns.Weights.Normalize(ns.Weights.Copy(q.weights))
    s.preset, s.weights = clean, nil
    return true, ("Saved %s."):format(clean)
end

-- Renames the own preset in use; every character using it follows.
function Profile.RenamePreset(name, listID)
    local q = Profile.Query(listID)
    local old = q.preset
    if not (old and ns.db.presets[old]) then
        return false, "Only your own presets can be renamed."
    end
    local clean, problem = checkName(name)
    if not clean then
        return false, problem
    elseif clean == old then
        return false, "That is already its name."
    elseif ns.db.presets[clean] then
        return false, ("There is already a preset called %s."):format(clean)
    end
    ns.db.presets[clean], ns.db.presets[old] = ns.db.presets[old], nil
    for _, s in eachSearch() do
        if s.preset == old then
            s.preset = clean
        end
    end
    return true, ("Renamed %s to %s."):format(old, clean)
end

-- Deletes the own preset in use. Characters using it keep its weights, as unsaved weights, so no ranking
-- changes under them.
function Profile.DeletePreset(listID)
    local q = Profile.Query(listID)
    local name = q.preset
    local weights = name and ns.db.presets[name]
    if not weights then
        return false, "Only your own presets can be deleted."
    end
    for _, s in eachSearch() do
        if s.preset == name then
            s.weights = s.weights or ns.Weights.Copy(weights)
            s.preset = false
        end
    end
    ns.db.presets[name] = nil
    return true, ("Deleted %s. Its weights stay in use until you pick a preset."):format(name)
end

-- Changes one setting, of the list listID when given (class, level and faction only) or the character's.
-- A value equal to the character's own goes back to nil, so it follows the character again; a gear list
-- keeps the value itself.
function Profile.Set(key, value, listID)
    local me = Profile.Player()
    local settings, isList = Profile.Settings(listID)
    if isList and (key == "class" or key == "level" or key == "faction") then
        if value == nil then
            value = me[key]
        end
        if key == "level" then
            value = math.max(1, math.min(Profile.MaxLevel(), math.floor(value)))
        end
        settings[key] = value
        return
    end
    local s = Profile.Get().search
    if (key == "class" or key == "level" or key == "faction") and value == me[key] then
        value = nil
    end
    if key == "level" and value then
        value = math.max(1, math.min(Profile.MaxLevel(), math.floor(value)))
        if value == me.level then
            value = nil
        end
    end
    if key == "kinds" and value then
        local all = 0
        for _, bitValue in pairs(ns.KIND) do
            all = all + bitValue
        end
        if value == all then
            value = nil
        end
    end
    s[key] = value
end

-- Back to the character's own class, level and faction (on the list listID, when given). Weights and source
-- filters stay.
function Profile.ResetToCharacter(listID)
    local s, isList = Profile.Settings(listID)
    if isList then
        local me = Profile.Player()
        s.class, s.level, s.faction = me.class, me.level, me.faction
    else
        s.class, s.level, s.faction = nil, nil, nil
    end
end

function Profile.IsIgnored(id)
    return Profile.Get().ignored[id] == true
end

function Profile.SetIgnored(id, on)
    Profile.Get().ignored[id] = on and true or nil
end

-- "I have this": kept per character, for the item with this suffix (plan, section 3: the default).
function Profile.HasMark(id, bonus)
    return Profile.Get().have[ns.Owned.Key(id, bonus)] == true
end

function Profile.SetHave(id, bonus, on)
    Profile.Get().have[ns.Owned.Key(id, bonus)] = on and true or nil
end

-- How many "I have this" marks and ignored items this character has.
function Profile.MarkCounts()
    local c = Profile.Get()
    local have, ignored = 0, 0
    for _ in pairs(c.have) do
        have = have + 1
    end
    for _ in pairs(c.ignored) do
        ignored = ignored + 1
    end
    return have, ignored
end

-- Clears this character's "I have this" marks (kind "have") or ignored items ("ignored"). Returns how many
-- there were.
function Profile.ClearMarks(kind)
    local marks = Profile.Get()[kind]
    local n = 0
    for key in pairs(marks) do
        marks[key] = nil
        n = n + 1
    end
    return n
end
