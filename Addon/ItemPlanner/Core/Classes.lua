-- Which armour and weapon types each class can use, and from what level. No game calls.
--
-- Checked on 2026-12-10 against Forever's own tables for build 1.60.1.71346 (SkillRaceClassInfo,
-- SkillLineAbility, SkillLine and SpellLevels from wago.tools, in DatabaseBuilder/Source/1.60.1.71346/): a
-- class can use a type when a SkillRaceClassInfo row for its skill line has the class, and from that row's
-- MinLevel. Two differences from Classic: rogues can use one-hand axes, and druids polearms. Polearms are
-- from level 20 for every class that has them, as in Classic too (an error in the first version of this
-- table). Shamans get two-hand axes and maces through a talent (the rows have flag 256); they are counted
-- as usable, since a plan may take that talent. Librams, idols and totems have no skill line; their rules
-- are Classic's.

local _, ns = ...
local F = ns.F

local Classes = {}
ns.Classes = Classes

local ARMOR, WEAPON = 4, 2


-- [item class][subclass] = { CLASS = minimum level }; a subclass not listed is usable by everyone.
local RULES = {
    [ARMOR] = {
        [2] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1, },  -- leather
        [3] = { WARRIOR = 1, PALADIN = 1, HUNTER = 40, SHAMAN = 40, },                      -- mail
        [4] = { WARRIOR = 40, PALADIN = 40, },                                              -- plate
        [6] = { WARRIOR = 1, PALADIN = 1, SHAMAN = 1, },                                    -- shield
        [7] = { PALADIN = 1, },                                                             -- libram
        [8] = { DRUID = 1, },                                                               -- idol
        [9] = { SHAMAN = 1, },                                                              -- totem
    },
    [WEAPON] = {
        [0] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, },             -- one-hand axe
        [1] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, SHAMAN = 1, },                        -- two-hand axe
        [2] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, },                                      -- bow
        [3] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, },                                      -- gun
        [4] = { WARRIOR = 1, PALADIN = 1, ROGUE = 1, PRIEST = 1, SHAMAN = 1, DRUID = 1, },  -- one-hand mace
        [5] = { WARRIOR = 1, PALADIN = 1, SHAMAN = 1, DRUID = 1, },                         -- two-hand mace
        [6] = { WARRIOR = 20, PALADIN = 20, HUNTER = 20, DRUID = 20, },                     -- polearm
        [7] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, MAGE = 1, WARLOCK = 1, },  -- one-hand sword
        [8] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, },                                    -- two-hand sword
        [10] = { WARRIOR = 1, HUNTER = 1, PRIEST = 1, SHAMAN = 1, MAGE = 1, WARLOCK = 1, DRUID = 1 }, -- staff
        [13] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1, },              -- fist weapon
        [15] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, PRIEST = 1, SHAMAN = 1, MAGE = 1, WARLOCK = 1, DRUID = 1 }, -- dagger
        [16] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, },                                     -- thrown
        [18] = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, },                                     -- crossbow
        [19] = { PRIEST = 1, MAGE = 1, WARLOCK = 1, },                                      -- wand
    },
}

-- True when a character of this class and level could equip the item.
-- class is the game's class token ("WARRIOR"); an unknown token allows everything.
function Classes.CanUse(class, level, item)
    local bitValue = ns.CLASS_BITS[class]
    if not bitValue then
        return true
    end
    local mask = item[F.CLASSMASK]
    if mask and mask ~= 0 and not ns.HasBit(mask, bitValue) then
        return false
    end
    local byClass = RULES[item[F.CLASSID]]
    local rule = byClass and byClass[item[F.SUBCLASSID]]
    if not rule then
        return true
    end
    local from = rule[class]
    return from ~= nil and level >= from
end
