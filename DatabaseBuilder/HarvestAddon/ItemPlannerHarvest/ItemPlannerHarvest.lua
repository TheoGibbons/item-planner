-- ItemPlanner Harvest
--
-- Asks the game for every item on HarvestList.lua (written by `php build.php harvest-list`) and saves
-- what comes back, for the database builder. A throwaway tool: enable it only while rebuilding.
--
--   /iph start slice   read the small list (wrist and two-hand items, plus suffix checks)
--   /iph start full    read every piece of gear
--   /iph start         carry on with the last list
--   /iph stop          pause
--   /iph status        progress so far
--   /iph speed <n>     requests in flight at once (default 40)
--   /iph retry         ask again for items that never answered
--   /iph reset         forget this character's harvest (asks you to confirm)
--
-- The game only writes the saved file on /reload or logout, so /reload when it says it has finished.

local ADDON = ...
local LIST = ItemPlannerHarvest_List

local TIMEOUT = 20          -- seconds before an unanswered request is tried again
local MAX_ATTEMPTS = 3      -- requests per item before it counts as "never answered"
local VARIANT_TRIES = 4     -- reads per suffix variant before giving up
local SETTLE_DELAY = 1.5    -- seconds between tooltip reads of one item
local SETTLE_READS = 4      -- extra tooltip reads at most, waiting for spell text to load
local REPORT_EVERY = 10     -- seconds between progress lines

local INFO_FIELDS = {
    "name", "link", "quality", "itemLevel", "minLevel", "itemType", "itemSubType", "stackCount",
    "equipLoc", "icon", "sellPrice", "classID", "subclassID", "bindType", "expansionID", "setID", "isCraftingReagent",
}

local RATINGS = {
    "CR_HIT_MELEE", "CR_HIT_RANGED", "CR_HIT_SPELL", "CR_CRIT_MELEE", "CR_CRIT_RANGED", "CR_CRIT_SPELL",
    "CR_DEFENSE_SKILL", "CR_DODGE", "CR_PARRY", "CR_BLOCK",
}

local char                  -- this character's saved table
local state = {
    running = false,
    window = 40,
    queue = {}, qpos = 1, retry = {},
    pending = {}, pendingCount = 0,
    attempts = {},
    variants = {},          -- key "id:bonus" => { id, bonus, tries, at }
    settle = {}, settleCount = 0, -- id => { link, reads, at }: tooltips to read again
    done = 0, doneAtStart = 0,
    startedClock = 0, lastReport = 0,
}

local function say(msg)
    print("|cff33ff99ItemPlanner Harvest:|r " .. msg)
end

local function isSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

local function isCached(id)
    if C_Item.IsItemDataCachedByID then
        return C_Item.IsItemDataCachedByID(id)
    end
    return C_Item.GetItemInfo(id) ~= nil
end

local function copyStats(link)
    local ok, stats = pcall(C_Item.GetItemStats, link)
    local out = {}
    if ok and type(stats) == "table" then
        for k, v in pairs(stats) do
            if type(k) == "string" and type(v) == "number" and not isSecret(k) and not isSecret(v) then
                out[k] = v
            end
        end
    end
    return out
end

local function hexColor(color)
    if type(color) == "table" and color.GenerateHexColor then
        local ok, hex = pcall(color.GenerateHexColor, color)
        if ok and type(hex) == "string" then
            return hex
        end
    end
end

local function tooltipLines(link)
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then
        return nil
    end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local out = {}
    for i, line in ipairs(data.lines) do
        local l, r = line.leftText, line.rightText
        if isSecret(l) or type(l) ~= "string" then l = "" end
        if isSecret(r) or type(r) ~= "string" or r == "" then r = nil end
        -- Keep the left colour only when it is not plain white: red marks a requirement this
        -- character does not meet, green an effect, which helps when reading the lines.
        local lc = hexColor(line.leftColor)
        if lc == "ffffffff" then lc = nil end
        out[i] = { l = l, r = r, lc = lc }
    end
    return out
end

-- Spell text (effects, procs, set bonuses) can arrive after the item itself, so the first tooltip
-- read may have blank or missing lines. An item's tooltip is read again until two reads agree and
-- no effect line is blank.
local function sameTooltip(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then
        return false
    end
    for i = 1, #a do
        if a[i].l ~= b[i].l or a[i].r ~= b[i].r then
            return false
        end
    end
    return true
end

local function hasBlankEffect(tip)
    for _, line in ipairs(tip or {}) do
        if line.l:match("^%(%d+%) Set:%s*$") or line.l:match("^Equip:%s*$") or line.l:match("^Use:%s*$")
            or line.l:match("^Chance on hit:%s*$") then
            return true
        end
    end
    return false
end

local function settleLater(id, link)
    if not state.settle[id] then
        state.settleCount = state.settleCount + 1
    end
    state.settle[id] = { link = link, reads = 0, at = GetTime() + SETTLE_DELAY }
end

-- Reads one waiting tooltip again. Returns true when the item is settled.
local function settleOne(id, s)
    local item = char.items[id]
    if not item then
        return true
    end
    local tip = tooltipLines(s.link)
    s.reads = s.reads + 1
    local same = sameTooltip(tip, item.tip)
    if tip then
        item.tip = tip
    end
    if (same and not hasBlankEffect(tip)) or s.reads >= SETTLE_READS then
        if s.reads >= SETTLE_READS and not same then
            char.unsettled = (char.unsettled or 0) + 1
        end
        return true
    end
    s.at = GetTime() + SETTLE_DELAY
    return false
end

local function variantLink(id, bonus)
    return ("item:%d::::::::::::1:%d"):format(id, bonus)
end

-- Reads one item that the game has loaded. Returns false when it is not readable yet.
local function readItem(id)
    local values = { C_Item.GetItemInfo(id) }
    if values[1] == nil then
        return false
    end
    local info = {}
    for i, key in ipairs(INFO_FIELDS) do
        local v = values[i]
        if v ~= nil and not isSecret(v) then
            info[key] = v
        end
    end
    -- Read stats and tooltip from the bare "item:..." form, the one checked in game.
    local link = type(info.link) == "string" and info.link:match("|H(item:[^|]+)|h") or ("item:" .. id)
    info.link = nil
    char.items[id] = { info = info, stats = copyStats(link), tip = tooltipLines(link) }
    state.done = state.done + 1
    settleLater(id, link)
    return true
end

local function readVariant(id, bonus)
    local link = variantLink(id, bonus)
    local stats = copyStats(link)
    if next(stats) == nil then
        return false
    end
    local v = { stats = stats, tip = tooltipLines(link) }
    if C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and type(level) == "number" then
            v.ilvl = level
        end
    end
    char.variants[id .. ":" .. bonus] = v
    return true
end

local function queueVariants(id)
    local bonuses = LIST.variants and LIST.variants[id]
    if not bonuses then
        return
    end
    for _, bonus in ipairs(bonuses) do
        local key = id .. ":" .. bonus
        if not char.variants[key] and not char.missingVariants[key] and not state.variants[key] then
            -- Wait a moment after the base item loads before reading the variant.
            state.variants[key] = { id = id, bonus = bonus, tries = 0, at = GetTime() + 0.5 }
        end
    end
end

local function clearPending(id)
    if state.pending[id] then
        state.pending[id] = nil
        state.pendingCount = state.pendingCount - 1
    end
end

local function retryLater(id, reason)
    local n = (state.attempts[id] or 0) + 1
    state.attempts[id] = n
    if n >= MAX_ATTEMPTS then
        char.missing[id] = reason
    else
        state.retry[#state.retry + 1] = id
    end
end

local function finishItem(id)
    clearPending(id)
    if not char.items[id] and not readItem(id) then
        retryLater(id, "noinfo")
        return
    end
    queueVariants(id)
end

local function listTotal()
    return LIST[char.list] and #LIST[char.list] or 0
end

local function elapsed()
    return (char.timing.seconds or 0) + (state.running and (GetTime() - state.startedClock) or 0)
end

local function missingCount()
    local n = 0
    for _ in pairs(char.missing) do
        n = n + 1
    end
    return n
end

local function report()
    local total = listTotal()
    local missing = missingCount()
    local line = ("%d of %d read (%.0f%%), %d never answered"):format(state.done, total,
        total > 0 and 100 * (state.done + missing) / total or 0, missing)
    if state.running and state.qpos > #state.queue then
        -- Every ID has been asked once. What is left failed or went unanswered, and each is asked
        -- MAX_ATTEMPTS times before it counts as never answered, so the read count stops moving here.
        local again = #state.retry + state.pendingCount
        if again > 0 then
            line = line .. (". First pass done; asking again for %d IDs the server had no data for (%d tries each, so this can take a few minutes)"):format(
                again, MAX_ATTEMPTS)
        elseif state.settleCount > 0 then
            line = line .. (". Reading %d tooltips again while their spell text loads"):format(state.settleCount)
        end
    elseif state.running then
        local seconds = GetTime() - state.startedClock
        local rate = seconds > 0 and (state.done - state.doneAtStart) / seconds or 0
        local left = total - state.done - missing
        line = line .. (", %.1f items a second"):format(rate)
        if rate > 0 and left > 0 then
            line = line .. (", about %d min left"):format(math.ceil(left / rate / 60))
        end
    end
    say(line)
    char.timing.harvested = state.done
end

local function stop(message)
    if state.running then
        char.timing.seconds = elapsed()
        state.running = false
    end
    if state.ticker then
        state.ticker:Cancel()
        state.ticker = nil
    end
    state.pending, state.pendingCount = {}, 0
    if message then
        say(message)
    end
end

local function finish()
    stop()
    char.timing.finished = date("%Y-%m-%d %H:%M")
    report()
    if (char.unsettled or 0) > 0 then
        say(("%d tooltips still changed after %d extra reads; their last read was saved."):format(char.unsettled, SETTLE_READS))
    end
    local seconds = char.timing.seconds or 0
    say(("finished the %s list in %d min. Type /reload to save, then run: php build.php import-harvest"):format(
        char.list, math.floor(seconds / 60 + 0.5)))
end

local function tick()
    if not state.running then
        return
    end
    local now = GetTime()

    for id, sentAt in pairs(state.pending) do
        if now - sentAt > TIMEOUT then
            clearPending(id)
            if isCached(id) then
                finishItem(id)
            else
                retryLater(id, "noanswer")
            end
        end
    end

    local sent = 0
    while state.pendingCount < state.window and sent < state.window do
        local id
        if state.qpos <= #state.queue then
            id = state.queue[state.qpos]
            state.qpos = state.qpos + 1
        elseif #state.retry > 0 then
            id = table.remove(state.retry, 1)
        else
            break
        end
        if not char.items[id] and not char.missing[id] and not state.pending[id] then
            sent = sent + 1
            if isCached(id) then
                finishItem(id)
            else
                state.pending[id] = now
                state.pendingCount = state.pendingCount + 1
                C_Item.RequestLoadItemDataByID(id)
            end
        end
    end

    for key, w in pairs(state.variants) do
        if now >= w.at then
            if readVariant(w.id, w.bonus) then
                state.variants[key] = nil
            else
                w.tries = w.tries + 1
                if w.tries >= VARIANT_TRIES then
                    state.variants[key] = nil
                    char.missingVariants[key] = true
                else
                    w.at = now + 1
                    C_Item.RequestLoadItemDataByID(w.id)
                end
            end
        end
    end

    for id, s in pairs(state.settle) do
        if now >= s.at and settleOne(id, s) then
            state.settle[id] = nil
            state.settleCount = state.settleCount - 1
        end
    end

    if now - state.lastReport >= REPORT_EVERY then
        state.lastReport = now
        report()
    end

    if state.qpos > #state.queue and #state.retry == 0 and state.pendingCount == 0 and next(state.variants) == nil
        and state.settleCount == 0 then
        finish()
    end
end

local function recordRatings()
    local level = UnitLevel("player")
    local out = {}
    local convert = GetCombatRatingBonusForCombatRatingValue
    if convert then
        for _, name in ipairs(RATINGS) do
            local id = _G[name]
            if type(id) == "number" then
                local ok, value = pcall(convert, id, 100)
                if ok and type(value) == "number" and not isSecret(value) then
                    out[name] = value
                end
            end
        end
    end
    char.ratings[level] = out   -- percent given by 100 rating points at this level
end

local function start(listName)
    if not LIST then
        say("HarvestList.lua is missing. Run `php build.php harvest-list` in DatabaseBuilder first.")
        return
    end
    if state.running then
        say("already running. /iph status shows progress.")
        return
    end
    listName = listName or char.list or "slice"
    if listName ~= "slice" and listName ~= "full" then
        say('use "/iph start slice" or "/iph start full".')
        return
    end
    char.list = listName
    state.queue, state.qpos, state.retry, state.attempts = {}, 1, {}, {}
    for _, id in ipairs(LIST[listName]) do
        if not char.items[id] and not char.missing[id] then
            state.queue[#state.queue + 1] = id
        end
    end
    state.done = 0
    for id in pairs(char.items) do
        state.done = state.done + 1
        queueVariants(id)
    end
    state.doneAtStart = state.done
    state.startedClock = GetTime()
    state.lastReport = GetTime()
    state.running = true
    recordRatings()
    state.ticker = C_Timer.NewTicker(0.1, tick)
    say(("started the %s list: %d items to read, %d already read. %d in flight at once."):format(
        listName, #state.queue, state.done, state.window))
end

local function init()
    ItemPlannerHarvestDB = ItemPlannerHarvestDB or {}
    local db = ItemPlannerHarvestDB
    db.version = 1
    db.chars = db.chars or {}
    local _, class = UnitClass("player")
    local key = (UnitName("player") or "?") .. "-" .. (class or "?")
    db.chars[key] = db.chars[key] or {}
    char = db.chars[key]
    char.items = char.items or {}
    char.variants = char.variants or {}
    char.missing = char.missing or {}
    char.missingVariants = char.missingVariants or {}
    char.ratings = char.ratings or {}
    char.timing = char.timing or { seconds = 0 }
    char.class = class
    char.level = UnitLevel("player")
    char.faction = UnitFactionGroup("player")
    local version, buildNumber = GetBuildInfo()
    local build = version .. "." .. buildNumber
    if char.build and char.build ~= build and next(char.items) then
        say(("this character's saved items were read on game build %s and the game is now %s. Type /iph reset confirm to start fresh."):format(
            char.build, build))
    else
        char.build = build
    end
    if LIST and LIST.build ~= char.build then
        say(("the item list was made for game build %s and this is %s. If the game has been patched, follow the rebuild steps from step 2."):format(
            tostring(LIST.build), char.build))
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:SetScript("OnEvent", function(_, event, itemID, success)
    if event == "PLAYER_LOGIN" then
        init()
        return
    end
    if not state.running or type(itemID) ~= "number" or not state.pending[itemID] then
        return
    end
    if success == false then
        clearPending(itemID)
        retryLater(itemID, "failed")
    else
        finishItem(itemID)
    end
end)

SLASH_ITEMPLANNERHARVEST1 = "/iph"
SlashCmdList.ITEMPLANNERHARVEST = function(msg)
    if not char then
        say("not ready yet; try again in a moment.")
        return
    end
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "start" then
        start(arg ~= "" and arg:lower() or nil)
    elseif cmd == "stop" then
        stop("paused. /iph start carries on.")
    elseif cmd == "status" then
        if char.list then
            report()
        else
            say("nothing read yet. /iph start slice to begin.")
        end
    elseif cmd == "speed" then
        local n = tonumber(arg)
        if n and n >= 1 and n <= 200 then
            state.window = math.floor(n)
            say(("%d requests in flight at once."):format(state.window))
        else
            say("give a number from 1 to 200, for example /iph speed 20")
        end
    elseif cmd == "retry" then
        local n = missingCount()
        wipe(char.missing)
        say(("will ask again for %d items. /iph start to go."):format(n))
    elseif cmd == "reset" then
        if arg == "confirm" then
            stop()
            local _, class = UnitClass("player")
            ItemPlannerHarvestDB.chars[(UnitName("player") or "?") .. "-" .. (class or "?")] = nil
            init()
            say("this character's harvest is cleared.")
        else
            say("this forgets everything this character has read. Type /iph reset confirm to go ahead.")
        end
    else
        say("/iph start slice | start full | start | stop | status | speed <n> | retry | reset")
    end
end
