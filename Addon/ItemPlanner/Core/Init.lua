-- Namespace helpers and saved variables.

local ADDON, ns = ...

local DB_VERSION = 1

function ns.Print(msg)
    print("|cff33ff99ItemPlanner:|r " .. msg)
end

-- Saved-variable migrations: MIGRATIONS[n] upgrades a version n table to version n + 1.
local MIGRATIONS = {}

local function initDB()
    ItemPlannerDB = type(ItemPlannerDB) == "table" and ItemPlannerDB or {}
    local db = ItemPlannerDB
    db.version = db.version or DB_VERSION
    while db.version < DB_VERSION do
        MIGRATIONS[db.version](db)
        db.version = db.version + 1
    end
    db.chars = db.chars or {}
    db.presets = db.presets or {} -- the player's own weight presets, name => weights, for every character
    db.lists = db.lists or {}     -- gear lists, id => list, for every character (Core/Lists.lua)
    db.nextListID = db.nextListID or 1
    db.options = db.options or {} -- account-wide options that differ from the defaults (Core/Options.lua)
    ns.db = db
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, name)
    if name == ADDON then
        self:UnregisterEvent("ADDON_LOADED")
        initDB()
    end
end)
