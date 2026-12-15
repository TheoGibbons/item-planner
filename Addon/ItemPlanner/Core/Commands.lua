-- Slash commands: /ip and /itemplanner.
--
--   /ip                     open or close the window
--   /ip top <slot> [level] [class] [spec] [alliance|horde] [all] [more]
--   /ip info
--   /ip selftest [count|all]
--   /ip minimap             show or hide the minimap button
--   /ip options             the addon's page in the game's options

local _, ns = ...
local Format = ns.Format

local Commands = {}
ns.Commands = Commands

local itemLink, formatNumber = Format.ItemLink, Format.Number

local function loadData()
    local data, problem = ns.Data.Load()
    if not data then
        ns.Print(problem)
    end
    return data
end

-- Why a spec word does not fit a class, with the words that do.
local function specProblem(class, word)
    local name = ns.CLASS_NAMES[class] or tostring(class)
    local keys = ns.Weights.BY_CLASS[class] or {}
    if #keys < 2 then
        return ("a %s has one preset, so leave out %q."):format(name, word)
    end
    local words = {}
    for i, key in ipairs(keys) do
        words[i] = ns.Weights.SHORT[key]:lower():match("%S+$")
    end
    return ("a %s has no %q preset. Its presets: %s."):format(name, word, table.concat(words, ", "))
end

local function parseTop(args)
    local q = ns.Profile.Player()
    q.count = 3
    for word in args:gmatch("%S+") do
        local w = word:lower()
        local n = tonumber(w)
        if n then
            q.level = math.floor(n)
        elseif ns.SLOTS[w] or ns.SLOT_ALIASES[w] then
            q.slot = ns.SLOTS[w] and w or ns.SLOT_ALIASES[w]
        elseif ns.CLASS_BITS[w:upper()] then
            q.class = w:upper()
            q.classGiven = true
        elseif ns.Weights.SPEC_WORDS[w] then
            q.spec = w
        elseif w == "alliance" then
            q.faction = ns.FACTION.ALLIANCE
        elseif w == "horde" then
            q.faction = ns.FACTION.HORDE
        elseif w == "all" then
            q.showUnknown = true
        elseif w == "more" then
            q.count = 10
        else
            return nil, ("I don't know %q. Slots: %s."):format(word, table.concat(ns.SLOT_ORDER, ", "))
        end
    end
    if not q.slot then
        return nil, "which slot? For example /ip top wrist 19"
    end
    -- A spec word picks that preset of the class (the one given, else the character's); a class word alone
    -- brings the preset the class starts with; otherwise the weights the window uses.
    local key
    if q.spec then
        key = ns.Weights.WORDS[q.class] and ns.Weights.WORDS[q.class][q.spec]
        if not key then
            return nil, specProblem(q.class, q.spec)
        end
        q.weights = ns.Weights.PRESETS[key]
    elseif q.classGiven then
        q.weights, key = ns.Weights.ForClass(q.class)
    else
        local mine = ns.Profile.Query()
        q.weights, q.weightsLabel = mine.weights, mine.weightsLabel
    end
    q.weightsLabel = q.weightsLabel or ns.Profile.PresetLabel(key, q.class)
    return q
end

function Commands.Top(args)
    local q, problem = parseTop(args)
    if not q then
        ns.Print(problem)
        return
    end
    local data = loadData()
    if not data then
        return
    end
    local started = debugprofilestop()
    local results, rejected = ns.Search.Slot(data, q)
    local ms = debugprofilestop() - started

    local faction = (q.faction == ns.FACTION.ALLIANCE and "Alliance") or (q.faction == ns.FACTION.HORDE and "Horde") or "either faction"
    ns.Print(("best %s for a level %d %s (%s), %s weights: %d items fit (%.0f ms)."):format(
        q.slot, q.level, ns.CLASS_NAMES[q.class] or tostring(q.class), faction, q.weightsLabel, #results, ms))
    for i = 1, math.min(q.count, #results) do
        local r = results[i]
        print(("  %d. %s  power %s  %s"):format(i, itemLink(data, r.id, r.item, r.bonus), formatNumber(r.power), Format.Tags(r.item)))
        print("      " .. Format.Stats(r.stats))
    end
    local why = {}
    for reason, n in pairs(rejected) do
        why[#why + 1] = ("%d by %s"):format(n, reason)
    end
    if #why > 0 then
        table.sort(why)
        print("  Left out: " .. table.concat(why, ", ") .. (q.showUnknown and "." or ". Add 'all' to include items with no known source."))
    end
end

function Commands.Info()
    local data = loadData()
    if not data then
        return
    end
    local D = ns.Data
    local kept = D.KeptKB()
    local memory = "memory unknown"
    if kept then
        memory = ("%.1f MB kept"):format(kept / 1024)
        if D.loadingKB then
            memory = memory .. (" (%.1f MB while loading)"):format(D.loadingKB / 1024)
        end
    end
    ns.Print(("database for game build %s, made %s: %d items, loaded in %.0f ms, %s."):format(
        tostring(data.build), tostring(data.generated), D.count, D.loadMs, memory))
    if D.buildMismatch then
        ns.Print("the game is build " .. D.clientBuild .. ", so the database may be out of date.")
    end
end

-- One item for every bonus ID that occurs in a pool, so each suffix is checked once. No game calls.
function Commands.EveryBonusPicks(data)
    local seen, ids = {}, {}
    for id in pairs(data.items) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local picks = {}
    for _, id in ipairs(ids) do
        local pool = ns.Stats.Pool(data, data.items[id])
        for _, bonus in ipairs(pool or {}) do
            if not seen[bonus] then
                seen[bonus] = true
                picks[#picks + 1] = { id = id, bonus = bonus, tries = 0 }
            end
        end
    end
    return picks
end

-- Compares the addon's numbers for random suffix variants with what the game says: a random sample,
-- or with "all", one variant for every bonus ID.
function Commands.SelfTest(args)
    local data = loadData()
    if not data then
        return
    end
    local picks = {}
    if (args or ""):lower() == "all" then
        picks = Commands.EveryBonusPicks(data)
    else
        local wanted = math.max(1, math.min(200, tonumber(args) or 30))
        local candidates = {}
        for id, item in pairs(data.items) do
            if ns.Stats.Pool(data, item) then
                candidates[#candidates + 1] = id
            end
        end
        for i = 1, (#candidates > 0 and wanted or 0) do
            local id = candidates[math.random(#candidates)]
            local pool = ns.Stats.Pool(data, data.items[id])
            picks[i] = { id = id, bonus = pool[math.random(#pool)], tries = 0 }
        end
    end
    if #picks == 0 then
        ns.Print("the database has no random-suffix items to test.")
        return
    end
    for _, p in ipairs(picks) do
        C_Item.RequestLoadItemDataByID(p.id)
    end
    local wanted = #picks
    ns.Print(("self-test: checking %d suffix variants against the game..."):format(wanted))

    local keyMap = data.gameStatKeys or {}
    local ignored = data.ignoredGameKeys or {}
    local passed, failed, timedOut = 0, 0, 0
    local function check()
        local waiting = 0
        for _, p in ipairs(picks) do
            if not p.done then
                local link = ns.Stats.Link(p.id, p.bonus)
                local game = C_Item.GetItemStats(link)
                if type(game) == "table" and next(game) then
                    p.done = true
                    local mine = ns.Stats.ForItem(data, data.items[p.id], p.bonus)
                    local suffix = ns.Stats.SuffixStats(data, data.items[p.id], p.bonus) or {}
                    local seen, diffs = {}, {}
                    for key, value in pairs(game) do
                        local stat = keyMap[key]
                        if ignored[key] then
                            -- known to the builder and left out on purpose
                        elseif not stat then
                            diffs[#diffs + 1] = "unknown stat " .. tostring(key)
                        elseif stat ~= "dps" then
                            seen[stat] = true
                            if math.abs(ns.Stats.GameValue(mine, stat) - value) > 0.01 then
                                diffs[#diffs + 1] = ("%s game %s, addon %s"):format(stat, formatNumber(value), formatNumber(ns.Stats.GameValue(mine, stat)))
                            end
                        end
                    end
                    for stat, value in pairs(suffix) do
                        if not seen[stat] and value ~= 0 then
                            diffs[#diffs + 1] = ("%s game none, addon %s"):format(stat, formatNumber(mine[stat] or 0))
                        end
                    end
                    if #diffs == 0 then
                        passed = passed + 1
                    else
                        failed = failed + 1
                        table.sort(diffs)
                        print(("  differs: %s (%s): %s"):format(itemLink(data, p.id, data.items[p.id], p.bonus), link, table.concat(diffs, "; ")))
                    end
                else
                    p.tries = p.tries + 1
                    if p.tries > 10 then
                        p.done = true
                        timedOut = timedOut + 1
                    else
                        waiting = waiting + 1
                        C_Item.RequestLoadItemDataByID(p.id)
                    end
                end
            end
        end
        if waiting > 0 then
            C_Timer.After(1, check)
        else
            ns.Print(("self-test: %d matched the game, %d differed, %d never loaded."):format(passed, failed, timedOut))
        end
    end
    C_Timer.After(1, check)
end

local function help()
    ns.Print("commands:")
    print("  /ip            open or close the window")
    print("  /ip top <slot> [level] [class] [spec] [alliance|horde] [all] [more]")
    print("      for example /ip top wrist 19, /ip top chest 60 druid bear, /ip top neck 40 mage all")
    print("      a class brings the preset it starts with; a spec picks another: balance, cat, bear, resto, holy, prot, ret,")
    print("      dps, healer, ele, enh. Without a class or spec, the window's weights.")
    print("      'all' includes items with no known source; 'more' shows 10.")
    print("  /ip info       what is in the item database")
    print("  /ip selftest   compare the addon's suffix numbers with the game's ('/ip selftest all' checks every suffix)")
    print("  /ip minimap    show or hide the minimap button")
    print("  /ip options    the addon's options page")
end

SLASH_ITEMPLANNER1 = "/ip"
SLASH_ITEMPLANNER2 = "/itemplanner"
SlashCmdList.ITEMPLANNER = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        ns.UI.Main.Toggle()
    elseif cmd == "top" then
        Commands.Top(rest)
    elseif cmd == "info" then
        Commands.Info()
    elseif cmd == "selftest" then
        Commands.SelfTest(rest)
    elseif cmd == "minimap" then
        ns.UI.MinimapButton.Toggle()
    elseif cmd == "options" or cmd == "config" then
        ns.UI.Options.Open()
    else
        help()
    end
end
