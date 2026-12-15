-- Account-wide options, set on the addon's page in the game's options (UI/OptionsPanel.lua).
-- ItemPlannerDB.options keeps only what differs from the defaults, so a changed default reaches everyone
-- who never touched that option.
--   perSlot        items per slot in the main window's "By slot" list
--   tooltipLists   the "ItemPlanner: on <list>" line in item tooltips
--   tooltipPower   the "ItemPlanner: power 45.5 (+3.2 than worn)" line in item tooltips
-- The minimap button's shown state stays in ItemPlannerDB.minimap, with its place on the minimap (hide and
-- minimapPos, LibDBIcon's names for them: see UI/MinimapButton.lua).

local _, ns = ...

local Options = {}
ns.Options = Options

Options.DEFAULTS = { perSlot = 3, tooltipLists = true, tooltipPower = true }
Options.PER_SLOT_CHOICES = { 1, 2, 3, 4, 5, 6, 8, 10 }

function Options.Get(key)
    local saved = ns.db and ns.db.options
    local v = saved and saved[key]
    if v == nil then
        return Options.DEFAULTS[key]
    end
    return v
end

function Options.Set(key, value)
    if value == Options.DEFAULTS[key] then
        value = nil
    end
    ns.db.options[key] = value
end

-- Every option back to its default.
function Options.Reset()
    for key in pairs(ns.db.options) do
        ns.db.options[key] = nil
    end
end
