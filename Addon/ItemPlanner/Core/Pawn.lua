-- Pawn's scale strings, read and written: ( Pawn: v1: "Name": Strength=1, Agility=0.5, CritRating=14 )
-- Written from the format alone (stat names and the string's shape); none of Pawn's code is used.
--
-- Units. ItemPlanner's weights are per point of the stat the game's item data gives: per rating point for crit,
-- hit and the other ratings. Pawn reads the tooltip instead, and Forever's tooltips give those ratings as a
-- percent ("Improves your chance to get a critical strike by 1.0%"), so Pawn's weights for them are per
-- percent. Rating points per percent, measured from the harvested tooltips (build 1.60.1.71346, characters at
-- levels 19 and 21; the same at every item level): crit 14 (779 items), hit 10 (405), dodge 12 (104),
-- parry 15 (32), block 5 (26), haste 10 (18), expertise 10 (40). Defense shows as points ("Increased Defense
-- +7"), the same as the data.
--
-- Pawn counts "+X All Resistances" as X of each of the five resistances, all armor as Armor, and on Forever
-- takes the larger of its hit and spell hit weights (crit and haste the same). Reading a string does the same.
-- No game calls.

local _, ns = ...
local Weights = ns.Weights

local Pawn = {}
ns.Pawn = Pawn

Pawn.VERSION = 1
Pawn.NOT_PAWN = "That is not a Pawn string. One looks like ( Pawn: v1: \"Name\": Strength=1, Agility=0.5 )."

-- ItemPlanner stat => Pawn stat.
Pawn.NAMES = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Ap", rap = "Rap", feral_ap = "FeralAp", crit = "CritRating", hit = "HitRating", haste = "HasteRating",
    expertise = "ExpertiseRating",
    spelldmg = "SpellDamage", heal = "Healing", sd_arcane = "ArcaneSpellDamage", sd_fire = "FireSpellDamage",
    sd_frost = "FrostSpellDamage", sd_holy = "HolySpellDamage", sd_nature = "NatureSpellDamage",
    sd_shadow = "ShadowSpellDamage", crit_spell = "SpellCritRating", hit_spell = "SpellHitRating",
    spellpen = "SpellPenetration", mp5 = "Mp5", mana = "Mana",
    armor = "Armor", def = "DefenseRating", dodge = "DodgeRating", parry = "ParryRating", block = "BlockRating",
    blockvalue = "BlockValue", health = "Health", hp5 = "Hp5",
    res_arcane = "ArcaneResist", res_fire = "FireResist", res_frost = "FrostResist", res_nature = "NatureResist",
    res_shadow = "ShadowResist",
    dps = "Dps", speed = "Speed",
    dps_twohand = "TwoHandDps", speed_twohand = "TwoHandSpeed", dps_onehand = "OneHandDps", speed_onehand = "OneHandSpeed",
    dps_mainhand = "MainHandDps", speed_mainhand = "MainHandSpeed", dps_offhand = "OffHandDps",
    speed_offhand = "OffHandSpeed", dps_melee = "MeleeDps", speed_melee = "MeleeSpeed", dps_ranged = "RangedDps",
    speed_ranged = "RangedSpeed",
}

-- Pawn stat => ItemPlanner stat; the spellings older Pawns wrote too.
Pawn.STATS = {}
for stat, name in pairs(Pawn.NAMES) do
    Pawn.STATS[name] = stat
end
for _, kind in ipairs({ "Melee", "Ranged", "MainHand", "OffHand", "OneHand", "TwoHand" }) do
    Pawn.STATS[kind .. "DPS"] = Pawn.STATS[kind .. "Dps"]
end
-- Read only, to be merged into haste; ItemPlanner has no spell haste of its own.
Pawn.STATS.SpellHasteRating = "spell_haste"

-- Rating points per percent, for the ratings Forever's tooltips show as a percent.
Pawn.PER_PERCENT = { crit = 14, crit_spell = 14, hit = 10, hit_spell = 10, haste = 10, spell_haste = 10, expertise = 10,
    dodge = 12, parry = 15, block = 5 }

-- On Forever Pawn takes the larger of each pair for the first.
local MERGED = { { "crit", "crit_spell" }, { "hit", "hit_spell" }, { "haste", "spell_haste" } }
local FIVE_RESISTANCES = { "res_arcane", "res_fire", "res_frost", "res_nature", "res_shadow" }

-- A number the way the weights window shows it, at most three decimals.
local function rounded(v)
    return tonumber(Weights.Text(v))
end

local function cleanName(name)
    name = tostring(name or ""):gsub("[\"%c]", ""):match("^%s*(.-)%s*$")
    return name ~= "" and name or "ItemPlanner"
end

-- The weights as a Pawn string, in the weights window's order. Also returns the labels of the weights left
-- out because Pawn has no such stat, in the same order. Weights that Pawn scores the same way without them are
-- not counted as left out: All resistances when it is the five resistances added up, and Bonus armor when it
-- equals Armor.
function Pawn.Encode(name, weights)
    local parts, leftOut = {}, {}
    local five = 0
    for _, stat in ipairs(FIVE_RESISTANCES) do
        five = five + (weights[stat] or 0)
    end
    local implied = {
        res_all = rounded(weights.res_all or 0) == rounded(five),
        armor_bonus = (weights.armor_bonus or 0) == (weights.armor or 0),
    }
    for _, group in ipairs(Weights.GROUPS) do
        for _, stat in ipairs(group.stats) do
            local v = weights[stat]
            if v and v ~= 0 then
                local pawnName = Pawn.NAMES[stat]
                if pawnName then
                    local text = Weights.Text(v * (Pawn.PER_PERCENT[stat] or 1))
                    if text ~= "0" then
                        parts[#parts + 1] = pawnName .. "=" .. text
                    end
                elseif not implied[stat] then
                    leftOut[#leftOut + 1] = Weights.STAT_LABELS[stat] or stat
                end
            end
        end
    end
    return ("( Pawn: v%d: \"%s\": %s )"):format(Pawn.VERSION, cleanName(name), table.concat(parts, ", ")), leftOut
end

-- Reads a Pawn string. Returns a reading, or nil and why not:
--   { name, weights (normal, per rating point), count (Pawn stats used), notUsed (Pawn stat names, in the
--     string's order), converted (true when a rating was turned from per percent) }
-- "Class" and "Spec" are skipped; "X" (Pawn's "never this kind of item") is not used.
function Pawn.Decode(text)
    if type(text) ~= "string" then
        return nil, Pawn.NOT_PAWN
    end
    local version, name, values = text:match("^%s*%(%s*Pawn%s*:%s*v(%d+)%s*:%s*\"([^\"]+)\"%s*:%s*(.-)%s*%)%s*$")
    if not version then
        return nil, Pawn.NOT_PAWN
    end
    if tonumber(version) > Pawn.VERSION then
        return nil, ("That string is from a newer version of Pawn's format (v%s). ItemPlanner reads v%d."):format(version, Pawn.VERSION)
    end
    local weights, notUsed, count, converted = {}, {}, 0, false
    local raw = {}
    for pair in (values .. ","):gmatch("([^,]*),") do
        local stat, value = pair:match("^%s*([%w]+)%s*=%s*(%S+)%s*$")
        if stat and stat ~= "Class" and stat ~= "Spec" then
            local v = tonumber(value)
            local ours = Pawn.STATS[stat]
            if ours and v and v == v and math.abs(v) < math.huge then
                raw[ours] = v
                count = count + 1
                if Pawn.PER_PERCENT[ours] and v ~= 0 then
                    converted = true
                end
            elseif stat == "AllResist" and v then
                raw.res_all_given = v
                count = count + 1
            elseif v ~= 0 then
                notUsed[#notUsed + 1] = stat
            end
        end
    end
    for _, pair in ipairs(MERGED) do
        local a, b = raw[pair[1]], raw[pair[2]]
        if b and (not a or b > a) then
            raw[pair[1]] = b
        end
    end
    for stat, v in pairs(raw) do
        if Weights.STAT_LABELS[stat] then
            weights[stat] = rounded(v / (Pawn.PER_PERCENT[stat] or 1))
        end
    end
    -- Pawn splits "+X All Resistances" into the five, and counts bonus armor as Armor.
    local five, anyFive = 0, false
    for _, stat in ipairs(FIVE_RESISTANCES) do
        if raw[stat] then
            five, anyFive = five + raw[stat], true
        end
    end
    if anyFive then
        weights.res_all = rounded(five)
    elseif raw.res_all_given then
        weights.res_all = rounded(raw.res_all_given)
    end
    weights.armor_bonus = weights.armor
    Weights.Normalize(weights)
    if not next(weights) then
        return nil, "That Pawn string has no weights for stats ItemPlanner knows."
    end
    return {
        name = name:match("^%s*(.-)%s*$"),
        weights = weights,
        count = count,
        notUsed = notUsed,
        converted = converted,
    }
end
