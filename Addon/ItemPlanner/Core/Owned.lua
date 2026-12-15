-- What the character has: worn, in the bags or in the bank. Matched by item and suffix. Read again after gear,
-- bags or the bank change, and only when asked for.
--
-- The bank can only be read while it is open, so what is in it is noted then, and again as it changes while
-- open, and kept per character (ItemPlannerDB.chars[<name>].bank = { "item:...", ... }). Items can only leave
-- the bank while it is open, so the note stays right until the bank is next opened.

local _, ns = ...

local Owned = {}
ns.Owned = Owned

local cache
local bankOpen = false
local RANK = { worn = 1, bags = 2, bank = 3 } -- where an item counts when it is in two places

function Owned.Key(id, bonus)
    return id .. ":" .. (bonus or 0)
end

local function add(data, link, where, out)
    local id, bonuses = ns.Equipped.ParseLink(link)
    local item = id and data.items[id]
    if not item then
        return
    end
    local bonus = ns.Equipped.SuffixOf(data, item, bonuses)
    local key = Owned.Key(id, bonus)
    local had = out.exact[key]
    if not had or RANK[where] < RANK[had] then
        out.exact[key] = where
    end
    out.base[id] = out.base[id] or {}
    out.base[id][bonus or 0] = true
end

-- { exact = { ["id:bonus"] = "worn" | "bags" | "bank" }, base = { [id] = { [bonus or 0] = true } } }
function Owned.Scan(data)
    local out = { exact = {}, base = {} }
    for slotID = 1, 19 do
        local link = GetInventoryItemLink("player", slotID)
        if link then
            add(data, link, "worn", out)
        end
    end
    local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, lastBag do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link then
                add(data, link, "bags", out)
            end
        end
    end
    local c = ns.db and ns.Profile.Get()
    for _, link in ipairs(c and c.bank or {}) do
        add(data, link, "bank", out)
    end
    return out
end

-- The bank's container IDs: the bank itself, then its bags, or its tabs on clients that have tabs. Found the
-- way RXPGuides finds them on this client.
function Owned.BankContainers()
    local index = Enum and Enum.BagIndex
    local main = _G.BANK_CONTAINER or (index and (index.Bank or index.CharacterBankTab_1)) or -1
    local ids = { main }
    local prefix = index and (index.CharacterBankTab_1 and "CharacterBankTab_" or index.BankBag_1 and "BankBag_")
    if prefix then
        local i = 1
        while index[prefix .. i] do
            if index[prefix .. i] ~= main then
                ids[#ids + 1] = index[prefix .. i]
            end
            i = i + 1
        end
    else
        local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 0) - 1 do
            ids[#ids + 1] = bag
        end
    end
    return ids
end

-- Notes what is in the bank now, for this character. Only while the bank is open.
function Owned.NoteBank()
    local links = {}
    for _, bag in ipairs(Owned.BankContainers()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            local body = link and link:match("|H(item:[^|]+)|h")
            if body then
                links[#links + 1] = body
            end
        end
    end
    ns.Profile.Get().bank = links
    cache = nil
end

function Owned.Get(data)
    cache = cache or Owned.Scan(data)
    return cache
end

function Owned.Invalidate()
    cache = nil
end

-- "worn", "bags" or "bank" for this item with this suffix, "other" when only another suffix of it is there,
-- or nil.
function Owned.Status(data, id, bonus)
    local o = Owned.Get(data)
    local where = o.exact[Owned.Key(id, bonus)]
    if where then
        return where
    end
    if o.base[id] then
        return "other"
    end
    return nil
end

-- The names of the item's other suffixes that the character has ("of the Bear").
function Owned.OtherSuffixes(data, id, bonus)
    local names = {}
    for b in pairs(Owned.Get(data).base[id] or {}) do
        if b ~= (bonus or 0) then
            local def = data.bonuses[b]
            names[#names + 1] = def and def[1] or "no suffix"
        end
    end
    table.sort(names)
    return names
end

local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    end
    if bankOpen and ns.db and event ~= "PLAYER_EQUIPMENT_CHANGED" then
        Owned.NoteBank()
    end
    Owned.Invalidate()
end)
