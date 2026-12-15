-- Lines on every item tooltip in the game (bags, vendors, chat links, loot, other addons' windows), through the
-- game's tooltip data processor, as AtlasLoot does on this client:
--   "ItemPlanner: power 45.5 (+3.2 than worn)": the item's power under the main window's class, level and
--     weights, against what is worn in its slot (the weaker of two rings or trinkets). Only on gear that class
--     can use. A random-suffix item seen without its suffix shows its best one: "power up to 48.1". It needs
--     the item database, so the first such tooltip loads it (53 ms and 10 MB in game, 2026-12-09), never in
--     combat. The addon's own rows show power themselves, so their tooltips do not get the line.
--   "ItemPlanner: on 19 Twink" when the item is on one of the player's gear lists. Needs no database: list
--     entries carry their item and suffix.
-- The options page turns each off (ns.Options "tooltipPower" and "tooltipLists").

local _, ns = ...
local F = ns.F

local Tooltip = {}
ns.Tooltip = Tooltip

local LIST_COLOR = { 0.4, 0.73, 1 }
local POWER_COLOR = { 0.2, 1, 0.6 } -- as on the addon's own rows

local slotOf -- inventory type => slot group, made on first use
local loadFailed

local function slotOfInvType(invType)
    if not slotOf then
        slotOf = {}
        for slot, invTypes in pairs(ns.SLOTS) do
            for _, t in ipairs(invTypes) do
                slotOf[t] = slot
            end
        end
    end
    return slotOf[invType]
end

local function round(v)
    return math.floor(v * 10 + 0.5) / 10
end

-- The item database, loaded if need be. Nil in combat until it has loaded (loading stalls the game for a
-- moment), and nil for good once it has failed to load.
local function database()
    if ns.data then
        return ns.data
    end
    if loadFailed or (InCombatLockdown and InCombatLockdown()) then
        return nil
    end
    local data = ns.Data.Load()
    loadFailed = data == nil
    return data
end

-- True when the item, with this suffix, is worn in one of the slot group's equipment slots.
local function isWorn(data, item, slot, id, bonus)
    for _, slotID in ipairs(ns.SLOT_INVENTORY[slot] or {}) do
        local wornID, wornBonuses = ns.Equipped.ParseLink(GetInventoryItemLink("player", slotID))
        if wornID == id and ns.Equipped.SuffixOf(data, item, wornBonuses) == bonus then
            return true
        end
    end
    return false
end

-- The power line for an item and the bonus IDs of its link, or nil when there is none to show.
function Tooltip.PowerLine(id, bonuses)
    local data = database()
    local item = data and data.items[id]
    local slot = item and slotOfInvType(item[F.INVTYPE])
    if not slot then
        return nil
    end
    local q = ns.Profile.Query()
    if not ns.Classes.CanUse(q.class, q.level, item) then
        return nil
    end
    local bonus = bonuses and ns.Equipped.SuffixOf(data, item, bonuses)
    local power, upTo
    if bonus or not ns.Stats.Pool(data, item) then
        power = ns.Score.Of(ns.Stats.ForItem(data, item, bonus), q.weights)
    else
        power = ns.Score.Best(data, item, q.weights)
        upTo = true
    end
    local text = ("ItemPlanner: power %s%s"):format(upTo and "up to " or "", ns.Format.Number(round(power)))
    if not upTo and isWorn(data, item, slot, id, bonus) then
        return text .. " (worn)"
    end
    local worn = ns.Equipped.ForSlot(data, slot, q.weights)
    if not worn.link then
        return text .. " (nothing worn there)"
    end
    return ("%s (%s than worn)"):format(text, ns.Format.Diff(round(power - worn.power)))
end

function Tooltip.OnItem(tooltip, tooltipData)
    if not ns.db or (tooltip.IsForbidden and tooltip:IsForbidden()) then
        return
    end
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    local showPower = ns.Options.Get("tooltipPower") and not (owner and owner.itemPlannerShowsPower)
    local showLists = ns.Options.Get("tooltipLists") and next(ns.db.lists) ~= nil
    if not (showPower or showLists) then
        return
    end
    local id, bonuses
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        id, bonuses = ns.Equipped.ParseLink(link)
    end
    id = id or (tooltipData and tooltipData.id)
    if not id then
        return
    end
    if showPower then
        local line = Tooltip.PowerLine(id, bonuses)
        if line then
            tooltip:AddLine(line, POWER_COLOR[1], POWER_COLOR[2], POWER_COLOR[3])
        end
    end
    if showLists then
        for _, line in ipairs(ns.Lists.TooltipLines(id, bonuses)) do
            tooltip:AddLine(line, LIST_COLOR[1], LIST_COLOR[2], LIST_COLOR[3])
        end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, Tooltip.OnItem)
end
