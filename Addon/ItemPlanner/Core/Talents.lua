-- Talent plans: the talents a gear list's character takes, in the order it takes them, one a level from
-- level 10 (the user, 2026-12-13: "it would be good to display talent order").
--
-- A plan is a list of picks, one talent point each: the first is level 10's, the second level 11's. A gear
-- list keeps its plan as text (list.talents), and a shared list carries the same text:
--   19552*5,1223755*2,19583*3,19596     a talent's spell, and how many points in a row go to it
-- Spells, not places in a tree, so a plan survives a patch that adds or moves talents.
--
-- The trees are Core/TalentData.lua. The rules, as the WoWSims Forever simulator reads them from the game's
-- files:
--   a talent in row N needs 5 x (N - 1) points in the rows above it, in its own tree;
--   a talent that needs another needs it at full rank;
--   one point a level, from level 10.
-- Every pick has to be allowed at the moment it is taken, so a plan can be followed level by level.

local _, ns = ...

local Talents = {}
ns.Talents = Talents

Talents.FIRST_LEVEL = 10
Talents.PER_ROW = 5
Talents.ROWS, Talents.COLUMNS = 7, 4
local MAX_TEXT = 1000 -- a plan of 51 picks that never takes one talent twice in a row is under 500 characters

-- ------------------------------------------------------------------ the trees

local classes = {}

-- A class's trees, or nil for a class the data lacks:
--   { trees = { { name = "Beast Mastery", index = 1, talents = { talent, ... } }, ... three }, bySpell = { [19552] = talent } }
-- A talent: { name, row, column, ranks, spell, definition, tree = 1 to 3, place = its number in the tree,
--   needs = the talent it needs at full rank, or nil }. The same table every time, so talents compare with ==.
function Talents.For(class)
    local index = classes[class]
    if index == nil then
        index = false
        local data = ns.TalentData and ns.TalentData[class]
        if data then
            index = { trees = {}, bySpell = {} }
            for treeIndex, tree in ipairs(data) do
                local out = { name = tree.name, index = treeIndex, talents = {} }
                for place, raw in ipairs(tree.talents) do
                    local talent = {
                        name = raw[1], row = raw[2], column = raw[3], ranks = raw[4], spell = raw[5], definition = raw[6],
                        tree = treeIndex, place = place,
                    }
                    out.talents[place] = talent
                    index.bySpell[talent.spell] = talent
                end
                for place, raw in ipairs(tree.talents) do
                    out.talents[place].needs = raw[7] and out.talents[raw[7]] or nil
                end
                index.trees[treeIndex] = out
            end
        end
        classes[class] = index
    end
    return index or nil
end

-- The level a pick is taken at, and the picks a character of a level has.
function Talents.LevelOf(position)
    return Talents.FIRST_LEVEL - 1 + position
end

function Talents.PicksAt(level)
    return math.max(0, (level or 0) - Talents.FIRST_LEVEL + 1)
end

-- "Deadly Aspects rank 3", or "Bestial Swiftness" for a talent with one rank.
function Talents.PickText(talent, rank)
    return talent.ranks > 1 and ("%s rank %d"):format(talent.name, rank) or talent.name
end

-- ------------------------------------------------------------------ the rules

local function add(state, talent)
    state.ranks[talent] = (state.ranks[talent] or 0) + 1
    state.trees[talent.tree] = state.trees[talent.tree] + 1
    local rows = state.rows[talent.tree]
    rows[talent.row] = (rows[talent.row] or 0) + 1
    state.points = state.points + 1
end

-- What the first count picks add up to (all of them when count is left out):
--   { ranks = { [talent] = 3 }, trees = { 21, 10, 0 }, rows = { { [1] = 5, [2] = 2 }, {}, {} }, points = 31 }
function Talents.State(picks, count)
    local state = { ranks = {}, trees = { 0, 0, 0 }, rows = { {}, {}, {} }, points = 0 }
    for i = 1, math.min(count or #picks, #picks) do
        add(state, picks[i])
    end
    return state
end

local function pointsAbove(state, talent)
    local n = 0
    for row, points in pairs(state.rows[talent.tree]) do
        if row < talent.row then
            n = n + points
        end
    end
    return n
end

-- Why a point cannot go to a talent in this state, or nil when it can.
function Talents.Blocked(index, state, talent)
    if (state.ranks[talent] or 0) >= talent.ranks then
        return ("%s is at its full rank."):format(talent.name)
    end
    local need, have = Talents.PER_ROW * (talent.row - 1), pointsAbove(state, talent)
    if have < need then
        return ("%s needs %d points in the rows above it in %s (there are %d)."):format(talent.name, need,
            index.trees[talent.tree].name, have)
    end
    local needs = talent.needs
    if needs and (state.ranks[needs] or 0) < needs.ranks then
        return ("%s needs %s at its full rank first (%d of %d)."):format(talent.name, needs.name,
            state.ranks[needs] or 0, needs.ranks)
    end
    return nil
end

-- The first pick that is not allowed when its turn comes: its position and why. nil when the plan can be
-- followed from start to end.
function Talents.Check(index, picks)
    local state = Talents.State(picks, 0)
    for i, talent in ipairs(picks) do
        local why = Talents.Blocked(index, state, talent)
        if why then
            return i, why
        end
        add(state, talent)
    end
    return nil
end

-- Puts a point into a talent as pick number at (the end when left out); later picks move one level on, and
-- stay allowed, since points taken earlier never close a talent. maxPicks: the points a character of the
-- highest level has. Returns true, or false and why not.
function Talents.Add(index, picks, at, talent, maxPicks)
    if #picks >= maxPicks then
        return false, ("All %d points are spent. Right-click a talent to take a point back."):format(maxPicks)
    end
    at = math.max(1, math.min(at or #picks + 1, #picks + 1))
    local before = Talents.State(picks, at - 1)
    if (Talents.State(picks).ranks[talent] or 0) >= talent.ranks then
        if (before.ranks[talent] or 0) < talent.ranks then
            return false, ("%s gets its other ranks later in the plan."):format(talent.name)
        end
        return false, ("%s is at its full rank."):format(talent.name)
    end
    local why = Talents.Blocked(index, before, talent)
    if why then
        return false, why
    end
    table.insert(picks, at, talent)
    return true
end

-- Takes pick number at out; later picks move one level back. Refused when a later pick needs the point.
function Talents.Remove(index, picks, at)
    local talent = picks[at]
    if not talent then
        return false, "There is no talent there."
    end
    table.remove(picks, at)
    local broken = Talents.Check(index, picks)
    if broken then
        local other = picks[broken]
        table.insert(picks, at, talent)
        return false, ("Take %s (level %d) out first: it needs this point."):format(other.name,
            Talents.LevelOf(broken >= at and broken + 1 or broken))
    end
    return true
end

-- The position of the last pick of a talent among the first upTo picks, or nil.
function Talents.LastOf(picks, talent, upTo)
    for i = math.min(upTo or #picks, #picks), 1, -1 do
        if picks[i] == talent then
            return i
        end
    end
    return nil
end

-- The levels a talent's ranks are taken at, in order: { 21, 22, 23, 24, 26 }.
function Talents.LevelsOf(picks, talent)
    local out = {}
    for i, pick in ipairs(picks) do
        if pick == talent then
            out[#out + 1] = Talents.LevelOf(i)
        end
    end
    return out
end

-- ------------------------------------------------------------------ reading a plan

-- The plan as rows, picks in a row that go to one talent together:
--   { { first = 10, last = 14, talent = t, fromRank = 1, toRank = 5 }, { first = 15, last = 16, ... }, ... }
function Talents.Runs(picks)
    local runs, ranks = {}, {}
    for i, talent in ipairs(picks) do
        ranks[talent] = (ranks[talent] or 0) + 1
        local run, level = runs[#runs], Talents.LevelOf(i)
        if run and run.talent == talent then
            run.last, run.toRank = level, ranks[talent]
        else
            runs[#runs + 1] = { first = level, last = level, talent = talent, fromRank = ranks[talent], toRank = ranks[talent] }
        end
    end
    return runs
end

-- "10-14  Deadly Aspects 1-5", "20  Bestial Swiftness", "26  Unleashed Fury 5".
function Talents.RunText(run)
    local levels = run.first == run.last and tostring(run.first) or (run.first .. "-" .. run.last)
    local name = run.talent.name
    if run.talent.ranks > 1 then
        name = name .. " " .. (run.fromRank == run.toRank and tostring(run.toRank) or (run.fromRank .. "-" .. run.toRank))
    end
    return levels .. "  " .. name
end

-- "21/10/0" and the name of the tree with the most points (nil when two share the most, or none has any).
function Talents.Split(index, state)
    local best, bestName, ties = 0, nil, 0
    for i, points in ipairs(state.trees) do
        if points > best then
            best, bestName, ties = points, index.trees[i].name, 1
        elseif points == best then
            ties = ties + 1
        end
    end
    return table.concat(state.trees, "/"), (best > 0 and ties == 1) and bestName or nil
end

-- ------------------------------------------------------------------ as text

-- The text of a plan; "" for an empty one.
function Talents.Encode(picks)
    local parts, i = {}, 1
    while i <= #picks do
        local j = i
        while picks[j + 1] == picks[i] do
            j = j + 1
        end
        parts[#parts + 1] = j > i and (picks[i].spell .. "*" .. (j - i + 1)) or tostring(picks[i].spell)
        i = j + 1
    end
    return table.concat(parts, ",")
end

-- True when text has the form of a plan (it may still name talents the class lacks).
function Talents.IsText(text)
    return type(text) == "string" and #text <= MAX_TEXT and text:match("^[%d%*,]*$") ~= nil
end

-- Reads a plan's text for a class. A pick is left out when the class has no such talent or the pick is not
-- allowed when its turn comes (another class's plan, or a talent a patch changed), so what comes back can
-- always be followed. Returns the picks and how many were left out.
function Talents.Decode(class, text, maxPicks)
    local picks, leftOut = {}, 0
    local index = Talents.For(class)
    if not index or not Talents.IsText(text) then
        return picks, 0
    end
    local state = Talents.State(picks)
    for part in text:gmatch("[^,]+") do
        local spell, times = part:match("^(%d+)%*(%d+)$")
        if not spell then
            spell, times = part:match("^(%d+)$"), 1
        end
        local talent = spell and index.bySpell[tonumber(spell)]
        for _ = 1, math.max(1, math.min(tonumber(times) or 1, maxPicks)) do
            if talent and #picks < maxPicks and not Talents.Blocked(index, state, talent) then
                picks[#picks + 1] = talent
                add(state, talent)
            else
                leftOut = leftOut + 1
            end
        end
    end
    return picks, leftOut
end

-- ------------------------------------------------------------------ talent strings and links

-- The letters Wowhead's talent order has for the talents of a tree, "a" the first: no i, l or o.
local ORDER_LETTERS = "abcdefghjkmnpqrstuvwxyz"

-- The picks a Wowhead talent order stands for, or nil when it cannot be read or does not come to these ranks.
local function readOrder(index, order, ranks)
    local picks, have = {}, {}
    local tree = index.trees[1]
    for i = 1, #order do
        local c = order:sub(i, i)
        if c:match("%d") then
            tree = index.trees[tonumber(c) + 1]
            if not tree then
                return nil
            end
        else
            local place = ORDER_LETTERS:find(c:lower(), 1, true)
            local talent = place and tree.talents[place]
            if not talent then
                return nil
            end
            local times = c:match("%u") and talent.ranks - (have[talent] or 0) or 1
            have[talent] = (have[talent] or 0) + times
            if times < 1 or have[talent] > talent.ranks then
                return nil
            end
            for _ = 1, times do
                picks[#picks + 1] = talent
            end
        end
    end
    for talent, rank in pairs(ranks) do
        if have[talent] ~= rank then
            return nil
        end
    end
    for talent in pairs(have) do
        if not ranks[talent] then
            return nil
        end
    end
    return picks
end

-- Reads a talent string or a talent calculator link for a class:
--   2500052300030150330125--053500031003001
--       The string the WoWSims simulators use, and the last part of Wowhead's Classic talent calculator links:
--       a digit for each talent's points, each tree row by row and left to right, a "-" between the trees,
--       zeros at the end left off. It has no order.
--   https://www.wowhead.com/forever/talent-calc/paladin/vgakgd-05322102313001531-05233300201_t0/2BEddJ1BCDfHjjkMjqRSet2Cfmffd1e
--   [talent=paladin/vgakgd-05322102313001531-05233300201_t0/2BEddJ1BCDfHjjkMjqRSet2Cfmffd1e]
--       Wowhead's Forever talent calculator, worked out from this link (the user's, 2026-12-13) and the build
--       it shows. The same digits, with letters in front of the first tree's (what they and the "_t0" hold
--       is not known; both are skipped). Then, after a "/", the order the points are taken in: a digit
--       chooses a tree (0, 1 or 2); a small letter is one point in a talent of that tree (a its first, b its
--       second, without i, l and o); a capital letter is every rank the talent still lacks.
-- A link that names a class has to name this one. Returns
--   { ranks = { [talent] = 3 }, points = 51, order = the picks in the link's order (nil without one, or with
--     one that cannot be read or comes to other ranks), hadOrder = the link had an order }
-- or nil and why not.
function Talents.Read(class, text)
    local index = Talents.For(class)
    if not index then
        return nil, "There are no talent trees for that class."
    end
    text = tostring(text or ""):gsub("%s", ""):gsub("[%?#].*$", "")
    if text == "" then
        return nil, "Paste a talent string or a talent calculator link first."
    end
    local className = ns.CLASS_NAMES[class] or class
    -- The part with the digits is the first one, between "/"s, that is digits and "-" after any letters; the
    -- part before it may name the class and the part after it is the order.
    local parts = {}
    for part in text:gmatch("[^/]+") do
        parts[#parts + 1] = part
    end
    local body, order
    for i, part in ipairs(parts) do
        local trees = part:gsub("_.*$", ""):gsub("%]$", "")
        if trees:match("^%a*[%d%-]+$") and trees:match("%d") then
            body, order = trees:gsub("^%a+", ""), (parts[i + 1] or ""):match("^%w*")
            local slug = (parts[i - 1] or ""):match("([%a%-]+)$")
            local linked = slug and slug:gsub("%-", ""):upper()
            if linked and linked ~= class and ns.CLASS_NAMES[linked] then
                return nil, ("That link is for a %s, and this list is for a %s."):format(ns.CLASS_NAMES[linked], className)
            end
            break
        end
    end
    if not body then
        return nil, "That is not a talent string or a talent calculator link. A talent string looks like 55003-0550531: a digit for each talent, and a - between the trees."
    end
    local ranks, points, treeIndex = {}, 0, 0
    for digits in (body .. "-"):gmatch("(%d*)%-") do
        treeIndex = treeIndex + 1
        local tree = index.trees[treeIndex]
        if not tree and digits ~= "" then
            return nil, ("That has more than three trees, so it does not fit a %s."):format(className)
        end
        for place = 1, #digits do
            local rank, talent = tonumber(digits:sub(place, place)), tree.talents[place]
            if not talent or rank > talent.ranks then
                return nil, ("That does not fit a %s's %s tree. Is it for another class, or an older version of the game?"):format(
                    className, tree.name)
            end
            if rank > 0 then
                ranks[talent] = rank
                points = points + rank
            end
        end
    end
    if points == 0 then
        return nil, "There are no talent points in that."
    end
    return { ranks = ranks, points = points, order = order ~= "" and readOrder(index, order, ranks) or nil, hadOrder = order ~= "" }
end

-- ------------------------------------------------------------------ the character's own talents

-- A plan with these ranks ({ [talent] = 3 }) in an order that can be followed: the tree with the most points
-- first, each tree from its top row down, a talent before the one beside it that needs it. Returns the picks
-- and how many points did not fit the rules (none, for ranks a character really has).
function Talents.InOrder(index, ranks, maxPicks)
    local trees = {}
    for i, tree in ipairs(index.trees) do
        local points = 0
        for _, talent in ipairs(tree.talents) do
            points = points + (ranks[talent] or 0)
        end
        trees[i] = { tree = tree, points = points }
    end
    table.sort(trees, function(a, b)
        if a.points ~= b.points then
            return a.points > b.points
        end
        return a.tree.index < b.tree.index
    end)
    local picks, leftOut = {}, 0
    local state = Talents.State(picks)
    for _, entry in ipairs(trees) do
        local waiting = {}
        for _, talent in ipairs(entry.tree.talents) do
            for _ = 1, math.min(ranks[talent] or 0, talent.ranks) do
                waiting[#waiting + 1] = talent
            end
        end
        -- Row by row, left to right; a pick that has to wait for the talent beside it goes round again.
        local moved = true
        while #waiting > 0 and moved do
            moved = false
            local still = {}
            for _, talent in ipairs(waiting) do
                if #picks < maxPicks and not Talents.Blocked(index, state, talent) then
                    picks[#picks + 1] = talent
                    add(state, talent)
                    moved = true
                else
                    still[#still + 1] = talent
                end
            end
            waiting = still
        end
        leftOut = leftOut + #waiting
    end
    return picks, leftOut
end

local function readRanks(index)
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    if not config or not config.treeIDs then
        return nil
    end
    local byDefinition = {}
    for _, tree in ipairs(index.trees) do
        for _, talent in ipairs(tree.talents) do
            byDefinition[talent.definition] = talent
        end
    end
    local ranks, found = {}, 0
    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            local entryIDs = node and node.entryIDs or {}
            -- A node that offers a choice has its points in the chosen talent only.
            local chosen = #entryIDs > 1 and node.activeEntry and node.activeEntry.entryID
            for _, entryID in ipairs(entryIDs) do
                local entry = C_Traits.GetEntryInfo(configID, entryID)
                local definition = entry and entry.definitionID
                local talent = definition and byDefinition[definition]
                if not talent and definition and C_Traits.GetDefinitionInfo then
                    local info = C_Traits.GetDefinitionInfo(definition)
                    talent = info and info.spellID and index.bySpell[info.spellID]
                end
                if talent then
                    found = found + 1
                    local rank = (#entryIDs == 1 or chosen == entryID) and (node.ranksPurchased or node.activeRank) or 0
                    if rank > 0 then
                        ranks[talent] = math.min(rank, talent.ranks)
                    end
                end
            end
        end
    end
    return found > 0 and ranks or nil
end

-- The character's own talents as a plan for its class, or nil and why not. The game says which talents have
-- points, not the order they were taken in, so the order is Talents.InOrder's.
function Talents.OfCharacter(class, maxPicks)
    local index = Talents.For(class)
    if not index then
        return nil, "There are no talent trees for that class."
    end
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
            and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and C_Traits.GetEntryInfo) then
        return nil, "This game version does not let an addon read talents."
    end
    -- The game keeps some values from addons at times (in combat, say); reading one is an error.
    local ok, ranks = pcall(readRanks, index)
    if not ok or not ranks then
        return nil, "The game did not give this character's talents. Open the talent window once, then try again."
    end
    return Talents.InOrder(index, ranks, maxPicks)
end
