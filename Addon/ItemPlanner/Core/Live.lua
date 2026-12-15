-- Checks the database's stats against the game's own (C_Item.GetItemStats) for the items on screen, so a
-- patch that changes an item shows. Only the stats the game reports are compared, and a difference is shown
-- on the row and in its tooltip, never used to rescore it (plan, later features). An item the game has not
-- loaded is asked for, and its rows are redrawn when it arrives.

local _, ns = ...

local Live = {}
ns.Live = Live

local NONE = {}
local results = {} -- "id:bonus" => false when the game agrees, or the list of differences
local requested = {} -- item ID => true once the game was asked for it (once a session, so nothing loops)
local waiting = {}   -- item ID => true until the game answers
local redrawWaiting = false

-- The differences between the game's stats (as C_Item.GetItemStats gives them) and the database's for one
-- item and suffix, as sorted lines ("sta: game 8, database 7"); empty when they agree. No game calls.
function Live.Compare(data, id, bonus, game)
    local mine = ns.Stats.ForItem(data, data.items[id], bonus)
    local keyMap, ignored = data.gameStatKeys or {}, data.ignoredGameKeys or {}
    local seen, diffs = {}, {}
    for key, value in pairs(game) do
        local stat = keyMap[key]
        local line
        if ignored[key] or stat == "dps" or type(value) ~= "number" then
            line = nil -- left out on purpose by the builder, or worked out from other stats
        elseif not stat then
            line = ("%s: game %s, not in the database"):format(tostring(key), ns.Format.Number(value))
        elseif math.abs(ns.Stats.GameValue(mine, stat) - value) > 0.01 then
            line = ("%s: game %s, database %s"):format(stat, ns.Format.Number(value), ns.Format.Number(ns.Stats.GameValue(mine, stat)))
        end
        -- A resistance is reported under two names; say it once.
        if line and not seen[line] then
            seen[line] = true
            diffs[#diffs + 1] = line
        end
    end
    table.sort(diffs)
    return diffs
end

local function redrawSoon()
    if redrawWaiting then
        return
    end
    redrawWaiting = true
    C_Timer.After(0.5, function()
        redrawWaiting = false
        if ns.UI and ns.UI.RedrawAll then
            ns.UI.RedrawAll()
        end
    end)
end

-- The differences for an item and suffix (an empty list when the game agrees), or nil while the game has not
-- loaded the item. Asks the game for it the first time.
function Live.Check(data, id, bonus)
    local key = ns.Owned.Key(id, bonus)
    local known = results[key]
    if known ~= nil then
        return known or NONE
    end
    local cached = C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id)
    if not cached then
        if not requested[id] and C_Item.RequestLoadItemDataByID then
            requested[id], waiting[id] = true, true
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil
    end
    local ok, game = pcall(C_Item.GetItemStats, ns.Stats.Link(id, bonus))
    if not ok or type(game) ~= "table" then
        return nil
    end
    local diffs = Live.Compare(data, id, bonus, game)
    results[key] = #diffs > 0 and diffs or false
    return results[key] or NONE
end

-- Forgets every check, for tests and after the database reloads.
function Live.Reset()
    results, requested, waiting = {}, {}, {}
end

local events = CreateFrame("Frame")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(_, _, itemID, success)
    if waiting[itemID] then
        waiting[itemID] = nil
        if success then
            redrawSoon()
        end
    end
end)
