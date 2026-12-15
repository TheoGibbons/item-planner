-- Tests for talent plans (Core/Talents.lua, Core/TalentData.lua, the talents window, a plan on a gear list and
-- in a shared list's text), run outside the game by Addon/tests/run.py with ui_stubs.lua, in a fresh game of
-- their own. Called with (ns, T, check). The pretend character is Iva, a level 19 Alliance warrior.
--
-- The example plan is the hunter build order the user showed from Wowhead's talent calculator on 2026-12-13
-- (Beast Mastery 31, Marksmanship 16, Survival 4), which takes Summon Hawk and Bestial Wrath at the first
-- level the rules allow.

local ns, T, check = ...
local UI, Lists, Profile, Talents, Share = ns.UI, ns.Lists, ns.Profile, ns.Talents, ns.Share

local PLAN = "19552*5,1223755*2,19583*3,19596,19616*4,1293241,19616,19598*3,19577,19590*2,19598*2,19621*5,19574,"
    .. "19426*5,1223984*5,1310661*3,415405*2,1299346,24293*4"
local MAX = 51

local function plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function names(picks)
    local out = {}
    for i, t in ipairs(picks) do out[i] = t.name end
    return out
end

-- ------------------------------------------------------------------ the trees
local hunter = Talents.For("HUNTER")
check("a class has three trees", { #hunter.trees, hunter.trees[1].name, hunter.trees[2].name, hunter.trees[3].name },
    { 3, "Beast Mastery", "Marksmanship", "Survival" })
check("a class the data lacks", Talents.For("MONK"), nil)
check("the same tables every time", Talents.For("HUNTER") == hunter, true)
local function talent(name, index)
    for _, tree in ipairs((index or hunter).trees) do
        for _, t in ipairs(tree.talents) do
            if t.name == name then return t end
        end
    end
    error("no talent " .. name)
end
local wrath = talent("Bestial Wrath")
check("a talent", { wrath.row, wrath.column, wrath.ranks, wrath.spell, wrath.tree, wrath.needs.name }, { 7, 2, 1, 19574, 1, "Intimidation" })
check("found by its spell", hunter.bySpell[19574] == wrath, true)

local shapes = { classes = 0, talents = 0, odd = {} }
for _, class in ipairs(ns.CLASS_ORDER) do
    local index = Talents.For(class)
    shapes.classes = shapes.classes + (index and #index.trees == 3 and 1 or 0)
    for _, tree in ipairs(index and index.trees or {}) do
        for _, t in ipairs(tree.talents) do
            shapes.talents = shapes.talents + 1
            local needs = t.needs
            local straight = not needs or (needs.tree == t.tree and ((needs.column == t.column and needs.row < t.row)
                or (needs.row == t.row and needs.column < t.column)))
            if not straight or t.row > Talents.ROWS or t.column > Talents.COLUMNS or t.ranks < 1 or t.ranks > 5 then
                shapes.odd[#shapes.odd + 1] = class .. " " .. t.name
            end
        end
    end
end
check("every class has trees the window can draw: a needed talent is straight above or to the left",
    { shapes.classes, shapes.talents > 400, shapes.odd }, { 9, true, {} })

-- ------------------------------------------------------------------ reading and writing a plan
local picks, leftOut = Talents.Decode("HUNTER", PLAN, MAX)
check("the example plan can be followed from 10 to 60", { #picks, leftOut, Talents.Check(hunter, picks) }, { 51, 0 })
check("and writes back as it was", Talents.Encode(picks), PLAN)
check("levels", { Talents.LevelOf(1), Talents.LevelOf(51), Talents.PicksAt(9), Talents.PicksAt(10), Talents.PicksAt(60) }, { 10, 60, 0, 1, 51 })
local function split(count)
    return { Talents.Split(hunter, Talents.State(picks, count)) }
end
check("the split at 60", split(), { "31/16/4", "Beast Mastery" })
check("the split at 40 and at 50", { split(Talents.PicksAt(40))[1], split(Talents.PicksAt(50))[1] }, { "31/0/0", "31/10/0" })
check("no main tree when two share the most", { Talents.Split(hunter, { trees = { 5, 5, 0 } }) }, { "5/5/0" })
check("nor when nothing is spent", { Talents.Split(hunter, { trees = { 0, 0, 0 } }) }, { "0/0/0" })

local runs = Talents.Runs(picks)
check("51 picks fold into 19 rows", #runs, 19)
check("a row of ranks", Talents.RunText(runs[1]), "10-14  Deadly Aspects 1-5")
check("a talent with one rank", Talents.RunText(runs[4]), "20  Bestial Swiftness")
check("one rank of several", { Talents.RunText(runs[5]), Talents.RunText(runs[7]) }, { "21-24  Unleashed Fury 1-4", "26  Unleashed Fury 5" })
check("the last row", Talents.RunText(runs[19]), "57-60  Improved Tracking 1-4")
check("the levels of a talent's ranks", Talents.LevelsOf(picks, talent("Unleashed Fury")), { 21, 22, 23, 24, 26 })
check("pick text", { Talents.PickText(talent("Ferocity"), 4), Talents.PickText(wrath, 1) }, { "Ferocity rank 4", "Bestial Wrath" })
check("the last pick of a talent up to a level", { Talents.LastOf(picks, talent("Ferocity")), Talents.LastOf(picks, talent("Ferocity"), 22),
    Talents.LastOf(picks, talent("Ferocity"), 10) }, { 25, 20 })

check("another class's plan reads as none", { #Talents.Decode("MAGE", PLAN, MAX), select(2, Talents.Decode("MAGE", PLAN, MAX)) }, { 0, 51 })
check("a talent before its row is open is left out", { #Talents.Decode("HUNTER", "19574", MAX), select(2, Talents.Decode("HUNTER", "19574", MAX)) }, { 0, 1 })
check("ranks a talent does not have are left out", { #Talents.Decode("HUNTER", "19552*9", MAX), select(2, Talents.Decode("HUNTER", "19552*9", MAX)) }, { 5, 4 })
check("a huge count does not run away", { #Talents.Decode("HUNTER", "19552*999999999", MAX), select(2, Talents.Decode("HUNTER", "19552*999999999", MAX)) }, { 5, 46 })
check("no more picks than a level 60 has", #Talents.Decode("HUNTER", PLAN .. ",24293", MAX), 51)
check("text that is no plan", { Talents.IsText("19552*5"), Talents.IsText(""), Talents.IsText("19552*5;x"), Talents.IsText(nil), Talents.IsText(("1,"):rep(600)),
    #Talents.Decode("HUNTER", "print(1)", MAX), #Talents.Decode("HUNTER", nil, MAX) }, { true, true, false, false, false, 0, 0 })
check("an empty plan is empty text", Talents.Encode({}), "")

-- ------------------------------------------------------------------ the rules
local none = Talents.State({}, 0)
check("row 2 needs 5 points above it", Talents.Blocked(hunter, none, talent("Focused Fire")),
    "Focused Fire needs 5 points in the rows above it in Beast Mastery (there are 0).")
check("row 1 is open", Talents.Blocked(hunter, none, talent("Deadly Aspects")), nil)
check("points in another tree do not count", Talents.Blocked(hunter, Talents.State(picks, 5), talent("Improved Stings")),
    "Improved Stings needs 5 points in the rows above it in Marksmanship (there are 0).")
check("a full talent", Talents.Blocked(hunter, Talents.State(picks, 5), talent("Deadly Aspects")), "Deadly Aspects is at its full rank.")
-- 20 points above row 5, but Bestial Swiftness left out: Intimidation needs it.
local noSwift = Talents.Decode("HUNTER", "19552*5,19583*5,1223755*2,19616*5,19598*3", MAX)
check("a needed talent", { #noSwift, Talents.Blocked(hunter, Talents.State(noSwift), talent("Intimidation")) },
    { 20, "Intimidation needs Bestial Swiftness at its full rank first (0 of 1)." })
check("nine points above are not ten", Talents.Blocked(hunter, Talents.State((Talents.Decode("HUNTER", "19552*5,19583*4", MAX))), talent("Bestial Swiftness")),
    "Bestial Swiftness needs 10 points in the rows above it in Beast Mastery (there are 9).")

local work = Talents.Decode("HUNTER", "19552*5,1223755*2", MAX)
check("a point at the end", { Talents.Add(hunter, work, nil, talent("Endurance Training"), MAX), #work, work[8].name }, { true, 8, "Endurance Training" })
check("a point in the middle moves the later ones on", { Talents.Add(hunter, work, 3, talent("Endurance Training"), MAX), names(work) },
    { true, { "Deadly Aspects", "Deadly Aspects", "Endurance Training", "Deadly Aspects", "Deadly Aspects", "Deadly Aspects", "Focused Fire", "Focused Fire", "Endurance Training" } })
check("not where its row is still closed", { Talents.Add(hunter, work, 2, talent("Focused Fire"), MAX) },
    { false, "Focused Fire gets its other ranks later in the plan." })
check("nor a talent that is not open yet at that level", { Talents.Add(hunter, work, 2, talent("Pathfinding"), MAX) },
    { false, "Pathfinding needs 10 points in the rows above it in Beast Mastery (there are 1)." })
check("a full talent takes no more", { Talents.Add(hunter, work, nil, talent("Deadly Aspects"), MAX) }, { false, "Deadly Aspects is at its full rank." })
check("the plan stays one that can be followed", { #work, Talents.Check(hunter, work) }, { 9 })
check("no more points than there are levels", { Talents.Add(hunter, work, nil, talent("Endurance Training"), 9) },
    { false, "All 9 points are spent. Right-click a talent to take a point back." })
-- Six points in row 1 now, so one of them can go; the next cannot.
check("a point no later talent needs comes out of the middle", { Talents.Remove(hunter, work, 1), #work, Talents.Check(hunter, work) }, { true, 8 })
check("a point a later talent needs stays", { select(2, Talents.Remove(hunter, work, 1)), #work },
    { "Take Focused Fire (level 15) out first: it needs this point.", 8 })
check("the last point comes out", { Talents.Remove(hunter, work, 8), #work }, { true, 7 })
check("nothing there", { Talents.Remove(hunter, work, 30) }, { false, "There is no talent there." })
check("a plan with a pick out of turn", { Talents.Check(hunter, { talent("Deadly Aspects"), talent("Focused Fire") }) },
    { 2, "Focused Fire needs 5 points in the rows above it in Beast Mastery (there are 1)." })

-- ------------------------------------------------------------------ an order for ranks without one
local ranks = Talents.State(picks).ranks
local ordered, unfit = Talents.InOrder(hunter, ranks, MAX)
check("ranks alone get an order that can be followed", { #ordered, unfit, Talents.Check(hunter, ordered) }, { 51, 0 })
check("with the same ranks", Talents.Split(hunter, Talents.State(ordered)), "31/16/4")
check("the biggest tree first, from the top row down", { ordered[1].name, ordered[6].name, ordered[31].name, ordered[32].tree, ordered[48].tree },
    { "Deadly Aspects", "Endurance Training", "Bestial Wrath", 2, 3 })
-- Paladin Holy has a talent that needs the one on its right; the order takes that one first.
local paladin = Talents.For("PALADIN")
local beside
for _, t in ipairs(paladin.trees[1].talents) do
    if t.needs and t.needs.row == t.row then beside = t end
end
check("the sample data has a talent that needs the one beside it", beside ~= nil, true)
if beside then
    local want = {}
    for _, t in ipairs(paladin.trees[1].talents) do
        if t.row < beside.row then want[t] = t.ranks end
    end
    want[beside], want[beside.needs] = 1, beside.needs.ranks
    local order, left = Talents.InOrder(paladin, want, MAX)
    check("a talent after the one beside it that it needs", { left, Talents.Check(paladin, order),
        Talents.LastOf(order, beside.needs) < Talents.LastOf(order, beside) }, { 0, nil, true })
end

-- ------------------------------------------------------------------ talent strings and links
-- The simulator's string: a digit a talent, a "-" between the trees. The example plan as one:
local DIGITS = "5320001505101251-0053052001-4"
local read = Talents.Read("HUNTER", DIGITS)
check("a talent string gives the ranks and no order", { read.points, read.order, read.hadOrder, Talents.Split(hunter, Talents.State((Talents.InOrder(hunter, read.ranks, MAX)))) },
    { 51, nil, false, "31/16/4", "Beast Mastery" })
check("the same ranks as the example plan", (function()
    local want = Talents.State(picks).ranks
    for t, rank in pairs(read.ranks) do if want[t] ~= rank then return t.name end end
    for t in pairs(want) do if not read.ranks[t] then return t.name end end
    return true
end)(), true)
check("as the end of a link, with spaces and a query", Talents.Read("HUNTER", " https://www.wowhead.com/classic/talent-calc/hunter/" .. DIGITS .. "?x=1#top ").points, 51)
check("an empty middle tree", { Talents.Split(hunter, { trees = { 0, 0, 0 } }), Talents.Read("HUNTER", "5--4").points }, { "0/0/0", 9 })
local function why(class, text)
    return select(2, Talents.Read(class, text))
end
check("a link for another class", why("MAGE", "https://www.wowhead.com/classic/talent-calc/hunter/" .. DIGITS), "That link is for a Hunter, and this list is for a Mage.")
check("a string that does not fit the class", why("HUNTER", "9"), "That does not fit a Hunter's Beast Mastery tree. Is it for another class, or an older version of the game?")
check("more talents than a tree has", why("HUNTER", "5-" .. ("1"):rep(17)), "That does not fit a Hunter's Marksmanship tree. Is it for another class, or an older version of the game?")
check("four trees", why("HUNTER", "5-3-5-5"), "That has more than three trees, so it does not fit a Hunter.")
check("no points", why("HUNTER", "000-0"), "There are no talent points in that.")
check("nothing pasted", why("HUNTER", "  "), "Paste a talent string or a talent calculator link first.")
check("not a talent string", why("HUNTER", "hello there"),
    "That is not a talent string or a talent calculator link. A talent string looks like 55003-0550531: a digit for each talent, and a - between the trees.")
check("a link with no talents in it", why("HUNTER", "https://www.wowhead.com/forever/talent-calc/hunter") ~= nil, true)

-- Wowhead's Forever talent calculator: the link the user gave on 2026-12-13, a paladin with 32 points in
-- Protection and 19 in Retribution, with its order. Its first five rows are what the user had clicked into the
-- talents window from the same build.
local WOWHEAD = "vgakgd-05322102313001531-05233300201_t0/2BEddJ1BCDfHjjkMjqRSet2Cfmffd1e"
local paladinIndex = Talents.For("PALADIN")
for name, link in pairs({ link = "https://www.wowhead.com/forever/talent-calc/paladin/" .. WOWHEAD,
    embed = "https://www.wowhead.com/forever/talent-calc/embed/paladin/" .. WOWHEAD, markup = "[talent=paladin/" .. WOWHEAD .. "]", bare = WOWHEAD }) do
    local got = Talents.Read("PALADIN", link)
    check("a Wowhead " .. name .. ": 51 points with an order the rules allow", { got.points, got.order and #got.order, got.hadOrder, got.order and Talents.Check(paladinIndex, got.order),
        got.order and Talents.Split(paladinIndex, Talents.State(got.order)) }, { 51, 51, true, nil, "0/32/19" })
end
local ordered = Talents.Read("PALADIN", "[talent=paladin/" .. WOWHEAD .. "]").order
local rowTexts = {}
for i, run in ipairs(Talents.Runs(ordered)) do rowTexts[i] = Talents.RunText(run) end
check("the link's order, row by row", rowTexts, {
    "10-14  Benediction 1-5", "15-17  Sanctified Judgement 1-3", "18-19  Conviction 1-2", "20-21  Pursuit of Justice 1-2", "22-26  Redoubt 1-5",
    "27-29  Precision 1-3", "30-31  Guardian's Favor 1-2", "32  Templar's Bulwark", "33-34  Shield Specialization 1-2", "35-36  Toughness 1-2",
    "37  Swift Judgement", "38-40  Improved Righteous Fury 1-3", "41  Toughness 3", "42  Holy Shield", "43-47  Reckoning 1-5", "48-50  Iron Creed 1-3",
    "51  Sacred Duty 1", "52  Shieldsworn", "53-54  Improved Judgement 1-2", "55  Vindication 1", "56  Sacred Arbiter", "57-58  Vindication 2-3",
    "59  Conviction 3", "60  Sacred Duty 2" })
check("a Wowhead link for another class", why("HUNTER", "https://www.wowhead.com/forever/talent-calc/paladin/" .. WOWHEAD), "That link is for a Paladin, and this list is for a Hunter.")
local function orderOf(text)
    local got = Talents.Read("PALADIN", text)
    return { got.points, got.order and #got.order or "none", got.hadOrder }
end
check("an order that comes to other ranks is not used", orderOf("vgakgd-05322102313001531-05233300201_t0/2BEddJ"), { 51, "none", true })
check("nor one with a letter the trees do not have", orderOf("vgakgd-05322102313001531-05233300201_t0/2BEddJ1BCDfHjjkMjqRSet2Cfmffd1z"), { 51, "none", true })
check("nor one for a fourth tree", orderOf("vgakgd-05322102313001531-05233300201_t0/3B"), { 51, "none", true })
check("without an order", orderOf("vgakgd-05322102313001531-05233300201_t0"), { 51, "none", false })
check("a capital letter is the ranks a talent still lacks", (function()
    local got = Talents.Read("PALADIN", "-05/1bB")
    return { got.points, got.order and #got.order }
end)(), { 5, 5 })
check("a capital on a full talent is no order", orderOf("-05/1BB")[2], "none")
check("letters without a tree are the first tree's", (function()
    local got = Talents.Read("PALADIN", "05/B")
    return { got.points, got.order and got.order[1].name }
end)(), { 5, "Divine Strength" })

-- ------------------------------------------------------------------ the character's own talents
local warrior = Talents.For("WARRIOR")
local function w(name) return talent(name, warrior) end
check("no way to read talents in this game version", { Talents.OfCharacter("WARRIOR", MAX) }, { nil, "This game version does not let an addon read talents." })
-- A pretend game: one tree, a node per talent. The game knows a talent by its definition; one node here has a
-- definition the data lacks, and is found by its spell.
local game = { ranks = {} }
local function install()
    local nodes, entries = {}, {}
    for _, tree in ipairs(warrior.trees) do
        for _, t in ipairs(tree.talents) do
            local id = #nodes + 1
            nodes[id] = t
            entries[id + 1000] = t
        end
    end
    C_ClassTalents = { GetActiveConfigID = function() return game.config end }
    C_Traits = {
        GetConfigInfo = function(id) return id == 77 and { treeIDs = { 5 } } or nil end,
        GetTreeNodes = function(tree) local out = {} for id in ipairs(tree == 5 and nodes or {}) do out[id] = id end return out end,
        GetNodeInfo = function(_, node)
            if game.fail then error("secret value") end
            local t = nodes[node]
            return { entryIDs = { node + 1000 }, ranksPurchased = game.ranks[t.name] or 0, activeRank = game.ranks[t.name] or 0 }
        end,
        GetEntryInfo = function(_, entry)
            local t = entries[entry]
            return { definitionID = t.name == "Deflection" and 999999 or t.definition }
        end,
        GetDefinitionInfo = function(definition) return definition == 999999 and { spellID = w("Deflection").spell } or nil end,
    }
end
install()
check("no talents given yet", { Talents.OfCharacter("WARRIOR", MAX) },
    { nil, "The game did not give this character's talents. Open the talent window once, then try again." })
game.config = 77
check("a character with no points", { #Talents.OfCharacter("WARRIOR", MAX) }, { 0 })
game.ranks = { ["Improved Heroic Strike"] = 3, Deflection = 2, ["Improved Charge"] = 2, Cruelty = 5 }
local mine = Talents.OfCharacter("WARRIOR", MAX)
check("the character's talents as a plan", { #mine, Talents.Check(warrior, mine), Talents.Split(warrior, Talents.State(mine)) }, { 12, nil, "7/5/0", "Arms" })
check("in an order that can be followed", Talents.Encode(mine), ("%d*3,%d*2,%d*2,%d*5"):format(w("Improved Heroic Strike").spell, w("Deflection").spell,
    w("Improved Charge").spell, w("Cruelty").spell))
game.fail = true
check("a value the game keeps back", { Talents.OfCharacter("WARRIOR", MAX) },
    { nil, "The game did not give this character's talents. Open the talent window once, then try again." })
game.fail = nil
check("no trees for the class", { Talents.OfCharacter("MONK", MAX) }, { nil, "There are no talent trees for that class." })

-- ------------------------------------------------------------------ a plan on a gear list
T.fire("PLAYER_LOGIN")
SlashCmdList.ITEMPLANNER("")
local data = ns.data
check("talents: window open, data loaded", data ~= nil, true)
local id = Lists.Create("60 BM")
local list = Lists.Get(id)
Profile.Set("class", "HUNTER", id)
Profile.Set("level", 60, id)
check("a new list has no plan", { list.talents, #Lists.Talents(list) }, { nil, 0 })
Lists.SetTalents(list, picks)
check("the plan is kept as text", list.talents, PLAN)
check("and read back", { #Lists.Talents(list), select(2, Lists.Talents(list)) }, { 51, 0 })
Profile.Set("class", "MAGE", id)
check("for another class it reads as no plan, and is kept", { #Lists.Talents(list), select(2, Lists.Talents(list)), list.talents }, { 0, 51, PLAN })
Profile.Set("class", "HUNTER", id)
check("back with the class", #Lists.Talents(list), 51)
local copyID = Lists.Copy(id, "60 BM copy")
check("a copy has the plan", Lists.Get(copyID).talents, PLAN)
Lists.Delete(copyID)
Lists.SetTalents(list, {})
check("an empty plan is no plan", list.talents, nil)

-- ------------------------------------------------------------------ in a shared list's text
Lists.SetTalents(list, picks)
local text = Share.Encode(list)
local plan = Share.Decode(text, data)
check("a shared list carries the plan", { plan.talents, plan.talentPoints, plan.talentsLeftOut }, { PLAN, 51, 0 })
local importedID, message = Share.Import(plan, "both")
check("and the import has it", { Lists.Get(importedID).talents, message:find("It has a talent plan of 51 points.", 1, true) ~= nil }, { PLAN, true })
Lists.Delete(importedID)
Profile.Set("class", "MAGE", id)
check("a plan left from another class is not passed on", Share.Decode(Share.Encode(list), data).talents, nil)
Profile.Set("class", "HUNTER", id)
local function lines(body)
    return Share.Wrap("name=Shared\nclass=HUNTER\nlevel=60\nfaction=1\n" .. body)
end
check("talents that are no plan are refused", { Share.Decode(lines("talents=19552*5;os.exit()"), data) }, { nil, "The list's talents cannot be read." })
plan = Share.Decode(lines("talents=19552*5,19574,424242*2"), data)
check("points that do not fit are left out", { plan.talents, plan.talentPoints, plan.talentsLeftOut }, { "19552*5", 5, 3 })
check("and the import says so", select(2, Share.Import(plan, "both")):find("Left out 3 talent points that do not fit this version's talent trees.", 1, true) ~= nil, true)
Lists.Delete(Lists.Named("Shared"))
plan = Share.Decode(lines("talents=424242"), data)
check("a plan with nothing left is no plan", { plan.talents, plan.talentPoints, plan.talentsLeftOut }, { nil, 0, 1 })
check("a list without talents", { Share.Decode(lines("head=12640"), data).talents, Share.Decode(lines("head=12640"), data).talentPoints }, { nil, 0 })
Lists.SetTalents(list, {})
Lists.Select(id)

-- ------------------------------------------------------------------ the gear list window
UI.List.Show()
local L, W = UI.List, UI.Talents
check("the gear list window has a Talents button", { L.talentsButton:GetText(), L.talentsButton:IsEnabled(), L.talentsText:GetText() },
    { "Talents", true, "No talents planned" })
L.talentsButton:Click()
check("it opens the talents window for the list", { W.frame:IsShown(), W.frame._title }, { true, "Talents: 60 BM" })
check("the three trees, with no points", { plain(W.headers[1]:GetText()), plain(W.headers[2]:GetText()), plain(W.headers[3]:GetText()) },
    { "Beast Mastery  0", "Marksmanship  0", "Survival  0" })
local function shownButtons(tree)
    local n = 0
    for _, b in ipairs(W.buttons[tree]) do
        if b:IsShown() and b.talent then n = n + 1 end
    end
    return n
end
local function shownLines()
    local n = 0
    for _, line in ipairs(W.lines) do
        if line:IsShown() then n = n + 1 end
    end
    return n
end
check("a button per talent, a line per needed talent", { shownButtons(1), shownButtons(2), shownButtons(3), shownLines() }, { 16, 16, 18, 8 })
local function button(name)
    for tree = 1, 3 do
        for _, b in ipairs(W.buttons[tree]) do
            if b.talent and b.talent.name == name and b:IsShown() then return b end
        end
    end
    error("no button for " .. name)
end
local function level()
    return (select(2, W.Plan()))
end
check("an empty plan opens before the first point", { level(), W.slider:GetValue(), W.levelText:GetText(), W.pickText:GetText() },
    { 9, 9, "Level 9: 0 of 0 planned points", "No talents planned yet. Left-click a talent to plan level 10's point." })
check("nothing to clear, and not this character's class", { W.clear:IsEnabled(), W.useMine:IsEnabled(), W.useMineTip },
    { false, false, "This list is for a Hunter, and your character is not one." })

-- Clicking talents: each left click is the next level's point.
local aspects = button("Deadly Aspects")
-- In colour: a talent that can take a point now. Grey: one whose row is closed or that needs another first.
local function look(name)
    local b = button(name)
    return { not b.icon._desaturated, b.icon._alpha, b.rank:GetText(), b.rank._textColor, b.coming:GetText() }
end
local GOLD, GREEN, GREY = { 1, 0.82, 0 }, { 0.1, 1, 0.1 }, { 0.6, 0.6, 0.6 }
check("a talent that can take a point is in colour, with a green rank", look("Deadly Aspects"), { true, 1, "0/5", GREEN, "" })
check("one whose row is closed is grey", look("Focused Fire"), { false, 0.6, "0/2", GREY, "" })
check("no ring before the first point", aspects.ring:IsShown(), false)
aspects:Click()
check("the first click is level 10's point", { level(), W.slider:GetValue(), aspects.rank:GetText(), aspects.icon._desaturated, aspects.ring:IsShown(), list.talents },
    { 10, 10, "1/5", false, true, "19552" })
check("the line under the slider", W.pickText:GetText(), "Level 10: Deadly Aspects rank 1. Left-click a talent to plan level 11's point.")
check("the gear list window follows", L.talentsText:GetText(), "1/0/0 at level 60, Beast Mastery")
check("four points do not open row 2", { look("Deadly Aspects"), look("Focused Fire")[1] }, { { true, 1, "1/5", GREEN, "" }, false })
check("the tree's header counts", plain(W.headers[1]:GetText()), "Beast Mastery  1")
for _ = 1, 4 do aspects:Click() end
check("five clicks fill it, and a full talent's rank is gold", { level(), aspects.rank:GetText(), aspects.rank._textColor, list.talents },
    { 14, "5/5", { 1, 0.82, 0 }, "19552*5" })
check("the fifth point opens row 2, and row 3 stays closed", { look("Focused Fire"), look("Pathfinding")[1], look("Hawk Eye")[1], look("Improved Stings")[1] },
    { { true, 1, "0/2", GREEN, "" }, false, true, false })
aspects:Click()
check("a sixth is refused, in red", { W.status:GetText(), W.status._textColor, level(), list.talents },
    { "Deadly Aspects is at its full rank.", { 1, 0.4, 0.4 }, 14, "19552*5" })
button("Bestial Wrath"):Click()
check("a talent whose row is closed is refused", W.status:GetText(), "Bestial Wrath needs 30 points in the rows above it in Beast Mastery (there are 5).")
button("Focused Fire"):Click()
check("a row 2 talent after five points", { level(), W.status:GetText(), list.talents }, { 15, "", "19552*5,1223755" })
check("one row of the order for each run", { #W.runs, W.rows[1].text:GetText(), W.rows[2].text:GetText(), W.rows[2]:IsShown(), W.rows[3] == nil },
    { 2, "10-14  Deadly Aspects 1-5", "15  Focused Fire 1", true, true })

-- A right click takes the talent's last point back and steps the slider back.
button("Focused Fire"):Click("RightButton")
check("a right click takes it back", { level(), list.talents, #W.runs, W.rows[2]:IsShown() }, { 14, "19552*5", 1, false })
button("Focused Fire"):Click("RightButton")
check("nothing to take back", { level(), list.talents }, { 14, "19552*5" })

-- The whole example plan, saved from elsewhere (an import, say): the window reads it again.
Lists.SetTalents(list, picks)
L.Refresh()
check("a plan changed elsewhere is read again", { #(W.Plan()), level(), #W.runs }, { 51, 14, 19 })
W.SetLevel(60)
check("the build at 60", { plain(W.headers[1]:GetText()), plain(W.headers[2]:GetText()), plain(W.headers[3]:GetText()), W.levelText:GetText() },
    { "Beast Mastery  31", "Marksmanship  16", "Survival  4", "Level 60: 51 of 51 planned points" })
check("the last pick, and no point left", W.pickText:GetText(), "Level 60: Improved Tracking rank 4.")
check("level 60's talent is ringed", { button("Improved Tracking").ring:IsShown(), button("Bestial Wrath").ring:IsShown(), button("Improved Tracking").rank:GetText() },
    { true, false, "4/5" })
check("the buttons at the ends", { W.plus:IsEnabled(), W.minus:IsEnabled() }, { false, true })

-- The slider: the trees show the build at its level.
W.slider:SetValue(25)
check("dragging the slider moves the level", { level(), W.levelText:GetText() }, { 25, "Level 25: 16 of 51 planned points" })
check("the build at 25", { plain(W.headers[1]:GetText()), plain(W.headers[2]:GetText()), button("Unleashed Fury").rank:GetText(), button("Summon Hawk").ring:IsShown() },
    { "Beast Mastery  16", "Marksmanship  0", "4/5", true })
check("a talent with a point to come shows that point's level in its corner", { look("Ferocity"), look("Bestial Wrath"), look("Lethal Attacks"), look("Improved Tracking") },
    { { true, 1, "0/5", GREEN, "27" }, { false, 0.6, "0/1", GREY, "40" }, { true, 1, "0/5", GREEN, "41" }, { true, 1, "0/5", GREEN, "57" } })
check("so does one with ranks already", look("Unleashed Fury"), { true, 1, "4/5", GREEN, "26" })
check("a full one has a gold rank and nothing to come", look("Deadly Aspects"), { true, 1, "5/5", GOLD, "" })
check("one that is not in the plan: in colour when its row is open, grey when not", { look("Pathfinding"), look("Spirit Bond"), look("Intimidation") },
    { { true, 1, "0/2", GREEN, "" }, { false, 0.6, "0/2", GREY, "" }, { false, 0.6, "0/1", GREY, "30" } })
check("this level and the next", W.pickText:GetText(), "Level 25: Summon Hawk. Next, level 26: Unleashed Fury rank 5.")
check("the order: past rows white, this level's gold, later ones grey", { W.rows[5].text._textColor, W.rows[6].text._textColor, W.rows[7].text._textColor },
    { { 1, 1, 1 }, { 1, 0.82, 0 }, { 0.6, 0.6, 0.6 } })
-- 19 rows: ten in the first column and nine in the second, eight of each showing without scrolling.
check("the order fills the first column, then the second", { W.rows[1]._points[1][4], W.rows[10]._points[1][4], W.rows[11]._points[1][4] > 0, W.rows[11]._points[1][5] },
    { 0, 0, true, 0 })
W.rows[12]:Click()
check("a click on a row moves the slider to its last level", { level(), W.rows[12].text:GetText() }, { 39, "35-39  Frenzy 1-5" })
W.minus:Click()
W.minus:Click()
check("minus steps back", level(), 37)
W.frame._scripts.OnMouseWheel(W.frame, 1)
check("the mouse wheel steps on", level(), 38)
W.SetLevel(5)
check("not before level 9", { level(), W.minus:IsEnabled(), W.pickText:GetText() }, { 9, false, "The first talent point comes at level 10. Next, level 10: Deadly Aspects rank 1." })
W.SetLevel(99)
check("nor past the highest level", level(), 60)

-- A click before the plan's end puts the point in at that level.
Lists.SetTalents(list, Talents.Decode("HUNTER", "19552*5,1223755*2,19583*3,19596", MAX))
L.Refresh()
W.SetLevel(12)
button("Endurance Training"):Click()
check("a click in the middle puts the point in there", { level(), list.talents, W.status:GetText() },
    { 13, "19552*3,19583,19552*2,1223755*2,19583*3,19596", "Endurance Training rank 1 at level 13. The 8 talents after it moved one level on." })
W.SetLevel(12)
button("Endurance Training"):Click("RightButton")
check("a point the talent gets later cannot be taken back from here", { W.status:GetText(), level() },
    { "Endurance Training has no point yet at level 12. Move the slider on to take one back.", 12 })
W.SetLevel(21)
button("Deadly Aspects"):Click("RightButton")
check("a point no later talent needs comes out, and the slider steps back", { W.status:GetText(), level(), #(W.Plan()), list.talents },
    { "", 20, 11, "19552*3,19583,19552,1223755*2,19583*3,19596" })
button("Deadly Aspects"):Click("RightButton")
check("a point later talents need stays", { W.status:GetText(), level(), #(W.Plan()) },
    { "Take Focused Fire (level 15) out first: it needs this point.", 20, 11 })
W.SetLevel(60)
check("past the end of the plan", { level(), W.pickText:GetText(), W.levelText:GetText() },
    { 60, "The plan ends at level 20. Left-click a talent to plan level 21's point.", "Level 60: 11 of 11 planned points" })
button("Unleashed Fury"):Click()
check("a click there goes on the end, and the slider comes back to it", { level(), #(W.Plan()), W.pickText:GetText() },
    { 21, 12, "Level 21: Unleashed Fury rank 1. Left-click a talent to plan level 22's point." })

-- The tooltip.
GameTooltip._lines = {}
T.hover(button("Unleashed Fury"))
button("Unleashed Fury")._scripts.OnEnter(button("Unleashed Fury"))
check("a talent's tooltip", GameTooltip._lines, { " ", "Unleashed Fury: rank 1 of 5 at level 21", "In the plan at level 21", "Left-click: a point at level 22",
    "Right-click: take its last point back" })
GameTooltip._lines = {}
button("Bestial Wrath")._scripts.OnEnter(button("Bestial Wrath"))
check("a closed talent says why", GameTooltip._lines, { " ", "Bestial Wrath: rank 0 of 1 at level 21",
    "Bestial Wrath needs 30 points in the rows above it in Beast Mastery (there are 12)." })
T.hover()

-- Import: a talent string or a talent calculator link becomes the plan.
local S = UI.ShareWindow
W.import:Click()
check("Import opens a box to paste into", { S.frame:IsShown(), S.frame._title, S.primary:GetText(), S.primary:IsEnabled(), S.info:GetText():find("Wowhead talent calculator link", 1, true) ~= nil },
    { true, "Import talents", "Import", false, true })
T.type(S.box, "https://www.wowhead.com/forever/talent-calc/paladin/" .. WOWHEAD)
S.primary:Click()
check("a link for another class is refused, and the plan stays", { S.message:GetText(), S.message._textColor, #(W.Plan()), S.frame:IsShown() },
    { "That link is for a Paladin, and this list is for a Hunter.", { 1, 0.4, 0.4 }, 12, true })
T.type(S.box, DIGITS)
S.primary:Click()
check("a talent string becomes the plan, in a made-up order", { S.message:GetText(), S.primary:GetText(), #(W.Plan()), level(), W.status:GetText(), L.talentsText:GetText() },
    { "Imported 51 talent points. It does not say what order they are taken in, so the order here is made up: the biggest tree first, from the top row down.",
      "Close", 51, 60, "Imported 51 talent points.", "31/16/4 at level 60, Beast Mastery" })
check("the made-up order can be followed", Talents.Check(hunter, (W.Plan())), nil)
S.primary:Click()
check("Close closes the box", S.frame:IsShown(), false)
Profile.Set("class", "PALADIN", id)
UI.SettingsRow.Changed(id)
W.import:Click()
T.type(S.box, "[talent=paladin/" .. WOWHEAD .. "]")
S.primary:Click()
check("a Wowhead link becomes the plan in its own order", { S.message:GetText(), #(W.Plan()), W.rows[1].text:GetText(), W.rows[5].text:GetText(), W.rows[24].text:GetText(),
    plain(W.headers[2]:GetText()), plain(W.headers[3]:GetText()) },
    { "Imported 51 talent points, in the order the link gives.", 51, "10-14  Benediction 1-5", "22-26  Redoubt 1-5", "60  Sacred Duty 2", "Protection  32", "Retribution  19" })
check("more rows than the box shows: twelve to a column", { #W.runs, W.rows[12]._points[1][4], W.rows[13]._points[1][4] > 0 }, { 24, 0, true })
W.import:Click()
T.type(S.box, "vgakgd-05322102313001531-05233300201_t0/2BEddJ")
S.primary:Click()
check("a link whose order cannot be used gets a made-up one", S.message:GetText(),
    "Imported 51 talent points. The link's order could not be used, so the order here is made up: the biggest tree first, from the top row down.")
S.frame:Hide()
Profile.Set("class", "HUNTER", id)
UI.SettingsRow.Changed(id)
Lists.SetTalents(list, Talents.Decode("HUNTER", "19552*3,19583,19552,1223755*2,19583*3,19596,19616", MAX))
L.Refresh()
W.SetLevel(21)

-- Clear asks first.
W.clear:Click()
check("Clear asks first", { W.clear:GetText(), W.status:GetText(), #(W.Plan()) }, { "Sure?", "Click Clear again to take every talent out of the plan.", 12 })
W.minus:Click()
check("anything else calls it off", { W.clear:GetText(), #(W.Plan()) }, { "Clear", 12 })
W.clear:Click()
W.clear:Click()
check("a second click empties the plan", { #(W.Plan()), list.talents, level(), W.status:GetText(), L.talentsText:GetText(), W.clear:IsEnabled() },
    { 0, nil, 9, "The plan is empty.", "No talents planned", false })

-- The list's level and class.
Lists.SetTalents(list, picks)
L.Refresh()
Profile.Set("level", 40, id)
UI.SettingsRow.Changed(id)
check("the window opens at the list's level, and follows it", { level(), L.talentsText:GetText() }, { 40, "31/0/0 at level 40, Beast Mastery" })
Profile.Set("level", 50, id)
UI.SettingsRow.Changed(id)
check("at 50", { level(), L.talentsText:GetText(), W.pickText:GetText() },
    { 50, "31/10/0 at level 50, Beast Mastery", "Level 50: Careful Aim rank 5. Next, level 51: Improved Stings rank 1." })
Profile.Set("class", "MAGE", id)
UI.SettingsRow.Changed(id)
check("another class: its trees, and the saved plan set aside", { plain(W.headers[1]:GetText()), plain(W.headers[3]:GetText()), #(W.Plan()), level(), L.talentsText:GetText(), W.status:GetText() },
    { "Arcane  0", "Frost  0", 0, 9, "No talents planned", "51 saved talent points do not fit this class's trees and are not shown. They are kept until the plan is changed." })
check("the mage's buttons and lines", { shownButtons(1), shownButtons(2), shownButtons(3), shownLines() }, { 18, 17, 18, 7 })
Profile.Set("class", "HUNTER", id)
UI.SettingsRow.Changed(id)
check("back to the hunter's", { #(W.Plan()), shownButtons(3), shownLines(), level() }, { 51, 18, 8, 50 })

-- The character's own talents: only for a list of its class.
local mineID = Lists.Create("Iva's")
L.ListsChanged()
check("the window follows the chosen list", { W.frame._title, #(W.Plan()), plain(W.headers[1]:GetText()), W.useMine:IsEnabled(), W.useMineTip },
    { "Talents: Iva's", 0, "Arms  0", true, "Make your character's own talents this list's plan." })
W.useMine:Click()
check("the character's talents become the plan", { Lists.Get(mineID).talents ~= nil, #(W.Plan()), level(), plain(W.headers[1]:GetText()), plain(W.headers[2]:GetText()) },
    { true, 12, 19, "Arms  7", "Fury  3" })
check("and the window says the order is made up", W.status:GetText(),
    "Took your character's 12 talent points. The game does not say what order they were taken in, so the order here is made up: the biggest tree first, from the top row down.")
game.ranks["Improved Rend"] = 3
W.useMine:Click()
check("replacing a plan asks first", { W.useMine:GetText(), #(W.Plan()) }, { "Sure?", 12 })
W.useMine:Click()
check("then replaces it", { W.useMine:GetText(), #(W.Plan()) }, { "Use my talents", 15 })
game.config = nil
W.useMine:Click()
W.useMine:Click()
check("talents the game does not give leave the plan alone", { W.status:GetText(), #(W.Plan()) },
    { "The game did not give this character's talents. Open the talent window once, then try again.", 15 })

-- Closing and deleting.
L.talentsButton:Click()
check("the button closes the window again", W.frame:IsShown(), false)
L.talentsButton:Click()
L.frame:Hide()
check("it closes with the gear list window", W.frame:IsShown(), false)

-- The minimap button's menu: the gear list window with the main window, and the talents on their own.
local minimap, mainFrame = UI.MinimapButton.button, UI.Main.frame
mainFrame:Hide()
check("the main window takes the gear list window with it", { mainFrame:IsShown(), L.frame:IsShown() }, { false, false })
Lists.Select(nil)
minimap:Click("RightButton")
check("the menu names the list whose talents it opens: the first, with none chosen", { T.texts(T.lastMenu), (Lists.Active()) },
    { { "ItemPlanner", "Open or close the window", "Gear list", "Talents: 60 BM", "Options", "Hide this button (/ip minimap brings it back)" }, id })
Lists.Select(mineID)
minimap:Click("RightButton")
check("or the chosen one", T.entry(T.lastMenu, "Talents: Iva's") ~= nil and not T.entry(T.lastMenu, "Talents: Iva's")._disabled, true)
T.choose(T.lastMenu, "Talents: Iva's")
check("Talents opens the talents window alone", { W.frame:IsShown(), W.frame._title, level(), L.frame:IsShown(), mainFrame:IsShown() },
    { true, "Talents: Iva's", 19, false, false })
button("Deflection"):Click("LeftButton")
check("a point taken there is saved, with the gear list window closed", { #(W.Plan()), #(Lists.Talents(Lists.Get(mineID))) }, { 16, 16 })
minimap:Click("RightButton")
T.choose(T.lastMenu, "Gear list")
check("Gear list opens the main window and the gear list window", { mainFrame:IsShown(), L.frame:IsShown(), L.frame._title, L.talentsText:GetText() ~= "" },
    { true, true, "Gear list: Iva's", true })
L.frame:Hide()
check("a talents window opened on its own stays when the gear list window closes", W.frame:IsShown(), true)
T.choose(T.lastMenu, "Gear list")
T.choose(T.lastMenu, "Gear list")
check("Gear list again leaves both open", { mainFrame:IsShown(), L.frame:IsShown() }, { true, true })
L.talentsButton:Click()
check("the gear list window's button closes it", W.frame:IsShown(), false)
L.talentsButton:Click()
T.choose(T.lastMenu, "Talents: Iva's")
mainFrame:Hide()
check("one opened from the gear list window still closes with it", { W.frame:IsShown(), L.frame:IsShown() }, { false, false })
T.choose(T.lastMenu, "Talents: Iva's")
W.frame:Hide()
L.Open()
L.talentsButton:Click()
L.frame:Hide()
check("and so does one opened from it after one opened alone", W.frame:IsShown(), false)

UI.List.Show()
W.Show()
check("shown again, at the list's level", { W.frame:IsShown(), level() }, { true, 19 })
Lists.Delete(mineID)
Lists.Delete(id)
for _, e in ipairs(Lists.All()) do Lists.Delete(e.id) end
L.ListsChanged()
check("with no list left it closes", { W.frame:IsShown(), L.talentsButton:IsEnabled(), L.talentsText:GetText() }, { false, false, "" })
minimap:Click("RightButton")
check("and the menu's Talents is greyed", T.entry(T.lastMenu, "Talents (make a gear list first)")._disabled, true)
check("opening the talents with no list does nothing", { W.Open(), W.frame:IsShown() }, { false, false })
