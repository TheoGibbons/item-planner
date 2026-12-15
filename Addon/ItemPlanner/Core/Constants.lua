-- Shared numbers. The item field order and flag bits must match the database builder
-- (DatabaseBuilder/src/ItemRecord.php); Data.lua checks the field names when the data loads.

local _, ns = ...

ns.DATA_FORMAT = 1

-- Positions in an item row: ItemPlannerData.items[id] = { name, quality, ... }
ns.F = {
    NAME = 1, QUALITY = 2, ITEMLEVEL = 3, REQLEVEL = 4, AVAILABLE = 5, INVTYPE = 6, CLASSID = 7, SUBCLASSID = 8,
    STATS = 9, POOL = 10, FLAGS = 11, KINDS = 12, FACTION = 13, CLASSMASK = 14, LABEL = 15,
}
ns.FIELD_NAMES = {
    "name", "quality", "itemLevel", "reqLevel", "availableFrom", "invType", "classID", "subclassID",
    "stats", "pool", "flags", "kinds", "faction", "classMask", "label",
}

ns.FLAG = {
    ESTIMATED = 1, KNOWN = 2, RANDOM_SUFFIX = 4, UNSCORED = 8, UNIQUE = 16, UNIQUE_EQUIPPED = 32,
    BOP = 64, BOE = 128, REQ_PVP = 256, REQ_REP = 512, REQ_PROF = 1024, REQ_OTHER = 2048, RAID = 4096, BOU = 8192,
    -- One per raid, only on items that come from raids alone (RAID marks any item with a raid among its sources).
    RAID_MC = 16384, RAID_ONYXIA = 32768, RAID_ZG = 65536, RAID_BWL = 131072, RAID_AQ20 = 262144, RAID_AQ40 = 524288,
    RAID_NAXX = 1048576, RAID_WORLD = 2097152,
}

ns.KIND = {
    QUEST = 1, DROP = 2, OBJECT = 4, CONTAINER = 8, VENDOR = 16, CRAFTED = 32, WORLDDROP = 64, PVP = 128, OTHER = 256,
}

ns.FACTION = { ALLIANCE = 1, HORDE = 2, BOTH = 3 }

-- Bonus flags in ItemPlannerData.bonuses[id][3].
ns.BONUS_FLAG = { CASTER_WEAPON = 1, UNSCORED_EFFECT = 2 }

-- Slot name => inventory types, in display order.
ns.SLOT_ORDER = {
    "head", "neck", "shoulder", "back", "chest", "shirt", "wrist", "hands", "waist", "legs", "feet",
    "finger", "trinket", "twohand", "onehand", "mainhand", "offhand", "shield", "holdable", "ranged", "relic",
}
ns.SLOTS = {
    head = { 1 }, neck = { 2 }, shoulder = { 3 }, shirt = { 4 }, chest = { 5, 20 }, waist = { 6 }, legs = { 7 },
    feet = { 8 }, wrist = { 9 }, hands = { 10 }, finger = { 11 }, trinket = { 12 }, onehand = { 13 }, shield = { 14 },
    ranged = { 15, 25, 26 }, back = { 16 }, twohand = { 17 }, mainhand = { 21 }, offhand = { 22 }, holdable = { 23 },
    relic = { 28 },
}
ns.SLOT_LABELS = {
    head = "Head", neck = "Neck", shoulder = "Shoulder", back = "Back", chest = "Chest", shirt = "Shirt",
    wrist = "Wrist", hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger = "Rings",
    trinket = "Trinkets", twohand = "Two-hand", onehand = "One-hand", mainhand = "Main hand", offhand = "Off hand",
    shield = "Shield", holdable = "Held in off hand", ranged = "Ranged", relic = "Relic",
}
-- Equipment slot IDs each result group is compared with. Rings and trinkets compare with the weaker of two.
ns.SLOT_INVENTORY = {
    head = { 1 }, neck = { 2 }, shoulder = { 3 }, shirt = { 4 }, chest = { 5 }, waist = { 6 }, legs = { 7 },
    feet = { 8 }, wrist = { 9 }, hands = { 10 }, finger = { 11, 12 }, trinket = { 13, 14 }, back = { 15 },
    twohand = { 16 }, onehand = { 16 }, mainhand = { 16 }, offhand = { 17 }, shield = { 17 }, holdable = { 17 },
    ranged = { 18 }, relic = { 18 },
}
-- The kinds of weapon an inventory type counts as, for weights that apply to one kind only: the stat keys its
-- damage per second and speed are copied to (Stats.AddWeaponKinds). The same kinds as Pawn's.
ns.WEAPON_KINDS = {
    [13] = { { "dps_onehand", "speed_onehand" }, { "dps_melee", "speed_melee" } },
    [17] = { { "dps_twohand", "speed_twohand" }, { "dps_melee", "speed_melee" } },
    [21] = { { "dps_mainhand", "speed_mainhand" }, { "dps_melee", "speed_melee" } },
    [22] = { { "dps_offhand", "speed_offhand" }, { "dps_melee", "speed_melee" } },
    [15] = { { "dps_ranged", "speed_ranged" } },
    [25] = { { "dps_ranged", "speed_ranged" } },
    [26] = { { "dps_ranged", "speed_ranged" } },
}
-- The game's equip locations (C_Item.GetItemInfoInstant) of the inventory types above.
ns.EQUIP_LOC_INVTYPE = {
    INVTYPE_WEAPON = 13, INVTYPE_2HWEAPON = 17, INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22,
    INVTYPE_RANGED = 15, INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26,
}

-- Groups listed by item level instead of power: their value is mostly in effects that weights cannot score.
ns.BY_ITEM_LEVEL = { trinket = true, relic = true }

-- Source kinds in menu order, with their labels.
ns.KIND_ORDER = { "QUEST", "DROP", "OBJECT", "CONTAINER", "VENDOR", "CRAFTED", "WORLDDROP", "PVP", "OTHER" }
ns.KIND_LABELS = {
    QUEST = "Quests", DROP = "Drops", OBJECT = "Chests", CONTAINER = "Containers", VENDOR = "Vendors",
    CRAFTED = "Crafted", WORLDDROP = "World drops", PVP = "PvP rewards", OTHER = "Other",
}
-- Requirement flags the sources menu can hide, with their labels.
ns.REQ_ORDER = { "REQ_PVP", "REQ_REP", "REQ_PROF", "REQ_OTHER" }
ns.REQ_LABELS = {
    REQ_PVP = "Items needing a PvP rank", REQ_REP = "Items needing a reputation",
    REQ_PROF = "Items needing a profession", REQ_OTHER = "Items with another requirement",
}
-- Raids the sources menu can hide, in the order they opened, with their labels.
ns.RAID_ORDER = { "RAID_MC", "RAID_ONYXIA", "RAID_BWL", "RAID_ZG", "RAID_AQ20", "RAID_AQ40", "RAID_NAXX", "RAID_WORLD" }
ns.RAID_LABELS = {
    RAID_MC = "Molten Core", RAID_ONYXIA = "Onyxia's Lair", RAID_BWL = "Blackwing Lair", RAID_ZG = "Zul'Gurub",
    RAID_AQ20 = "Ruins of Ahn'Qiraj", RAID_AQ40 = "Temple of Ahn'Qiraj", RAID_NAXX = "Naxxramas", RAID_WORLD = "World bosses",
}

ns.CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

ns.SLOT_ALIASES = {
    helm = "head", helmet = "head", necklace = "neck", amulet = "neck", shoulders = "shoulder", cloak = "back",
    cape = "back", robe = "chest", wrists = "wrist", bracers = "wrist", bracer = "wrist", gloves = "hands",
    hand = "hands", belt = "waist", pants = "legs", leg = "legs", boots = "feet", ring = "finger", rings = "finger",
    trinkets = "trinket", ["2h"] = "twohand", ["two-hand"] = "twohand", ["1h"] = "onehand", ["one-hand"] = "onehand",
    mh = "mainhand", ["main-hand"] = "mainhand", oh = "offhand", ["off-hand"] = "offhand", ["held"] = "holdable",
    bow = "ranged", gun = "ranged", wand = "ranged", libram = "relic", idol = "relic", totem = "relic",
}

-- Stat budget column by inventory type (RandPropPoints index 0 to 4).
ns.BUDGET_INDEX = {
    [1] = 0, [5] = 0, [7] = 0, [17] = 0, [20] = 0,
    [3] = 1, [6] = 1, [8] = 1, [10] = 1, [12] = 1,
    [2] = 2, [9] = 2, [11] = 2, [14] = 2, [16] = 2, [23] = 2,
    [13] = 3, [21] = 3, [22] = 3,
    [15] = 4, [25] = 4, [26] = 4, [28] = 4,
}

ns.CLASS_BITS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024,
}
ns.CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

ns.QUALITY_COLORS = {
    [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee",
    [5] = "ffff8000", [6] = "ffe6cc80", [7] = "ff00ccff",
}

-- True when the power-of-two bit is set in mask. Plain arithmetic, so it needs no bit library.
function ns.HasBit(mask, bitValue)
    return math.floor(mask / bitValue) % 2 == 1
end
