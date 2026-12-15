-- Power: the sum of weight x stat. No game calls.

local _, ns = ...
local Stats = ns.Stats

local Score = {}
ns.Score = Score

function Score.Of(stats, weights)
    local total = 0
    for stat, value in pairs(stats) do
        local w = weights[stat]
        if w then
            total = total + w * value
        end
    end
    return total
end

-- The best version of an item under the weights.
-- Returns power, bonus ID (nil for a plain item) and the stats of that version.
function Score.Best(data, item, weights)
    local pool = Stats.Pool(data, item)
    if not pool then
        local stats = Stats.ForItem(data, item)
        return Score.Of(stats, weights), nil, stats
    end
    local bestPower, bestBonus, bestStats
    for _, bonusID in ipairs(pool) do
        local stats = Stats.ForItem(data, item, bonusID)
        local power = Score.Of(stats, weights)
        if bestPower == nil or power > bestPower or (power == bestPower and bonusID < bestBonus) then
            bestPower, bestBonus, bestStats = power, bonusID, stats
        end
    end
    if bestPower == nil then
        local stats = Stats.ForItem(data, item)
        return Score.Of(stats, weights), nil, stats
    end
    return bestPower, bestBonus, bestStats
end
