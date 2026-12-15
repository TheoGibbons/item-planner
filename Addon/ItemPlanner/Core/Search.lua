-- Filters items and ranks them per slot. No game calls.
--
-- query = {
--   slot = "wrist",                 -- a key of ns.SLOTS (Search.Slot only)
--   level = 19,                     -- items available at or below this level
--   class = "WARRIOR",              -- game class token
--   faction = 1,                    -- ns.FACTION.ALLIANCE or HORDE; nil for both
--   weights = { str = 1, ... },
--   showUnknown = false,            -- include items with no known source
--   kinds = nil,                    -- bit mask of ns.KIND to keep; nil keeps all
--   hideReq = 0,                    -- bit mask of ns.FLAG.REQ_* to leave out
--   hideRaids = 0,                  -- bit mask of ns.FLAG.RAID_* to leave out
--   ignored = { [itemID] = true },  -- items the player ignores
--   showIgnored = false,            -- keep ignored items, marked, instead of leaving them out
-- }
--
-- A result is { id, item, power, bonus, stats, ignored }. bonus is the best suffix for a random-suffix
-- item (one row per item); Search.Variants lists every suffix.

local _, ns = ...
local F, FLAG = ns.F, ns.FLAG

local Search = {}
ns.Search = Search

-- Why an item is left out, or nil when it passes. Looks at the item only, not its power.
function Search.Reject(item, query)
    if item[F.AVAILABLE] > query.level then
        return "level"
    end
    local flags = item[F.FLAGS]
    if not query.showUnknown and not ns.HasBit(flags, FLAG.KNOWN) then
        return "unknown source"
    end
    if query.faction then
        local faction = item[F.FACTION]
        if faction ~= ns.FACTION.BOTH and faction ~= 0 and not ns.HasBit(faction, query.faction) then
            return "faction"
        end
    end
    if query.kinds and item[F.KINDS] ~= 0 then
        local kinds, keep, found = item[F.KINDS], query.kinds, false
        for _, k in pairs(ns.KIND) do
            if ns.HasBit(kinds, k) and ns.HasBit(keep, k) then
                found = true
                break
            end
        end
        if not found then
            return "source kind"
        end
    end
    if query.hideReq and query.hideReq ~= 0 then
        for _, name in ipairs(ns.REQ_ORDER) do
            local f = FLAG[name]
            if ns.HasBit(query.hideReq, f) and ns.HasBit(flags, f) then
                return "requirement"
            end
        end
    end
    if not ns.Classes.CanUse(query.class, query.level, item) then
        return "class"
    end
    -- An item from more than one raid goes only when every one of them is hidden. The raid flags are the
    -- highest bits, so an item below the first has none.
    if query.hideRaids and query.hideRaids ~= 0 and flags >= FLAG.RAID_MC then
        local inRaid = false
        for _, name in ipairs(ns.RAID_ORDER) do
            local f = FLAG[name]
            if ns.HasBit(flags, f) then
                if not ns.HasBit(query.hideRaids, f) then
                    return nil
                end
                inRaid = true
            end
        end
        if inRaid then
            return "raid"
        end
    end
    return nil
end

-- Sorts results in place: by power, or by item level for trinkets and relics.
function Search.Sort(results, byItemLevel)
    table.sort(results, function(a, b)
        if byItemLevel then
            local la, lb = a.item[F.ITEMLEVEL], b.item[F.ITEMLEVEL]
            if la ~= lb then
                return la > lb
            end
        end
        if a.power ~= b.power then
            return a.power > b.power
        end
        if a.id ~= b.id then
            return a.id < b.id
        end
        return (a.bonus or 0) < (b.bonus or 0)
    end)
    return results
end

-- Checks one item against the query and adds it to results, or counts why it was left out.
local function consider(data, id, item, query, results, rejected, byItemLevel)
    local why = Search.Reject(item, query)
    local isIgnored = query.ignored and query.ignored[id] or false
    if not why and isIgnored and not query.showIgnored then
        why = "ignored"
    end
    if why then
        rejected[why] = (rejected[why] or 0) + 1
        return
    end
    local power, bonus, stats = ns.Score.Best(data, item, query.weights)
    -- An item that scores nothing under these weights is no use in a ranking; trinkets and relics are
    -- listed by item level, so they stay.
    if power <= 0 and not byItemLevel then
        rejected["no useful stats"] = (rejected["no useful stats"] or 0) + 1
        return
    end
    results[#results + 1] = { id = id, item = item, power = power, bonus = bonus, stats = stats, ignored = isIgnored }
end

-- Every passing item for one slot group, best first, and a count of left-out items per reason.
function Search.Slot(data, query)
    local wanted = {}
    for _, invType in ipairs(ns.SLOTS[query.slot] or {}) do
        wanted[invType] = true
    end
    local byItemLevel = ns.BY_ITEM_LEVEL[query.slot]
    local results, rejected = {}, {}
    for id, item in pairs(data.items) do
        if wanted[item[F.INVTYPE]] then
            consider(data, id, item, query, results, rejected, byItemLevel)
        end
    end
    return Search.Sort(results, byItemLevel), rejected
end

-- True when a result's name holds text, in any case: the item's own name, or its name with the result's
-- suffix ("of the Monkey"). text must be lower case already.
function Search.NameHas(data, r, text)
    if text == nil or text == "" then
        return true
    end
    if r.item[F.NAME]:lower():find(text, 1, true) then
        return true
    end
    return ns.Stats.Name(data, r.item, r.bonus):lower():find(text, 1, true) ~= nil
end

-- Every slot group in one pass over the items: slot => results (sorted), slot => left-out counts.
function Search.All(data, query)
    local slotOf = {}
    for slot, invTypes in pairs(ns.SLOTS) do
        for _, invType in ipairs(invTypes) do
            slotOf[invType] = slot
        end
    end
    local results, rejected = {}, {}
    for _, slot in ipairs(ns.SLOT_ORDER) do
        results[slot], rejected[slot] = {}, {}
    end
    for id, item in pairs(data.items) do
        local slot = slotOf[item[F.INVTYPE]]
        if slot then
            consider(data, id, item, query, results[slot], rejected[slot], ns.BY_ITEM_LEVEL[slot])
        end
    end
    for slot, list in pairs(results) do
        Search.Sort(list, ns.BY_ITEM_LEVEL[slot])
    end
    return results, rejected
end

-- Items whose name holds text, in any case, for finding a known item to put on a list. No filters apply.
-- "Sentry Cloak of the Monkey" finds the suffix too: when no name holds the whole text, the part before
-- " of " is looked for in the names and the rest must start a suffix's name. A result has that suffix, or
-- the item's best under weights. Best matches first (the whole name, then names starting with the text,
-- then the rest by name), at most limit of them. Returns the results and how many matched in all.
function Search.ByName(data, text, weights, limit)
    local wanted = (text or ""):lower():match("^%s*(.-)%s*$")
    if #wanted < 2 then
        return {}, 0
    end
    local base, suffix = wanted:match("^(.-)%s+(of%s.+)$")
    local found = {}
    for id, item in pairs(data.items) do
        local name = item[F.NAME]:lower()
        local result
        if name:find(wanted, 1, true) then
            local power, bonus, stats = ns.Score.Best(data, item, weights)
            result = { power = power, bonus = bonus, stats = stats, rank = name == wanted and 1 or (name:sub(1, #wanted) == wanted and 2 or 3) }
        elseif base and base ~= "" and name:find(base, 1, true) then
            for _, b in ipairs(ns.Stats.Pool(data, item) or {}) do
                local def = data.bonuses[b]
                if def and def[1] and def[1]:lower():sub(1, #suffix) == suffix then
                    local stats = ns.Stats.ForItem(data, item, b)
                    local power = ns.Score.Of(stats, weights)
                    if not result or power > result.power then
                        result = { power = power, bonus = b, stats = stats, rank = name == base and 1 or (name:sub(1, #base) == base and 2 or 3) }
                    end
                end
            end
        end
        if result then
            result.id, result.item, result.name = id, item, name
            found[#found + 1] = result
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)
    local out = {}
    for i = 1, math.min(limit or #found, #found) do
        out[i] = found[i]
    end
    return out, #found
end

-- Every suffix of one item as its own result, best first. A plain item gives one result.
function Search.Variants(data, id, item, weights, ignored)
    local pool = ns.Stats.Pool(data, item)
    local out = {}
    if not pool then
        local stats = ns.Stats.ForItem(data, item)
        out[1] = { id = id, item = item, power = ns.Score.Of(stats, weights), stats = stats, ignored = ignored }
        return out
    end
    for _, bonus in ipairs(pool) do
        local stats = ns.Stats.ForItem(data, item, bonus)
        out[#out + 1] = { id = id, item = item, power = ns.Score.Of(stats, weights), bonus = bonus, stats = stats, ignored = ignored }
    end
    return Search.Sort(out, false)
end
