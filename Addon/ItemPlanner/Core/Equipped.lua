-- What the character is wearing, scored the same way as the results so the difference is like for like.

local _, ns = ...

local Equipped = {}
ns.Equipped = Equipped

-- Item ID and bonus IDs from "item:15331::::::::::::1:12721" or a full chat link. No game calls.
-- Link fields after "item:": itemID, enchant, gem 1 to 4, suffix, unique, link level, spec, modifiers,
-- context, then the number of bonus IDs followed by the bonus IDs.
function Equipped.ParseLink(link)
    if type(link) ~= "string" then
        return nil
    end
    local body = link:match("|Hitem:([^|]+)|h") or link:match("^item:([%-%d:]+)$")
    if not body then
        return nil
    end
    local fields = {}
    for field in (body .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = field
    end
    local id = tonumber(fields[1])
    local bonuses = {}
    for i = 1, tonumber(fields[13]) or 0 do
        local b = tonumber(fields[13 + i])
        if b then
            bonuses[#bonuses + 1] = b
        end
    end
    return id, bonuses
end

-- The suffix of an item link: the first of its bonus IDs that is in the item's own pool.
function Equipped.SuffixOf(data, item, bonuses)
    local pool = ns.Stats.Pool(data, item)
    if not pool then
        return nil
    end
    for _, b in ipairs(bonuses) do
        for _, p in ipairs(pool) do
            if p == b then
                return b
            end
        end
    end
    return nil
end

-- Stats of an item link: from the database when it has the item, otherwise from the game.
-- Returns stats, item ID, bonus ID (the database's suffix, or nil).
function Equipped.StatsOfLink(data, link)
    local id, bonuses = Equipped.ParseLink(link)
    if not id then
        return nil
    end
    local item = data.items[id]
    if item then
        local bonus = Equipped.SuffixOf(data, item, bonuses)
        return ns.Stats.ForItem(data, item, bonus), id, bonus
    end
    local out = {}
    local ok, game = pcall(C_Item.GetItemStats, link)
    if ok and type(game) == "table" then
        local keys = data.gameStatKeys or {}
        for key, value in pairs(game) do
            local stat = keys[key]
            -- A resistance is reported under two names with the same value; keep it once.
            if stat and type(value) == "number" then
                out[stat] = math.max(out[stat] or 0, value)
            end
        end
    end
    -- The weapon kinds need the item's equip location (the fourth answer).
    local known, _, _, _, equipLoc = pcall(C_Item.GetItemInfoInstant, link)
    local invType = known and ns.EQUIP_LOC_INVTYPE[equipLoc]
    return ns.Stats.AddWeaponKinds(ns.Stats.FoldSpellPower(out), invType), id, nil
end

-- What a result group is compared with: { link, power, id, bonus, slotID }, the weaker of two for rings and
-- trinkets. An empty slot gives power 0 and no link.
function Equipped.ForSlot(data, slot, weights)
    local best
    for _, slotID in ipairs(ns.SLOT_INVENTORY[slot] or {}) do
        local link = GetInventoryItemLink("player", slotID)
        local entry = { slotID = slotID, power = 0 }
        if link then
            local stats, id, bonus = Equipped.StatsOfLink(data, link)
            entry.link, entry.id, entry.bonus = link, id, bonus
            entry.power = stats and ns.Score.Of(stats, weights) or 0
        end
        if not best or entry.power < best.power then
            best = entry
        end
    end
    return best
end
