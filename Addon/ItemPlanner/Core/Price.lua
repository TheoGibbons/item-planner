-- Auction prices, from Auctionator when it is installed and has seen the item. Shown on the rows of items that
-- bind on equip, the only gear that can be bought ("AH 12g 34s"). Auctionator's own tooltip lines already show
-- its prices on item tooltips, so the rows are where this adds something.

local _, ns = ...

local Price = {}
ns.Price = Price

local CALLER = "ItemPlanner" -- Auctionator asks callers for their addon's name

local function api()
    local a = Auctionator and Auctionator.API and Auctionator.API.v1
    return type(a) == "table" and a or nil
end

-- The price in copper of an item with a suffix, or nil when Auctionator is missing or has no price. Auctionator
-- needs the game to have loaded the item to tell suffixes apart, so a row may show its price only once the item
-- has loaded.
function Price.Of(id, bonus)
    local a = api()
    if not (id and a and a.GetAuctionPriceByItemLink) then
        return nil
    end
    local ok, price = pcall(a.GetAuctionPriceByItemLink, CALLER, ns.Stats.Link(id, bonus))
    if ok and type(price) == "number" and price > 0 then
        return price
    end
    return nil
end

-- Redraws the rows when Auctionator has new prices.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local a = api()
    if a and a.RegisterForDBUpdate then
        pcall(a.RegisterForDBUpdate, CALLER, function()
            if ns.UI and ns.UI.RedrawAll then
                ns.UI.RedrawAll()
            end
        end)
    end
end)
