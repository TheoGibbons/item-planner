-- Tests for ItemPlanner's Core modules, run outside the game by Addon/tests/run.py.
-- Called with (ns, data, check): the addon namespace, ItemPlannerData built from the
-- builder's sample harvest, and check(name, actual, expected).

local ns, D, check = ...
local F, FLAG = ns.F, ns.FLAG
local Stats, Score, Classes, Search = ns.Stats, ns.Score, ns.Classes, ns.Search

-- ------------------------------------------------------------------ helpers
check("HasBit set", ns.HasBit(1024 + 128 + 1, 128), true)
check("HasBit clear", ns.HasBit(1024 + 1, 128), false)
check("HasBit big Skyborne mask", ns.HasBit(8589934770, 8589934592), true)
check("round half up 2.5", Stats.RoundHalfUp(2.5), 3)
check("round half up 2.4999", Stats.RoundHalfUp(2.4999), 2)
check("quality column", { Stats.QualityColumn(2), Stats.QualityColumn(3), Stats.QualityColumn(4), Stats.QualityColumn(5) }, { 1, 2, 3, 3 })
check("link plain", Stats.Link(12640), "item:12640")
check("link with suffix", Stats.Link(15331, 12721), "item:15331::::::::::::1:12721")

-- ------------------------------------------------------------------ the data from the sample harvest
check("field names match the data", D.fields, ns.FIELD_NAMES)
check("data format", D.formatVersion, ns.DATA_FORMAT)
check("budget ilvl 23 Good index 2", Stats.Budget(D, 23, 2, 9), 4)
check("budget ilvl 42 Good index 0", Stats.Budget(D, 42, 2, 17), 17)

local wrist, staff, helm = D.items[15331], D.items[866], D.items[12640]
check("wristbands present", wrist ~= nil, true)

-- In-game results, 2026-12-08.
check("Wrangler's Wristbands of the Monkey", Stats.ForItem(D, wrist, 12721), { armor = 36, agi = 3, sta = 3 })
check("Monk's Staff of Power: attack power", Stats.ForItem(D, staff, 12733).ap, 34)
check("suffix name", Stats.Name(D, wrist, 12721), "Wrangler's Wristbands of the Monkey")
check("plain name", Stats.Name(D, helm), "Lionheart Helm")
check("base stats untouched", D.items[15331][F.STATS], { armor = 36 })

-- In-game result from the first real harvest (build 71346): the ring's +7 damage and healing is folded in.
check("Runed Ring of Healing", Stats.ForItem(D, D.items[862], 13054), { heal = 33, spelldmg = 16 })
check("Runed Ring keeps plain sp", Stats.ForItem(D, D.items[862]), { sp = 7 })
for name, w in pairs(ns.Weights.PRESETS) do
    check("preset " .. name .. ": sp = heal + spelldmg", w.sp or 0, (w.heal or 0) + (w.spelldmg or 0))
end

-- A shield's own block counts as block value, for the power too; the game's stat list has only the rest.
local bulwark = Stats.ForItem(D, D.items[21269])
check("shield: its own block and the block value it adds, together", { bulwark.blockvalue, bulwark.shieldblock }, { 70, 55 })
check("shield: scored on all of its block value", ns.Score.Of(bulwark, { blockvalue = 1 }), 70)
check("shield: what the game's stat list reports", { Stats.GameValue(bulwark, "blockvalue"), Stats.GameValue(bulwark, "sta"), Stats.GameValue(bulwark, "agi") }, { 15, 20, 0 })
check("shieldblock has no box in the weights window", (function()
    for _, group in ipairs(ns.Weights.GROUPS) do
        for _, stat in ipairs(group.stats) do
            if stat == "shieldblock" then return true end
        end
    end
    return false
end)(), false)

-- Score.Best picks the suffix with the most Agility for an Agility-only weight.
local pool = Stats.Pool(D, wrist)
check("wristband pool size", #pool, 26)
local bestAgi = 0
for _, b in ipairs(pool) do
    local s = Stats.SuffixStats(D, wrist, b)
    if (s.agi or 0) > bestAgi then
        bestAgi = s.agi
    end
end
local power, bonus, stats = Score.Best(D, wrist, { agi = 1 })
check("best for agility", power, bestAgi)
check("best stats agree", stats.agi, bestAgi)
check("best has a bonus", bonus ~= nil, true)
check("plain item best", { Score.Best(D, helm, { str = 1, crit = 0.5 }) }, { 32, nil, Stats.ForItem(D, helm) })
check("score sums weights", Score.Of({ str = 10, sta = 4, armor = 100 }, { str = 1, sta = 0.5 }), 12)

-- Weapon kinds: a weapon's dps and speed copied to the keys of each kind of weapon it is.
local staffStats = Stats.ForItem(D, staff)
check("the staff has dps and speed", staffStats.dps ~= nil and staffStats.speed ~= nil, true)
check("two-hander: two-hand and melee copies", { staffStats.dps_twohand, staffStats.speed_twohand, staffStats.dps_melee, staffStats.speed_melee },
    { staffStats.dps, staffStats.speed, staffStats.dps, staffStats.speed })
check("two-hander: no other kinds", { staffStats.dps_onehand, staffStats.dps_mainhand, staffStats.dps_offhand, staffStats.dps_ranged }, {})
check("armour has no weapon kinds", (function()
    local found = {}
    for key in pairs(Stats.ForItem(D, helm)) do
        if Stats.WEAPON_KIND_KEYS[key] then found[#found + 1] = key end
    end
    return found
end)(), {})
check("a kind's weight adds to the all-weapon weight", Score.Of(staffStats, { dps = 1, dps_twohand = 0.5, dps_ranged = 9 }), staffStats.dps * 1.5)
check("one-hander", Stats.AddWeaponKinds({ dps = 10, speed = 2 }, 13),
    { dps = 10, speed = 2, dps_onehand = 10, speed_onehand = 2, dps_melee = 10, speed_melee = 2 })
check("main hand", Stats.AddWeaponKinds({ dps = 10 }, 21), { dps = 10, dps_mainhand = 10, dps_melee = 10 })
check("off hand", Stats.AddWeaponKinds({ dps = 10 }, 22), { dps = 10, dps_offhand = 10, dps_melee = 10 })
check("bow, thrown and wand are ranged", { Stats.AddWeaponKinds({ dps = 5 }, 15).dps_ranged, Stats.AddWeaponKinds({ dps = 5 }, 25).dps_ranged,
    Stats.AddWeaponKinds({ dps = 5 }, 26).dps_ranged, Stats.AddWeaponKinds({ dps = 5 }, 26).dps_melee }, { 5, 5, 5, nil })
check("held in the off hand: no kinds", Stats.AddWeaponKinds({ int = 3 }, 23), { int = 3 })
check("no inventory type: no kinds", Stats.AddWeaponKinds({ dps = 3 }, nil), { dps = 3 })
check("every kind key has a label", (function()
    local missing = {}
    for key in pairs(Stats.WEAPON_KIND_KEYS) do
        if not ns.Weights.STAT_LABELS[key] then missing[#missing + 1] = key end
    end
    return missing
end)(), {})

-- ------------------------------------------------------------------ class usability (Classic rules)
local function fake(classID, subclassID, mask)
    local t = {}
    t[F.CLASSID], t[F.SUBCLASSID], t[F.CLASSMASK] = classID, subclassID, mask or 0
    return t
end
check("plate before 40", Classes.CanUse("WARRIOR", 39, fake(4, 4)), false)
check("plate at 40", Classes.CanUse("WARRIOR", 40, fake(4, 4)), true)
check("mage in leather", Classes.CanUse("MAGE", 60, fake(4, 2)), false)
check("anyone in cloth", Classes.CanUse("ROGUE", 10, fake(4, 1)), true)
check("hunter mail at 40", { Classes.CanUse("HUNTER", 39, fake(4, 3)), Classes.CanUse("HUNTER", 40, fake(4, 3)) }, { false, true })
check("mage staff", Classes.CanUse("MAGE", 10, fake(2, 10)), true)
check("warrior wand", Classes.CanUse("WARRIOR", 10, fake(2, 19)), false)
check("class-limited item", { Classes.CanUse("MAGE", 60, fake(4, 1, 128 + 256)), Classes.CanUse("PRIEST", 60, fake(4, 1, 128 + 256)) }, { true, false })
check("unknown class allows", Classes.CanUse(nil, 1, fake(4, 4)), true)
-- Where Forever's tables differ from Classic (checked 2026-12-10), and polearms from 20.
check("rogue one-hand axe", { Classes.CanUse("ROGUE", 1, fake(2, 0)), Classes.CanUse("ROGUE", 60, fake(2, 1)) }, { true, false })
check("polearms from 20", { Classes.CanUse("WARRIOR", 19, fake(2, 6)), Classes.CanUse("WARRIOR", 20, fake(2, 6)) }, { false, true })
check("druid polearm at 20, not a rogue's", { Classes.CanUse("DRUID", 20, fake(2, 6)), Classes.CanUse("ROGUE", 60, fake(2, 6)) }, { true, false })

-- ------------------------------------------------------------------ search
-- Weights of the tests' own, so no built-in preset's numbers decide what the searches find.
local physical = {
    str = 1, agi = 1, sta = 0.5, ap = 0.5, rap = 0.4, feral_ap = 0.3, crit = 1, hit = 1, crit_melee = 1, hit_melee = 1,
    haste = 0.8, expertise = 0.8, armorpen = 0.5, dps = 3, armor = 0.02, def = 0.3, dodge = 0.3, parry = 0.3,
    hp5 = 0.3, health = 0.05,
}
local function ids(results)
    local out = {}
    for i, r in ipairs(results) do
        out[i] = r.id
    end
    return out
end
local results, rejected = Search.Slot(D, { slot = "wrist", level = 19, class = "WARRIOR", faction = 1, weights = physical })
check("wrist at 19", ids(results), { 15331 })
check("wrist at 19 has a suffix", results[1].bonus ~= nil, true)
results, rejected = Search.Slot(D, { slot = "wrist", level = 17, class = "WARRIOR", faction = 1, weights = physical })
check("wrist at 17 is too low", { #results, rejected.level }, { 0, 1 })
results = Search.Slot(D, { slot = "head", level = 60, class = "WARRIOR", faction = 2, weights = physical })
check("helm for a level 60 warrior", ids(results), { 12640 })
results, rejected = Search.Slot(D, { slot = "head", level = 60, class = "MAGE", faction = 2, weights = physical })
check("no plate for a mage", { #results, rejected.class }, { 0, 1 })
results = Search.Slot(D, { slot = "twohand", level = 60, class = "MAGE", weights = ns.Weights.PRESETS.mage })
check("staff for a mage", ids(results), { 866 })
results, rejected = Search.Slot(D, { slot = "twohand", level = 60, class = "ROGUE", weights = physical })
check("no staff for a rogue", { #results, rejected.class }, { 0, 1 })
check("unknown-source filter", Search.Reject({ [F.AVAILABLE] = 1, [F.FLAGS] = 0, [F.FACTION] = 3, [F.KINDS] = 0 }, { level = 10 }), "unknown source")
check("faction filter", Search.Reject({ [F.AVAILABLE] = 1, [F.FLAGS] = FLAG.KNOWN, [F.FACTION] = 2, [F.KINDS] = 0 }, { level = 10, faction = 1 }), "faction")
check("source kind filter", Search.Reject({ [F.AVAILABLE] = 1, [F.FLAGS] = FLAG.KNOWN, [F.FACTION] = 3, [F.KINDS] = ns.KIND.QUEST }, { level = 10, kinds = ns.KIND.DROP }), "source kind")

-- Requirement filter: only the requirements asked to be hidden.
local repItem = { [F.AVAILABLE] = 1, [F.FLAGS] = FLAG.KNOWN + FLAG.REQ_REP, [F.FACTION] = 3, [F.KINDS] = 0, [F.CLASSID] = 4, [F.SUBCLASSID] = 1, [F.CLASSMASK] = 0 }
check("requirement hidden", Search.Reject(repItem, { level = 10, hideReq = FLAG.REQ_REP }), "requirement")
check("other requirement hidden only", Search.Reject(repItem, { level = 10, hideReq = FLAG.REQ_PVP + FLAG.REQ_PROF }), nil)
check("no requirement filter", Search.Reject(repItem, { level = 10, hideReq = 0 }), nil)

-- Raid filter: an item goes only when every raid it comes from is hidden.
local function raidItem(flags)
    return { [F.AVAILABLE] = 60, [F.FLAGS] = FLAG.KNOWN + FLAG.RAID + flags, [F.FACTION] = 3, [F.KINDS] = ns.KIND.DROP,
        [F.CLASSID] = 4, [F.SUBCLASSID] = 1, [F.CLASSMASK] = 0 }
end
local naxxItem, twoRaids = raidItem(FLAG.RAID_NAXX), raidItem(FLAG.RAID_MC + FLAG.RAID_BWL)
check("raid flags above every other flag", FLAG.RAID_MC > FLAG.BOU, true)
check("raid hidden", Search.Reject(naxxItem, { level = 60, hideRaids = FLAG.RAID_NAXX }), "raid")
check("another raid hidden only", Search.Reject(naxxItem, { level = 60, hideRaids = FLAG.RAID_MC + FLAG.RAID_AQ40 }), nil)
check("no raid filter", Search.Reject(naxxItem, { level = 60 }), nil)
check("one of two raids hidden keeps the item", Search.Reject(twoRaids, { level = 60, hideRaids = FLAG.RAID_MC }), nil)
check("both raids hidden", Search.Reject(twoRaids, { level = 60, hideRaids = FLAG.RAID_MC + FLAG.RAID_BWL }), "raid")
check("a raid note alone is not a raid", Search.Reject(raidItem(0), { level = 60, hideRaids = 4194303 }), nil)
check("every raid has a label", (function()
    for _, name in ipairs(ns.RAID_ORDER) do
        if not (FLAG[name] and ns.RAID_LABELS[name]) then return name end
    end
    return #ns.RAID_ORDER
end)(), 8)

-- Ignored items: left out, or kept and marked.
local base = { slot = "wrist", level = 19, class = "WARRIOR", faction = 1, weights = physical }
local function with(extra)
    local q = {}
    for k, v in pairs(base) do q[k] = v end
    for k, v in pairs(extra) do q[k] = v end
    return q
end
results, rejected = Search.Slot(D, with({ ignored = { [15331] = true } }))
check("ignored item left out", { #results, rejected.ignored }, { 0, 1 })
results = Search.Slot(D, with({ ignored = { [15331] = true }, showIgnored = true }))
check("ignored item shown and marked", { #results, results[1] and results[1].ignored }, { 1, true })
results = Search.Slot(D, base)
check("not ignored is false", results[1].ignored, false)
-- An item that fails another filter counts under that filter, not as ignored.
results, rejected = Search.Slot(D, with({ level = 17, ignored = { [15331] = true } }))
check("level beats ignored", { rejected.level, rejected.ignored }, { 1, nil })

-- Items that score nothing are no use in a ranking.
results, rejected = Search.Slot(D, { slot = "head", level = 60, class = "WARRIOR", faction = 2, weights = { int = 1 } })
check("no useful stats left out", { #results, rejected["no useful stats"] }, { 0, 1 })

-- Trinkets and relics sort by item level, then power.
local function fakeResult(id, ilvl, power)
    local item = {}
    item[F.ITEMLEVEL] = ilvl
    return { id = id, item = item, power = power }
end
local sorted = Search.Sort({ fakeResult(1, 50, 9), fakeResult(2, 60, 1), fakeResult(3, 60, 5), fakeResult(4, 50, 9) }, true)
check("sort by item level", ids(sorted), { 3, 2, 1, 4 })
sorted = Search.Sort({ fakeResult(1, 50, 9), fakeResult(2, 60, 1), fakeResult(3, 60, 5) }, false)
check("sort by power", ids(sorted), { 1, 3, 2 })

-- Every slot in one pass agrees with one slot at a time.
local all, allRejected = Search.All(D, { level = 60, class = "WARRIOR", faction = 2, weights = physical })
check("all: head", ids(all.head), ids((Search.Slot(D, { slot = "head", level = 60, class = "WARRIOR", faction = 2, weights = physical }))))
check("all: wrist", ids(all.wrist), { 15331 })
check("all: every slot listed", #all.relic, 0)
check("all: rejected per slot", type(allRejected.head), "table")

-- Every suffix of one item, best first; a plain item gives itself.
local variants = Search.Variants(D, 15331, wrist, physical, false)
check("variants: one per suffix", #variants, 26)
check("variants: best first", variants[1].power, (Score.Best(D, wrist, physical)))
local descending = true
for i = 2, #variants do
    if variants[i].power > variants[i - 1].power then descending = false end
end
check("variants: descending", descending, true)
variants = Search.Variants(D, 12640, helm, physical, true)
check("variants: plain item", { #variants, variants[1].bonus, variants[1].ignored }, { 1, nil, true })

-- ------------------------------------------------------------------ weights
local Weights = ns.Weights
check("normalize: zeros dropped, sp worked out", Weights.Normalize({ str = 1, agi = 0, heal = 0.5, spelldmg = 0.25, sp = 9 }), { str = 1, heal = 0.5, spelldmg = 0.25, sp = 0.75 })
check("normalize: no sp without healing or spell damage", Weights.Normalize({ str = 1, sp = 2 }), { str = 1 })
check("equal: a missing weight is 0", Weights.Equal({ str = 1, agi = 0 }, { str = 1 }), true)
check("equal: different", Weights.Equal({ str = 1 }, { str = 1, agi = 0.5 }), false)
check("copy is a new table", Weights.Copy(physical) ~= physical and Weights.Equal(Weights.Copy(physical), physical), true)
check("weight text", { Weights.Text(0.02), Weights.Text(1), Weights.Text(1.5), Weights.Text(-0.25), Weights.Text(0), Weights.Text(1 / 3) }, { "0.02", "1", "1.5", "-0.25", "0", "0.333" })
check("built-in names: a key, a name with its class, a spec's name; not a class with specs or a role",
    { Weights.IsBuiltInName("druid_bear"), Weights.IsBuiltInName("WARRIOR: PROTECTION"), Weights.IsBuiltInName("Feral Cat"),
        Weights.IsBuiltInName("hunter"), Weights.IsBuiltInName("Twink"), Weights.IsBuiltInName("Warrior"), Weights.IsBuiltInName("Tank") },
    { true, true, true, true, false, false, false })
-- One preset for each class, or for each way a class is played; a class starts with the one for dealing damage.
do
    check("the built-in presets, in menu order", Weights.ORDER, { "druid_balance", "druid_cat", "druid_bear", "druid_resto", "hunter",
        "mage", "paladin_holy", "paladin_prot", "paladin_ret", "priest_dps", "priest_healer", "rogue", "shaman_ele", "shaman_enh",
        "shaman_resto", "warlock", "warrior_dps", "warrior_prot" })
    local defaults = {}
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local weights, key = Weights.ForClass(class)
        defaults[#defaults + 1] = key
        check("class default for " .. class .. " is one of the class's presets", weights == Weights.PRESETS[key] and Weights.CLASS[key] == class, true)
    end
    check("class defaults", defaults, { "warrior_dps", "paladin_ret", "hunter", "rogue", "priest_dps", "shaman_enh", "mage", "warlock", "druid_cat" })
    check("an unknown class gets a warrior's", select(2, Weights.ForClass("MONK")), "warrior_dps")
    local inOrder, perClass = {}, 0
    for _, key in ipairs(Weights.ORDER) do inOrder[key] = (inOrder[key] or 0) + 1 end
    for _, keys in pairs(Weights.BY_CLASS) do perClass = perClass + #keys end
    local missing = {}
    for key in pairs(Weights.PRESETS) do
        if inOrder[key] ~= 1 or not Weights.LABELS[key] or not Weights.SHORT[key] or not ns.CLASS_BITS[Weights.CLASS[key]] then
            missing[#missing + 1] = key
        end
    end
    check("every preset is in the menu once, with its names and class", { missing, #Weights.ORDER, perClass }, { {}, 18, 18 })
    check("a class's presets, in menu order", { Weights.BY_CLASS.DRUID, Weights.BY_CLASS.ROGUE, Weights.BY_CLASS.WARRIOR },
        { { "druid_balance", "druid_cat", "druid_bear", "druid_resto" }, { "rogue" }, { "warrior_dps", "warrior_prot" } })
    check("names: with the class, the spec alone, and a class with one preset",
        { Weights.LABELS.druid_bear, Weights.SHORT.druid_bear, Weights.LABELS.hunter, Weights.SHORT.hunter, Weights.LABELS.priest_healer },
        { "Druid: Feral Bear", "Feral Bear", "Hunter", "Hunter", "Priest: Healer" })
    check("a name beside its own class, another class, and no built-in preset",
        { Weights.Label("druid_bear", "DRUID"), Weights.Label("druid_bear", "WARRIOR"), Weights.Label("druid_bear"), Weights.Label("Twink", "DRUID") },
        { "Feral Bear", "Druid: Feral Bear", "Druid: Feral Bear", nil })
    check("the words /ip top takes: by class", { Weights.WORDS.DRUID.bear, Weights.WORDS.WARRIOR.prot, Weights.WORDS.WARRIOR.tank,
        Weights.WORDS.PRIEST.holy, Weights.WORDS.PALADIN.holy, Weights.WORDS.SHAMAN.resto, Weights.WORDS.DRUID.resto, Weights.WORDS.HUNTER.bear,
        Weights.SPEC_WORDS.resto, Weights.SPEC_WORDS.wrist },
        { "druid_bear", "warrior_prot", "warrior_prot", "priest_healer", "paladin_holy", "shaman_resto", "druid_resto", nil, true, nil })
    -- The numbers come from StatWeights/build.py (Core/PresetData.lua) and change when the simulator does.
    -- These check what the recipe (StatWeights/presets.toml) sets, not what one simulation happened to give.
    local P = Weights.PRESETS
    local mainStat = {}
    for _, pair in ipairs({ { "druid_cat", "str" }, { "hunter", "agi" }, { "paladin_ret", "str" }, { "rogue", "agi" },
        { "shaman_enh", "str" }, { "warrior_dps", "str" } }) do
        mainStat[#mainStat + 1] = P[pair[1]][pair[2]]
    end
    check("fighters: the main stat is 1", mainStat, { 1, 1, 1, 1, 1, 1 })
    check("hunter: a ranged weapon's damage far over a melee weapon's, and ranged crit and hit like crit and hit",
        { P.hunter.dps_ranged > 5 * (P.hunter.dps_twohand or 0), P.hunter.dps, P.hunter.crit_ranged == P.hunter.crit,
            P.hunter.hit_ranged == P.hunter.hit }, { true, nil, true, true })
    check("melee classes: the off hand's damage counts less than the main hand's, a ranged weapon's not at all", {
        P.warrior_dps.dps_offhand < P.warrior_dps.dps_mainhand, P.rogue.dps_offhand < P.rogue.dps_mainhand,
        P.warrior_dps.dps, P.warrior_dps.dps_ranged, P.rogue.dps, P.rogue.dps_ranged,
    }, { true, true })
    check("melee classes: a one-hander counts the same in the main hand, and melee crit and hit like crit and hit", {
        P.warrior_dps.dps_onehand == P.warrior_dps.dps_mainhand, P.rogue.dps_onehand == P.rogue.dps_mainhand,
        P.warrior_dps.crit_melee == P.warrior_dps.crit, P.rogue.hit_melee == P.rogue.hit,
    }, { true, true, true, true })
    for _, key in ipairs({ "druid_cat", "druid_bear" }) do
        check(key .. ": a weapon's damage counts whatever its kind, attack power in forms like attack power",
            { P[key].dps, P[key].dps_twohand, P[key].dps_mainhand, P[key].dps_melee > 0, P[key].feral_ap == P[key].ap },
            { nil, nil, nil, true, true })
    end
    -- Each role's presets agree on what the role is.
    for _, key in ipairs({ "warrior_prot", "paladin_prot", "druid_bear" }) do
        local w = P[key]
        check(key .. ": Stamina is 1 and health a tenth of it, no two-hander's damage, Defense and dodge count",
            { w.sta, w.health, w.dps, w.dps_twohand, w.def > 0 and w.dodge > 0 }, { 1, 0.1, nil, nil, true })
    end
    check("a shield is for the warrior and the paladin; a bear cannot block or parry, and its gear's armor counts more",
        { P.warrior_prot.blockvalue > 0, P.paladin_prot.blockvalue > 0, P.druid_bear.block, P.druid_bear.blockvalue, P.druid_bear.parry,
            P.druid_bear.armor > P.warrior_prot.armor },
        { true, true, nil, nil, nil, true })
    for _, key in ipairs({ "druid_resto", "paladin_holy", "priest_healer", "shaman_resto" }) do
        check(key .. ": healing, not spell damage", { P[key].heal, P[key].sp, P[key].spelldmg, P[key].int }, { 1, 1, nil, 1 })
    end
    for _, key in ipairs({ "druid_balance", "mage", "priest_dps", "shaman_ele", "warlock" }) do
        check(key .. ": spell damage is 1, no healing and no weapon's damage; spell crit and hit like crit and hit",
            { P[key].spelldmg, P[key].sp, P[key].heal, P[key].dps, P[key].dps_twohand, P[key].dps_ranged,
                P[key].crit_spell == P[key].crit, P[key].hit_spell == P[key].hit },
            { 1, 1, nil, nil, nil, nil, true, true })
    end
    -- Those who do not tank share one small worth for staying alive.
    for _, key in ipairs(Weights.ORDER) do
        if not key:find("_prot$") and key ~= "druid_bear" then
            check(key .. ": Stamina a quarter, a little for health and armor, nothing for a tank's stats",
                { P[key].sta, P[key].health, P[key].armor, P[key].def, P[key].dodge, P[key].parry, P[key].block },
                { 0.25, 0.025, 0.005 })
        end
    end
    check("bonus armor counts as armor in every preset", (function()
        local differ = {}
        for key, w in pairs(P) do
            if w.armor_bonus ~= w.armor then differ[#differ + 1] = key end
        end
        return differ
    end)(), {})
    -- A weapon scored with a class's weights: its damage through the kind of weapon it is. Rounded, since a
    -- score adds up in no set order.
    local function scores(stats, ...)
        local out = {}
        for i = 1, select("#", ...) do
            out[i] = math.floor(ns.Score.Of(stats, (select(i, ...))) * 1000 + 0.5)
        end
        return out
    end
    local function thousandths(...)
        local out = { ... }
        for i = 1, #out do out[i] = math.floor(out[i] * 1000 + 0.5) end
        return out
    end
    local staff = ns.Stats.AddWeaponKinds({ dps = 20, speed = 3, str = 5 }, 17)
    local bow = ns.Stats.AddWeaponKinds({ dps = 20, speed = 3, agi = 5 }, 15)
    local wand = ns.Stats.AddWeaponKinds({ dps = 20, speed = 1.5, int = 5 }, 26)
    check("a two-hander's damage counts for a warrior dealing damage and for a druid in cat form, not for a warrior tanking",
        scores(staff, P.warrior_dps, P.druid_cat, P.warrior_prot),
        thousandths(5 * P.warrior_dps.str + 20 * P.warrior_dps.dps_twohand + 3 * P.warrior_dps.speed_twohand,
            5 * P.druid_cat.str + 20 * P.druid_cat.dps_melee, 5 * P.warrior_prot.str))
    check("a bow's damage counts for a hunter, not for a warrior or rogue", scores(bow, P.hunter, P.warrior_dps, P.rogue),
        thousandths(5 * P.hunter.agi + 20 * P.hunter.dps_ranged, 5 * P.warrior_dps.agi, 5 * P.rogue.agi))
    check("a wand's damage counts for no priest", scores(wand, P.priest_dps, P.priest_healer),
        thousandths(5 * P.priest_dps.int, 5 * P.priest_healer.int))
end
for _, key in ipairs(Weights.ORDER) do
    check("preset " .. key .. " is already normal", Weights.Equal(Weights.Normalize(Weights.Copy(Weights.PRESETS[key])), Weights.PRESETS[key]), true)
    -- The weights window and a Pawn string hold three decimals: a finer number would change by being shown.
    local finer = {}
    for stat, value in pairs(Weights.PRESETS[key]) do
        if tonumber(Weights.Text(value)) ~= value then finer[#finer + 1] = stat end
    end
    check("preset " .. key .. ": every number is as the weights window shows it", finer, {})
end

-- Every stat the database can hold has a box in the weights window, once, with a label.
local inWindow, twice = {}, {}
for _, group in ipairs(Weights.GROUPS) do
    for _, stat in ipairs(group.stats) do
        if inWindow[stat] then twice[#twice + 1] = stat end
        inWindow[stat] = true
    end
end
check("no stat in two groups", twice, {})
local missing, unlabelled = {}, {}
for _, stat in pairs(D.gameStatKeys) do
    if stat ~= "sp" and not inWindow[stat] then missing[stat] = true end
end
for _, stat in ipairs({ "speed", "weapondmg", "res_all" }) do
    if not inWindow[stat] then missing[stat] = true end
end
for stat in pairs(inWindow) do
    if not Weights.STAT_LABELS[stat] then unlabelled[#unlabelled + 1] = stat end
end
check("every game stat has a box", missing, {})
check("every box has a label", unlabelled, {})
for name, w in pairs(Weights.PRESETS) do
    local stray = {}
    for stat in pairs(w) do
        if stat ~= "sp" and not inWindow[stat] then stray[#stray + 1] = stat end
    end
    check("preset " .. name .. " only weights stats with a box", stray, {})
end

-- ------------------------------------------------------------------ Pawn strings
local Pawn = ns.Pawn
local five = 0.1
local pawnText, pawnLeftOut = Pawn.Encode("Twink", { str = 1, agi = 0.5, crit = 1, hit = 0.5, crit_melee = 1, dps = 3, dps_twohand = 1,
    res_all = 5 * five, res_arcane = five, res_fire = five, res_frost = five, res_nature = five, res_shadow = five, armor = 0.02,
    armor_bonus = 0.02, ap_undead = 2 })
check("pawn: written in the window's order, ratings per percent", pawnText,
    "( Pawn: v1: \"Twink\": Strength=1, Agility=0.5, CritRating=14, HitRating=5, Armor=0.02, ArcaneResist=0.1, FireResist=0.1, "
    .. "FrostResist=0.1, NatureResist=0.1, ShadowResist=0.1, Dps=3, TwoHandDps=1 )")
check("pawn: left out, except what Pawn scores the same anyway", pawnLeftOut, { "Melee critical strike rating", "Attack power against undead" })
check("pawn: bonus armor or all resistances that differ are left out",
    select(2, Pawn.Encode("x", { armor = 1, armor_bonus = 2, res_all = 1, res_fire = 0.5 })), { "Bonus armor", "All resistances" })
local pawnBack = Pawn.Decode(pawnText)
check("pawn: read back", pawnBack and { pawnBack.name, pawnBack.count, pawnBack.notUsed, pawnBack.converted }, { "Twink", 12, {}, true })
check("pawn: read back, per rating point, with all resistances and bonus armor", pawnBack and pawnBack.weights, {
    str = 1, agi = 0.5, crit = 1, hit = 0.5, dps = 3, dps_twohand = 1, res_all = 0.5, res_arcane = 0.1, res_fire = 0.1, res_frost = 0.1,
    res_nature = 0.1, res_shadow = 0.1, armor = 0.02, armor_bonus = 0.02 })
check("pawn: quotes left out of the name, and a name always", { (Pawn.Encode("He said \"hi\"", { str = 1 })), (Pawn.Encode("", { str = 1 })) },
    { "( Pawn: v1: \"He said hi\": Strength=1 )", "( Pawn: v1: \"ItemPlanner\": Strength=1 )" })

-- As Pawn's own Forever scales are written: per percent, Class and Spec, item-type rules, stats ItemPlanner lacks.
local feral = Pawn.Decode("( Pawn: v1: \"Feral\": Class=Druid, Spec=Feral, Strength=1.3, HitRating=5.721, CritRating=5.1, SpellCritRating=7, "
    .. "MeleeDps=6, IsPlate=X, MetaSocketEffect=36, ResilienceRating=0.2, AllResist=0.2, SpellHasteRating=4, Mana=0.009, Dps=X )")
check("pawn: a scale as Pawn writes them", feral and feral.weights, {
    str = 1.3, hit = 0.572, crit = 0.5, crit_spell = 0.5, dps_melee = 6, haste = 0.4, mana = 0.009, res_all = 0.2 })
check("pawn: what was not used", feral and { feral.count, feral.notUsed }, { 8, { "IsPlate", "MetaSocketEffect", "ResilienceRating", "Dps" } })
check("pawn: spaces and line breaks", (Pawn.Decode("  (Pawn:v1:\"Spaced\":\n Strength = 2 ,\n Agility=-1 )  ") or {}).weights, { str = 2, agi = -1 })
check("pawn: older spelling", (Pawn.Decode("( Pawn: v1: \"Old\": MeleeDPS=2, TwoHandDPS=1 )") or {}).weights, { dps_melee = 2, dps_twohand = 1 })
check("pawn: spell damage and healing give damage and healing", (Pawn.Decode("( Pawn: v1: \"Heal\": Healing=1, SpellDamage=0.25 )") or {}).weights,
    { heal = 1, spelldmg = 0.25, sp = 1.25 })
check("pawn: not a Pawn string", { Pawn.Decode("hello") }, { nil, Pawn.NOT_PAWN })
check("pawn: nothing", { Pawn.Decode(nil) }, { nil, Pawn.NOT_PAWN })
check("pawn: a newer version", select(2, Pawn.Decode("( Pawn: v2: \"New\": Strength=1 )")),
    "That string is from a newer version of Pawn's format (v2). ItemPlanner reads v1.")
check("pawn: no stat ItemPlanner knows", select(2, Pawn.Decode("( Pawn: v1: \"Types\": IsPlate=X, Versatility=1 )")),
    "That Pawn string has no weights for stats ItemPlanner knows.")
-- Every built-in preset comes back the same, less the stats Pawn lacks and with bonus armor as armor.
for _, key in ipairs(Weights.ORDER) do
    local preset = Weights.PRESETS[key]
    local written, left = Pawn.Encode(key, preset)
    local expected = Weights.Copy(preset)
    for stat in pairs(preset) do
        if not Pawn.NAMES[stat] and stat ~= "sp" then expected[stat] = nil end
    end
    expected.armor_bonus = expected.armor
    local back = Pawn.Decode(written)
    check("pawn: preset " .. key .. " round trip", back and back.weights, Weights.Normalize(expected))
    check("pawn: preset " .. key .. " left out", #left, (function()
        local n = 0
        for stat in pairs(preset) do
            if not Pawn.NAMES[stat] and stat ~= "sp" and stat ~= "armor_bonus" then n = n + 1 end
        end
        return n
    end)())
end
check("pawn: every weapon kind has a Pawn name", (function()
    local missing = {}
    for key in pairs(Stats.WEAPON_KIND_KEYS) do
        if not Pawn.NAMES[key] then missing[#missing + 1] = key end
    end
    return missing
end)(), {})

-- ------------------------------------------------------------------ text
local Format = ns.Format
check("number whole", Format.Number(12), "12")
check("number tenth", Format.Number(12.46), "12.5")
check("money", { Format.Money(123456), Format.Money(120000), Format.Money(2501234), Format.Money(3456), Format.Money(56), Format.Money(0) },
    { "12g 34s", "12g", "250g", "34s", "56c", "0c" })
check("diff up", Format.Diff(3.5), "|cff20ff20+3.5|r")
check("diff down", Format.Diff(-2), "|cffff4040-2|r")
check("diff none", Format.Diff(0.01), "|cff9d9d9d0|r")
check("stats text", Format.Stats({ sta = 3, agi = 3, armor = 36, dmgmin = 1, dmgmax = 2 }), "agi 3, armor 36, sta 3")
check("stats text leaves the weapon kinds out", Format.Stats(Stats.AddWeaponKinds({ dps = 10, speed = 2 }, 17)), "dps 10, speed 2")
check("stats text leaves a shield's own block out", Format.Stats({ armor = 2964, blockvalue = 70, shieldblock = 55 }), "armor 2964, blockvalue 70")
check("item tags", Format.Tags(wrist), "lvl 18 | BoE | " .. wrist[F.LABEL])
check("coloured name", Format.ColoredName(D, wrist, 12721), "|cff1eff00Wrangler's Wristbands of the Monkey|r")

-- ------------------------------------------------------------------ worn items
local Equipped = ns.Equipped
local function parsed(link)
    local id, bonuses = Equipped.ParseLink(link)
    return { id, bonuses }
end
check("link: chat link", parsed("|cff1eff00|Hitem:15331::::::::19::::1:12721:::|h[Wrangler's Wristbands of the Monkey]|h|r"), { 15331, { 12721 } })
check("link: bare", parsed("item:12640"), { 12640, {} })
check("link: our own", parsed(Stats.Link(15331, 12721)), { 15331, { 12721 } })
check("link: two bonuses", parsed("item:15331::::::::60::::2:999:12721"), { 15331, { 999, 12721 } })
check("link: not a link", parsed("hello"), { nil, nil })
check("suffix from bonuses", Equipped.SuffixOf(D, wrist, { 999, 12721 }), 12721)
check("no suffix on a plain item", Equipped.SuffixOf(D, helm, { 12721 }), nil)
local wornStats, wornID, wornBonus = Equipped.StatsOfLink(D, "item:15331::::::::19::::1:12721")
check("worn stats from the database", { wornStats, wornID, wornBonus }, { { armor = 36, agi = 3, sta = 3 }, 15331, 12721 })
