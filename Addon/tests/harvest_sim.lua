-- Runs the harvest addon against a pretend game server, outside the game.
-- The pretend item functions only accept the bare "item:..." form, as checked in game.
-- Called by run.py with (path to ItemPlannerHarvest.lua, check).
--
-- The pretend server answers item requests 0.3 seconds later, never answers the "dead" IDs,
-- and answers the "bad" IDs with a failure. Time moves in 0.1 second steps.

local addonPath, check = ...

local now = 0
local printed = {}
local ticker, handler
local due = {}                      -- { at, id } answers on their way
local cached = {}
local requests = {}
local DEAD = { [7] = true }
local BAD = { [8] = true }
local NO_VARIANT = { ["3:999"] = true }

function GetTime() return now end
function print(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    printed[#printed + 1] = table.concat(t, " ")
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function date(fmt) return os.date(fmt) end
function UnitName() return "Tester" end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function UnitLevel() return 19 end
function UnitFactionGroup() return "Alliance", "Alliance" end
function GetBuildInfo() return "1.60.1", "71309", "Dec 1 2026", 16001 end
CR_HIT_MELEE, CR_CRIT_MELEE = 6, 9
function GetCombatRatingBonusForCombatRatingValue(id, value) return value / 10 end
SlashCmdList = {}
C_Timer = {
    NewTicker = function(_, fn)
        ticker = fn
        return { Cancel = function() ticker = nil end }
    end,
}
function CreateFrame()
    local f = {}
    function f:RegisterEvent() end
    function f:SetScript(_, h) handler = function(...) h(f, ...) end end
    return f
end

local function idOf(link)
    if type(link) == "number" then return link, nil end
    local id, bonus = link:match("^item:(%d+)::::::::::::1:(%d+)$")
    if id then return tonumber(id), tonumber(bonus) end
    return tonumber(link:match("^item:(%d+)")), nil
end

C_Item = {
    RequestLoadItemDataByID = function(id)
        requests[id] = (requests[id] or 0) + 1
        if not DEAD[id] then
            due[#due + 1] = { at = now + 0.3, id = id }
        end
    end,
    IsItemDataCachedByID = function(id) return cached[id] == true end,
    GetItemInfo = function(id)
        if not cached[id] then return nil end
        return "Item " .. id, "|cff1eff00|Hitem:" .. id .. "::::::::::::|h[Item " .. id .. "]|h|r", 2, 20 + id, 15 + id,
            "Armor", "Leather", 1, "INVTYPE_WRIST", 132605, 100, 4, 2, 2, 0, nil, false
    end,
    GetItemStats = function(link)
        local id, bonus = idOf(link)
        if not cached[id] or (bonus and NO_VARIANT[id .. ":" .. bonus]) then return nil end
        local t = { RESISTANCE0_NAME = 30 + id }
        if bonus then t.ITEM_MOD_STAMINA_SHORT = bonus % 7 end
        return t
    end,
    GetDetailedItemLevelInfo = function(link) return 20 + idOf(link) end,
}
-- Item 5's set bonus text arrives on the third read (blank before, as in game); item 6's tooltip
-- changes on every read, so it never settles.
local tipReads = {}
C_TooltipInfo = {
    GetHyperlink = function(link)
        local id, bonus = idOf(link)
        if not bonus then tipReads[id] = (tipReads[id] or 0) + 1 end
        local white = { GenerateHexColor = function() return "ffffffff" end }
        local red = { GenerateHexColor = function() return "ffff2020" end }
        local lines = {
            { leftText = "Item " .. id, leftColor = white },
            { leftText = "Wrist", rightText = "Leather", leftColor = white },
            { leftText = "Requires Level 99", leftColor = red },
        }
        if id == 5 then
            lines[4] = { leftText = (tipReads[id] or 0) >= 3 and "(2) Set: +10 Armor." or "(2) Set: ", leftColor = white }
        elseif id == 6 and not bonus then
            lines[4] = { leftText = "Read " .. tipReads[id], leftColor = white }
        end
        return { lines = lines }
    end,
}

ItemPlannerHarvest_List = {
    build = "1.60.1.71309",
    slice = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 },
    full = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
    variants = { [3] = { 101, 102, 999 } },
}

assert(loadfile(addonPath))("ItemPlannerHarvest", {})
handler("PLAYER_LOGIN")
local slash = SlashCmdList.ITEMPLANNERHARVEST

local function finishedLine()
    for i = #printed, 1, -1 do
        if printed[i]:find("finished the", 1, true) then return printed[i] end
    end
end

-- Advances time, delivering answers and ticking, until done or out of time.
local function run(seconds, stopAt)
    local stopTime = now + seconds
    while now < stopTime do
        now = now + 0.1
        local still = {}
        for _, d in ipairs(due) do
            if d.at <= now then
                cached[d.id] = not BAD[d.id] or nil
                handler("ITEM_DATA_LOAD_RESULT", d.id, not BAD[d.id])
            else
                still[#still + 1] = d
            end
        end
        due = still
        if ticker then ticker() end
        if stopAt and stopAt() then return end
        if finishedLine() then return end
    end
end

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

-- A slice run, two requests at a time, paused partway and resumed.
slash("speed 2")
slash("start slice")
local char = ItemPlannerHarvestDB.chars["Tester-WARRIOR"]
check("harvest: list recorded", char.list, "slice")
run(0.5)
slash("stop")
local afterPause = count(char.items)
check("harvest: paused partway", afterPause > 0 and afterPause < 8, true)
run(2)
check("harvest: nothing read while paused", count(char.items), afterPause)
slash("start")
run(200)
check("harvest: finished message", finishedLine() ~= nil, true)
local sawRetryLine = false
for _, line in ipairs(printed) do
    sawRetryLine = sawRetryLine or line:find("First pass done; asking again for %d+ IDs") ~= nil
end
check("harvest: progress says when it is asking again", sawRetryLine, true)
check("harvest: set bonus text read once it loaded", char.items[5].tip[4].l, "(2) Set: +10 Armor.")
check("harvest: a settled tooltip is read twice, not more", tipReads[1], 2)
check("harvest: a changing tooltip stops after the extra reads", { tipReads[6], char.unsettled }, { 1 + 4, 1 })
check("harvest: speed setting", { requests[9] ~= nil }, { true })
check("harvest: items read", count(char.items), 8)
check("harvest: never answered", char.missing[7], "noanswer")
check("harvest: failed answers", char.missing[8], "failed")
check("harvest: tries per dead item", requests[7], 3)
check("harvest: item info saved", { char.items[3].info.name, char.items[3].info.itemLevel, char.items[3].info.bindType, char.items[3].info.link },
    { "Item 3", 23, 2, nil })
check("harvest: stats saved", char.items[3].stats, { RESISTANCE0_NAME = 33 })
check("harvest: tooltip saved, white dropped", char.items[3].tip, {
    { l = "Item 3" }, { l = "Wrist", r = "Leather" }, { l = "Requires Level 99", lc = "ffff2020" },
})
check("harvest: variants read", { char.variants["3:101"] and char.variants["3:101"].stats.ITEM_MOD_STAMINA_SHORT, char.variants["3:102"] ~= nil },
    { 101 % 7, true })
check("harvest: variant item level", char.variants["3:101"].ilvl, 23)
check("harvest: variant that never loads", { char.variants["3:999"], char.missingVariants["3:999"] }, { nil, true })
check("harvest: ratings recorded", char.ratings[19], { CR_HIT_MELEE = 10, CR_CRIT_MELEE = 10 })
check("harvest: build recorded", char.build, "1.60.1.71309")
check("harvest: no item asked for twice when it answered", requests[1], 1)

-- The full list carries on from the slice and only asks for what is new.
local before = requests[1]
printed = {}
slash("start full")
run(200)
check("harvest: full list finished", finishedLine() ~= nil, true)
check("harvest: full list adds two items", count(char.items), 10)
check("harvest: full list does not ask again", requests[1], before)

-- retry asks again for the items that never answered.
DEAD[7] = nil
slash("retry")
printed = {}
slash("start full")
run(200)
check("harvest: retry reads the item that came back", char.items[7] ~= nil, true)
check("harvest: retry keeps the failure that is still failing", char.missing[8], "failed")

-- reset needs confirming.
slash("reset")
check("harvest: reset asks first", count(ItemPlannerHarvestDB.chars["Tester-WARRIOR"].items), 11)
slash("reset confirm")
check("harvest: reset clears", count(ItemPlannerHarvestDB.chars["Tester-WARRIOR"].items), 0)
