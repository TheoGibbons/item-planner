-- Enchants for the items on gear lists. The database's enchants table (DatabaseBuilder/src/Enchants.php) holds
-- every permanent enchant a player can put on gear: Enchanting's recipes, Engineering's tinkers and items such
-- as Arcanums. Each has its text, its stats, its sources and the lowest item level it goes on (armour kits); a
-- source says what it can enchant (item class, inventory types, subclasses), and an item can need a level or a
-- class (Zul'Gurub's head and leg enchants are one class's each). The same enchant can come from recipes for
-- different slots: Strength +15 goes on gloves, one-handers and two-handers. No game calls.
--
--   data.enchants[id] = { text, { stat = value }, flags, { { source, item class (-1 any), inventory type mask
--                         (0 any), subclass mask (0 any), item ID (0 for a recipe), skill line (0 for an item),
--                         level the item needs (0 none), classes that can use it (0 all) } }, lowest item level }
--
-- A database built before items' enchants has no level, classes or item level: they read as none.

local _, ns = ...
local F = ns.F

local Enchants = {}
ns.Enchants = Enchants

Enchants.F_EXTRA = 1 -- the enchant does something the power does not count (a proc, run speed, a percent)
Enchants.F_TEXT_DIFFERS = 2 -- its text and its spell disagree; the stats are the spell's
Enchants.SKILLS = { [333] = "Enchanting", [202] = "Engineering" }

local TEXT, STATS, FLAGS, SOURCES, ITEMLEVEL = 1, 2, 3, 4, 5

function Enchants.Get(data, id)
    return id and data and data.enchants and data.enchants[id] or nil
end

-- "Strength +9", or "Enchant 1885" for one this database does not have.
function Enchants.Text(data, id)
    local e = Enchants.Get(data, id)
    return e and e[TEXT] or ("Enchant %d"):format(id or 0)
end

function Enchants.Stats(data, id)
    local e = Enchants.Get(data, id)
    return e and e[STATS] or {}
end

function Enchants.HasExtra(data, id)
    local e = Enchants.Get(data, id)
    return e ~= nil and ns.HasBit(e[FLAGS], Enchants.F_EXTRA)
end

function Enchants.TextDiffers(data, id)
    local e = Enchants.Get(data, id)
    return e ~= nil and ns.HasBit(e[FLAGS], Enchants.F_TEXT_DIFFERS)
end

local function fits(source, item)
    local class, inv, sub = source[2], source[3], source[4]
    return (class == -1 or class == item[F.CLASSID])
        and (inv == 0 or ns.HasBit(inv, 2 ^ item[F.INVTYPE]))
        and (sub == 0 or ns.HasBit(sub, 2 ^ item[F.SUBCLASSID]))
end

-- True when a character of the class and level can use the source. A nil class or level allows any.
local function usable(source, class, level)
    if level and (source[7] or 0) > level then
        return false
    end
    local mask, bitValue = source[8] or 0, class and ns.CLASS_BITS[class]
    return mask == 0 or not bitValue or ns.HasBit(mask, bitValue)
end

local function itemLevelTooLow(e, item)
    return (item[F.ITEMLEVEL] or 0) < (e[ITEMLEVEL] or 0)
end

-- The first source of an enchant that can go on the item, for a character of the class and level when they are
-- given, or nil when none can.
function Enchants.SourceFor(data, id, item, class, level)
    local e = Enchants.Get(data, id)
    if not e or not item or itemLevelTooLow(e, item) then
        return nil
    end
    for _, source in ipairs(e[SOURCES]) do
        if fits(source, item) and usable(source, class, level) then
            return source
        end
    end
    return nil
end

-- Why the enchant cannot go on the item for a character of the class and level ("not in this database",
-- "cannot go on this item", "needs an item of item level 25 or higher", "needs level 60", "not for a Mage"), or nil
-- when it can. With no item, only whether the database has it.
function Enchants.Problem(data, id, item, class, level)
    local e = Enchants.Get(data, id)
    if not e then
        return "not in this database"
    elseif not item then
        return nil
    elseif itemLevelTooLow(e, item) then
        return ("needs an item of item level %d or higher"):format(e[ITEMLEVEL])
    end
    local fitsAny, lowest = false, nil
    for _, source in ipairs(e[SOURCES]) do
        if fits(source, item) then
            fitsAny = true
            if usable(source, class, level) then
                return nil
            elseif usable(source, class, nil) then
                lowest = math.min(lowest or math.huge, source[7] or 0)
            end
        end
    end
    if not fitsAny then
        return "cannot go on this item"
    elseif lowest then
        return ("needs level %d"):format(lowest)
    end
    return ("not for a %s"):format(ns.CLASS_NAMES[class] or tostring(class))
end

-- "Enchanting: Enchant Bracer - Superior Strength", "Engineering: Tinker: Teleport" or "Item: Lesser Arcanum of
-- Voracity".
function Enchants.SourceText(source)
    if not source then
        return ""
    end
    if source[5] and source[5] ~= 0 then
        return "Item: " .. source[1]
    end
    return (Enchants.SKILLS[source[6]] or "Recipe") .. ": " .. source[1]
end

-- Every enchant that can go on the item, for a character of the class and level when they are given, strongest
-- first under the weights (by text when equal): { { id, text, power, source, extra, differs }, ... }
function Enchants.For(data, item, weights, class, level)
    local out = {}
    for id, e in pairs(data and data.enchants or {}) do
        local source = Enchants.SourceFor(data, id, item, class, level)
        if source then
            out[#out + 1] = {
                id = id, text = e[TEXT], power = ns.Score.Of(e[STATS], weights), source = source,
                extra = ns.HasBit(e[FLAGS], Enchants.F_EXTRA), differs = ns.HasBit(e[FLAGS], Enchants.F_TEXT_DIFFERS),
            }
        end
    end
    table.sort(out, function(a, b)
        if a.power ~= b.power then
            return a.power > b.power
        end
        if a.text ~= b.text then
            return a.text < b.text
        end
        return a.id < b.id
    end)
    return out
end
