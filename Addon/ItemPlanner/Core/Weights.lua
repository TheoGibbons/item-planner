-- Stat weights: the stats that can be weighted, the built-in presets, and helpers. No game calls.
--
-- Weights are per stat point (and per rating point for crit, hit and the like).
-- Keep sp = heal + spelldmg in every set of weights: the game shows "damage and healing" (sp) folded into
-- healing and spell damage on some items (Stats.FoldSpellPower), and both forms must score the same.
-- Weights.Normalize does that for weights the player types; sp has no box of its own.

local _, ns = ...

local Weights = {}
ns.Weights = Weights

-- The weights window's groups, in order, with an optional note shown under the group's name. Every stat the
-- database can hold is here except sp (worked out), dmgmin and dmgmax (shown as dps) and the percent lines the
-- builder leaves unscored.
Weights.GROUPS = {
    { name = "Primary", stats = { "str", "agi", "sta", "int", "spi" } },
    { name = "Physical attack", stats = { "ap", "rap", "feral_ap", "crit", "crit_melee", "crit_ranged", "hit", "hit_melee",
        "hit_ranged", "haste", "expertise", "armorpen" } },
    { name = "Spells", stats = { "spelldmg", "heal", "sd_arcane", "sd_fire", "sd_frost", "sd_holy", "sd_nature", "sd_shadow",
        "crit_spell", "hit_spell", "spellpen", "mp5", "mana" },
        note = "Items with \"damage and healing\" count under both Spell damage and Healing." },
    { name = "Defense", stats = { "armor", "armor_bonus", "def", "dodge", "parry", "block", "blockvalue", "resilience",
        "health", "hp5" } },
    { name = "Resistances", stats = { "res_all", "res_arcane", "res_fire", "res_frost", "res_holy", "res_nature", "res_shadow" } },
    { name = "Weapon", stats = { "dps", "speed", "weapondmg", "skill_axe", "skill_2h_axe", "skill_bow", "skill_dagger",
        "skill_fist", "skill_mace", "skill_2h_mace", "skill_polearm", "skill_sword", "skill_2h_sword" } },
    -- Copies of dps and speed made per kind of weapon (Stats.AddWeaponKinds), weighted on top of the two above.
    { name = "One kind of weapon", stats = { "dps_twohand", "speed_twohand", "dps_onehand", "speed_onehand", "dps_mainhand",
        "speed_mainhand", "dps_offhand", "speed_offhand", "dps_melee", "speed_melee", "dps_ranged", "speed_ranged" },
        note = "These add to the weapon weights above for one kind of weapon. Melee is every weapon that is not ranged." },
    { name = "Against one creature type", stats = { "ap_beast", "ap_demon", "ap_dragonkin", "ap_elemental", "ap_giant",
        "ap_humanoid", "ap_mechanical", "ap_undead", "sd_beast", "sd_demon", "sd_dragonkin", "sd_elemental", "sd_humanoid", "sd_undead" } },
    { name = "Professions", stats = { "skill_cooking", "skill_fishing", "skill_herbalism", "skill_mining", "skill_skinning" } },
}

Weights.STAT_LABELS = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack power", rap = "Ranged attack power", feral_ap = "Attack power in animal forms",
    crit = "Critical strike rating", crit_melee = "Melee critical strike rating", crit_ranged = "Ranged critical strike rating",
    hit = "Hit rating", hit_melee = "Melee hit rating", hit_ranged = "Ranged hit rating", haste = "Haste rating",
    expertise = "Expertise rating", armorpen = "Armor penetration rating",
    spelldmg = "Spell damage", heal = "Healing", sd_arcane = "Arcane spell damage", sd_fire = "Fire spell damage",
    sd_frost = "Frost spell damage", sd_holy = "Holy spell damage", sd_nature = "Nature spell damage",
    sd_shadow = "Shadow spell damage", crit_spell = "Spell critical strike rating", hit_spell = "Spell hit rating",
    spellpen = "Spell penetration", mp5 = "Mana every 5 seconds", mana = "Mana",
    armor = "Armor", armor_bonus = "Bonus armor", def = "Defense", dodge = "Dodge rating", parry = "Parry rating",
    block = "Block rating", blockvalue = "Block value", resilience = "Resilience", health = "Health",
    hp5 = "Health every 5 seconds",
    res_all = "All resistances", res_arcane = "Arcane resistance", res_fire = "Fire resistance",
    res_frost = "Frost resistance", res_holy = "Holy resistance", res_nature = "Nature resistance",
    res_shadow = "Shadow resistance",
    dps = "Weapon damage per second", speed = "Weapon speed (seconds)", weapondmg = "Weapon damage bonus",
    dps_twohand = "Two-hand damage per second", speed_twohand = "Two-hand speed (seconds)",
    dps_onehand = "One-hand damage per second", speed_onehand = "One-hand speed (seconds)",
    dps_mainhand = "Main hand damage per second", speed_mainhand = "Main hand speed (seconds)",
    dps_offhand = "Off hand damage per second", speed_offhand = "Off hand speed (seconds)",
    dps_melee = "Melee damage per second", speed_melee = "Melee speed (seconds)",
    dps_ranged = "Ranged damage per second", speed_ranged = "Ranged speed (seconds)",
    skill_axe = "Axes skill", skill_2h_axe = "Two-handed axes skill", skill_bow = "Bows skill",
    skill_dagger = "Daggers skill", skill_fist = "Fist weapons skill", skill_mace = "Maces skill",
    skill_2h_mace = "Two-handed maces skill",
    skill_polearm = "Polearms skill", skill_sword = "Swords skill", skill_2h_sword = "Two-handed swords skill",
    ap_beast = "Attack power against beasts", ap_demon = "Attack power against demons",
    ap_dragonkin = "Attack power against dragonkin", ap_elemental = "Attack power against elementals",
    ap_giant = "Attack power against giants",
    ap_humanoid = "Attack power against humanoids", ap_mechanical = "Attack power against mechanicals",
    ap_undead = "Attack power against undead", sd_beast = "Spell damage against beasts",
    sd_demon = "Spell damage against demons", sd_dragonkin = "Spell damage against dragonkin",
    sd_elemental = "Spell damage against elementals", sd_humanoid = "Spell damage against humanoids",
    sd_undead = "Spell damage against undead",
    skill_cooking = "Cooking", skill_fishing = "Fishing", skill_herbalism = "Herbalism", skill_mining = "Mining",
    skill_skinning = "Skinning",
}

-- The built-in presets: one for each class, or for each way a class is played. Each line: key, class, the
-- class's name, the spec's name (none for a class with one preset), then the words /ip top takes for it.
local BUILT_IN = {
    { "druid_balance", "DRUID", "Druid", "Balance", "balance", "moonkin", "caster" },
    { "druid_cat", "DRUID", "Druid", "Feral Cat", "cat", "feral" },
    { "druid_bear", "DRUID", "Druid", "Feral Bear", "bear", "tank" },
    { "druid_resto", "DRUID", "Druid", "Restoration", "restoration", "resto", "healer" },
    { "hunter", "HUNTER", "Hunter" },
    { "mage", "MAGE", "Mage" },
    { "paladin_holy", "PALADIN", "Paladin", "Holy", "holy", "healer" },
    { "paladin_prot", "PALADIN", "Paladin", "Protection", "protection", "prot", "tank" },
    { "paladin_ret", "PALADIN", "Paladin", "Retribution", "retribution", "ret", "dps" },
    { "priest_dps", "PRIEST", "Priest", "DPS", "dps", "shadow", "caster" },
    { "priest_healer", "PRIEST", "Priest", "Healer", "healer", "holy" },
    { "rogue", "ROGUE", "Rogue" },
    { "shaman_ele", "SHAMAN", "Shaman", "Elemental", "elemental", "ele", "caster" },
    { "shaman_enh", "SHAMAN", "Shaman", "Enhancement", "enhancement", "enh" },
    { "shaman_resto", "SHAMAN", "Shaman", "Restoration", "restoration", "resto", "healer" },
    { "warlock", "WARLOCK", "Warlock" },
    { "warrior_dps", "WARRIOR", "Warrior", "DPS", "dps" },
    { "warrior_prot", "WARRIOR", "Warrior", "Protection", "protection", "prot", "tank" },
}

-- From the lines above:
--   ORDER      every key, in menu order
--   LABELS     key => the name beside other classes' presets: "Druid: Feral Cat", "Hunter"
--   SHORT      key => the name among its own class's presets: "Feral Cat", "Hunter"
--   CLASS      key => the class it is for
--   BY_CLASS   class => its keys, in menu order
--   WORDS      class => word => key, for /ip top; SPEC_WORDS: every such word
Weights.ORDER, Weights.LABELS, Weights.SHORT, Weights.CLASS = {}, {}, {}, {}
Weights.BY_CLASS, Weights.WORDS, Weights.SPEC_WORDS = {}, {}, {}
for _, line in ipairs(BUILT_IN) do
    local key, class, className, spec = line[1], line[2], line[3], line[4]
    Weights.ORDER[#Weights.ORDER + 1] = key
    Weights.LABELS[key] = spec and (className .. ": " .. spec) or className
    Weights.SHORT[key] = spec or className
    Weights.CLASS[key] = class
    Weights.BY_CLASS[class] = Weights.BY_CLASS[class] or {}
    table.insert(Weights.BY_CLASS[class], key)
    Weights.WORDS[class] = Weights.WORDS[class] or {}
    for i = 5, #line do
        Weights.WORDS[class][line[i]] = key
        Weights.SPEC_WORDS[line[i]] = true
    end
end

-- The presets' numbers are in Core/PresetData.lua, which StatWeights/build.py writes. Do not edit them
-- here or there: change StatWeights/presets.toml and run build.py --write (StatWeights/README.md).
--
-- Damage and tank presets: stat weights calculated with the WoWSims Forever simulator
-- (https://github.com/wowsims/forever). They describe a level 60 character in pre-raid gear fighting a
-- raid boss, and one set has to do for every level. Each number is the worth of the next point, so a stat
-- that gear already has all it can use of counts for little: hit for a hunter, say.
-- Healer presets, and what the simulator has no number for (Stamina and armor for those who do not tank,
-- weapon speed): set by hand in presets.toml, with the reasons there.
-- Nothing is copied from Pawn or RestedXP, whose licences do not allow it.
--
-- Each preset's main stat is 1: spell damage for casters, Stamina for tanks, Strength or Agility for the
-- other fighters, Intellect and healing for healers. Crit, hit and the like are per rating point (14 crit,
-- 10 hit, 12 dodge, 15 parry, 5 block to 1%). A weapon's damage is weighted by kind
-- (Stats.AddWeaponKinds). Bonus armor counts as armor everywhere.
Weights.PRESETS = ns.PresetData

-- The preset a class starts with: the one for dealing damage, as most characters do while levelling.
Weights.CLASS_DEFAULT = {
    DRUID = "druid_cat", HUNTER = "hunter", MAGE = "mage", PALADIN = "paladin_ret", PRIEST = "priest_dps",
    ROGUE = "rogue", SHAMAN = "shaman_enh", WARLOCK = "warlock", WARRIOR = "warrior_dps",
}

function Weights.ForClass(class)
    local name = Weights.CLASS_DEFAULT[class] or "warrior_dps"
    return Weights.PRESETS[name], name
end

-- A built-in preset's name: among its own class's presets the spec alone ("Feral Cat"), since the class is
-- shown beside it; otherwise with the class ("Druid: Feral Cat"). nil when key is not a built-in preset.
function Weights.Label(key, class)
    if class and Weights.CLASS[key] == class then
        return Weights.SHORT[key]
    end
    return Weights.LABELS[key]
end

function Weights.Copy(w)
    local out = {}
    for k, v in pairs(w or {}) do
        out[k] = v
    end
    return out
end

-- Drops zero weights and sets sp to heal + spelldmg. Changes w and returns it.
function Weights.Normalize(w)
    w.sp = nil
    for k, v in pairs(w) do
        if v == 0 then
            w[k] = nil
        end
    end
    local sp = (w.heal or 0) + (w.spelldmg or 0)
    w.sp = sp ~= 0 and sp or nil
    return w
end

-- True when two sets of weights score every item the same (a missing weight is 0).
function Weights.Equal(a, b)
    a, b = a or {}, b or {}
    for k, v in pairs(a) do
        if (b[k] or 0) ~= v then
            return false
        end
    end
    for k, v in pairs(b) do
        if (a[k] or 0) ~= v then
            return false
        end
    end
    return true
end

-- True when a name belongs to a built-in preset (its key or either of its names, in any case), so one of
-- the player's own cannot be mistaken for it in the menu.
function Weights.IsBuiltInName(name)
    local lower = (name or ""):lower()
    for key, label in pairs(Weights.LABELS) do
        if lower == key or lower == label:lower() or lower == Weights.SHORT[key]:lower() then
            return true
        end
    end
    return false
end

-- A weight as typed: up to three decimals, no trailing zeros. 0.02, 1, 1.5, -0.25
function Weights.Text(v)
    local text = ("%.3f"):format(v or 0):gsub("0+$", ""):gsub("%.$", "")
    if text == "-0" then
        return "0"
    end
    return text
end
