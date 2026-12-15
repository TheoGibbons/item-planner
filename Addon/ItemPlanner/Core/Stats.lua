-- An item's stats, with a random suffix worked out from the stat budget:
--   value = round half up (share x budget / 10000)
--   budget = RandPropPoints[item level][quality column][slot index]
-- No game calls, so it can be tested outside the game.

local _, ns = ...
local F = ns.F

local Stats = {}
ns.Stats = Stats

function Stats.RoundHalfUp(x)
    return math.floor(x + 0.5)
end

-- 1 Good (uncommon and below), 2 Superior (rare), 3 Epic (epic and above).
function Stats.QualityColumn(quality)
    if quality >= 4 then
        return 3
    elseif quality == 3 then
        return 2
    end
    return 1
end

function Stats.Budget(data, itemLevel, quality, invType)
    local row = data.budgets[itemLevel]
    local index = ns.BUDGET_INDEX[invType]
    if not row or not index then
        return nil
    end
    local column = row[Stats.QualityColumn(quality)]
    return column and column[index + 1]
end

-- The bonus IDs an item can roll, or nil for a plain item.
function Stats.Pool(data, item)
    local pool = item[F.POOL]
    if pool and pool ~= 0 then
        return data.pools[pool]
    end
    return nil
end

-- What one suffix adds to an item, or nil when the bonus or the budget is unknown.
function Stats.SuffixStats(data, item, bonusID)
    local bonus = data.bonuses[bonusID]
    if not bonus then
        return nil
    end
    local budget = Stats.Budget(data, item[F.ITEMLEVEL], item[F.QUALITY], item[F.INVTYPE])
    if not budget then
        return nil
    end
    local out = {}
    for stat, share in pairs(bonus[2]) do
        out[stat] = Stats.RoundHalfUp(share * budget / 10000)
    end
    return out
end

-- "Damage and healing +7" (sp) next to healing or spell damage is shown by the game folded into both:
-- Runed Ring (+7) of Healing (+26 healing, +9 damage) reads "healing +33 and damage +16". Same item, game's form.
function Stats.FoldSpellPower(stats)
    local sp = stats.sp
    if sp and sp ~= 0 and (stats.heal or stats.spelldmg) then
        stats.heal = (stats.heal or 0) + sp
        stats.spelldmg = (stats.spelldmg or 0) + sp
        stats.sp = nil
    end
    return stats
end

-- The stat keys Stats.AddWeaponKinds adds: copies of dps and speed, left out wherever stats are listed or added up.
Stats.WEAPON_KIND_KEYS = {}
for _, kinds in pairs(ns.WEAPON_KINDS) do
    for _, keys in ipairs(kinds) do
        Stats.WEAPON_KIND_KEYS[keys[1]], Stats.WEAPON_KIND_KEYS[keys[2]] = true, true
    end
end

-- A weapon's damage per second and speed again under each kind of weapon it is (dps_twohand, speed_melee and
-- so on), so a weight for one kind adds to the weight for every weapon, as Pawn's do. Changes stats, returns it.
function Stats.AddWeaponKinds(stats, invType)
    local kinds = ns.WEAPON_KINDS[invType]
    if kinds then
        local dps, speed = stats.dps, stats.speed
        for _, keys in ipairs(kinds) do
            stats[keys[1]], stats[keys[2]] = dps, speed
        end
    end
    return stats
end

-- All stats of an item, plus a suffix when bonusID is given, and its weapon kinds. Always a new table.
function Stats.ForItem(data, item, bonusID)
    local out = {}
    for stat, value in pairs(item[F.STATS]) do
        out[stat] = value
    end
    if bonusID then
        local extra = Stats.SuffixStats(data, item, bonusID)
        if extra then
            for stat, value in pairs(extra) do
                out[stat] = (out[stat] or 0) + value
            end
        end
    end
    return Stats.AddWeaponKinds(Stats.FoldSpellPower(out), item[F.INVTYPE])
end

-- The part of a database stat that the game's own stat list (C_Item.GetItemStats) reports. A shield's own
-- block ("40 Block" under its armor) counts as block value here, but the game's list has only the block
-- value an item adds on top. The database keeps the shield's own part in shieldblock, which is no stat to
-- weigh, so that the rest can be compared with the game's number.
function Stats.GameValue(stats, stat)
    local value = stats[stat] or 0
    if stat == "blockvalue" then
        value = value - (stats.shieldblock or 0)
    end
    return value
end

-- "Wrangler's Wristbands of the Monkey"
function Stats.Name(data, item, bonusID)
    local bonus = bonusID and data.bonuses[bonusID]
    if bonus and bonus[1] and bonus[1] ~= "" then
        return item[F.NAME] .. " " .. bonus[1]
    end
    return item[F.NAME]
end

-- item:15331 or item:15331::::::::::::1:12721
function Stats.Link(itemID, bonusID)
    if bonusID then
        return ("item:%d::::::::::::1:%d"):format(itemID, bonusID)
    end
    return "item:" .. itemID
end
