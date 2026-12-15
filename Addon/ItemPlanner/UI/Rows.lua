-- Rows of the result lists, shared by the main window, the slot window and the gear list window.
--
-- A list is a ScrollBox whose rows are plain Buttons, recycled between four kinds of element:
--   { kind = "header", slot, count, equipped, showMore }   a slot group's title and what is worn there (or the
--                                                         list's pick); title and info replace both if given,
--                                                         and explain = { title, text } is its tooltip
--   { kind = "item", slot, result, equipped, level }       one item (with its best or a chosen suffix); with
--                                                         level, an item available only above it says so in red
--   { kind = "choice", results, title, detail, power, best }  one way to fill the hands: one or two items
--                                                         together, as in "Two-hander or a pair?" (UI/MainWindow.lua)
--   { kind = "note", text }                                a line of text, such as "nothing fits"; a long one
--                                                         wraps, and its row is as tall as its lines need
-- Items and notes may carry listEntry = { list, slot, index, role, why }: a row of the gear list window, with
-- its own right-click menu. noDiff = true leaves out the difference from what is worn.
-- Every element sets or clears every part of the row, because a frame can come back as another kind.

local _, ns = ...
local F, Format, UI = ns.F, ns.Format, ns.UI

local Rows = {}
UI.Rows = Rows

Rows.ITEM_HEIGHT, Rows.HEADER_HEIGHT, Rows.NOTE_HEIGHT = 36, 26, 30
-- A note's text keeps this far from the row's sides, and its row has this much room above and below the lines
-- together.
local NOTE_MARGIN, NOTE_PADDING = 8, 12

-- Where a row's tooltip opens: above the row, at its right unless its list says otherwise (Rows.CreateList).
local function anchorOf(row)
    return row.tooltipAnchor or "ANCHOR_RIGHT"
end

local QUESTION_MARK = 134400

-- The tick on an item's icon: green when the character has it (worn or in the bags), gold when marked
-- "I have this", grey when the character has the item with another suffix. Different colours, so the
-- automatic and the manual tick cannot be confused (plan, section 3: the default).
local TICK_OWNED = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TICK_MARKED = "Interface\\Buttons\\UI-CheckBox-Check"
Rows.TICKS = {
    owned = { texture = TICK_OWNED, grey = false },
    marked = { texture = TICK_MARKED, grey = false },
    other = { texture = TICK_OWNED, grey = true },
}

-- Measures a note's text: a font string like the rows' own that is never shown.
local measure

-- How tall a note's row is in a list of this width: room for every line of the text once it wraps, and never
-- less than a one-line note. A width that is not known yet gives the one-line height.
function Rows.NoteHeight(text, width)
    if not width or width <= 2 * NOTE_MARGIN then
        return Rows.NOTE_HEIGHT
    end
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        measure:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        measure:SetJustifyH("LEFT")
        measure:SetWordWrap(true)
        measure:Hide()
    end
    measure:SetWidth(width - 2 * NOTE_MARGIN)
    measure:SetText(text or "")
    local height = measure:GetStringHeight() or 0
    return math.max(Rows.NOTE_HEIGHT, math.ceil(height) + NOTE_PADDING)
end

-- A row's height. width: the list's, which says where a note wraps.
function Rows.Extent(_, element, width)
    if element.kind == "header" then
        return Rows.HEADER_HEIGHT
    elseif element.kind == "note" then
        return Rows.NoteHeight(element.text, width)
    end
    return Rows.ITEM_HEIGHT
end

local function build(row)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(1, 1, 1, 0.08)

    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetAllPoints()
    row.band:SetColorTexture(1, 0.82, 0, 0.12)

    -- Blue: the item, with this suffix, is on the selected gear list.
    row.listBand = row:CreateTexture(nil, "BACKGROUND")
    row.listBand:SetAllPoints()
    row.listBand:SetColorTexture(0.4, 0.73, 1, 0.14)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 4, 0)

    -- The second item of a pair, in a choice row.
    row.icon2 = row:CreateTexture(nil, "ARTWORK")
    row.icon2:SetSize(30, 30)
    row.icon2:SetPoint("LEFT", row.icon, "RIGHT", 3, 0)

    row.tick = row:CreateTexture(nil, "OVERLAY")
    row.tick:SetSize(16, 16)
    row.tick:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 5, -4)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
    row.name:SetPoint("RIGHT", row, "RIGHT", -96, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
    row.detail:SetPoint("RIGHT", row, "RIGHT", -96, 0)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    row.detail:SetTextColor(0.7, 0.7, 0.7)

    row.power = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.power:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
    row.power:SetJustifyH("RIGHT")

    row.diff = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.diff:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
    row.diff:SetJustifyH("RIGHT")

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.title:SetJustifyH("LEFT")

    row.wearing = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.wearing:SetPoint("LEFT", row.title, "RIGHT", 10, 0)
    row.wearing:SetPoint("RIGHT", row, "RIGHT", -96, 0)
    row.wearing:SetJustifyH("LEFT")
    row.wearing:SetWordWrap(false)

    row.more = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.more:SetSize(84, 20)
    row.more:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.more:SetText("Show more")
    row.more:SetScript("OnClick", function(self)
        local element = self:GetParent().element
        if element and element.slot then
            UI.Slot.Open(element.slot)
        end
    end)

    -- The note fills the row, so a long one wraps inside it. Held only by its left and right sides, the game
    -- cut it off at one line with "..." (the user, 2026-12-14).
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.note:SetPoint("TOPLEFT", row, "TOPLEFT", NOTE_MARGIN, -2)
    row.note:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -NOTE_MARGIN, 2)
    row.note:SetJustifyH("LEFT")
    row.note:SetJustifyV("MIDDLE")
    row.note:SetWordWrap(true)

    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnEnter", Rows.OnEnter)
    row:SetScript("OnLeave", Rows.OnLeave)
    row:SetScript("OnClick", Rows.OnClick)
    row:SetScript("OnDragStart", Rows.OnDragStart)
    row:SetScript("OnDragStop", Rows.OnDragStop)
    row:SetScript("OnReceiveDrag", Rows.OnReceiveDrag)
    row.built = true
end

local ITEM_PARTS = { "icon", "name", "detail", "power", "diff" }
local HEADER_PARTS = { "band", "title", "wearing", "more" }

local function showParts(row, kind)
    local itemLike = kind == "item" or kind == "choice"
    for _, key in ipairs(ITEM_PARTS) do
        row[key]:SetShown(itemLike)
    end
    for _, key in ipairs(HEADER_PARTS) do
        row[key]:SetShown(kind == "header")
    end
    row.note:SetShown(kind == "note")
    row.highlight:SetShown(itemLike)
    row.icon2:SetShown(false)
    row.tick:SetShown(false)
    row.listBand:SetShown(false)
end

-- The name and detail lines start after the last icon shown.
local function placeText(row, lead)
    row.name:SetPoint("TOPLEFT", lead, "TOPRIGHT", 6, -1)
    row.detail:SetPoint("BOTTOMLEFT", lead, "BOTTOMRIGHT", 6, 1)
end

local function iconOf(id)
    return (C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or QUESTION_MARK
end

-- A choice row: the items' icons, their names joined by "+", what they are, and their power together, with
-- "better" under the power of the choice that has more.
local function initChoice(row, element)
    local data = ns.data
    local names = {}
    for i, r in ipairs(element.results) do
        names[i] = Format.ColoredName(data, r.item, r.bonus)
    end
    local first, second = element.results[1], element.results[2]
    row.icon:SetTexture(iconOf(first.id))
    if second then
        row.icon2:SetTexture(iconOf(second.id))
        row.icon2:Show()
    end
    placeText(row, second and row.icon2 or row.icon)
    row.name:SetText(table.concat(names, " |cffb0b0b0+|r "))
    row.detail:SetText(element.detail or "")
    row.power:SetText(Format.Number(Rows.Round(element.power)))
    row.diff:SetText(element.best and "|cff1eff00better|r" or "")
end

-- Which tick an item row shows: "owned", "marked", "other" or nil.
function Rows.TickOf(data, r)
    local status = ns.Owned.Status(data, r.id, r.bonus)
    if status == "worn" or status == "bags" or status == "bank" then
        return "owned"
    elseif ns.Profile.HasMark(r.id, r.bonus) then
        return "marked"
    elseif status == "other" then
        return "other"
    end
    return nil
end

-- The game's own link for an item and suffix, which chat and the dressing room accept. nil (and the game is
-- asked to load the item) until the game has it.
function Rows.ItemLink(id, bonus)
    local _, link = C_Item.GetItemInfo(ns.Stats.Link(id, bonus))
    if link then
        return link
    end
    C_Item.RequestLoadItemDataByID(id)
    return nil
end

-- "Worn: [Item] power 5.2", or "Nothing worn" when the slot is empty. With a gear list selected that has
-- items for the slot: "Pick: [Item] power 5.2" (Lists.ComparePick).
function Rows.WearingText(slot, equipped)
    if equipped and equipped.fromList then
        if not equipped.item then
            return "|cff9d9d9dA pick on the list is still to be made|r"
        end
        local label = ns.Lists.SLOT[equipped.listSlot].picks > 1 and "Weaker pick: " or "Pick: "
        return "|cff66bbff" .. label .. "|r" .. Format.ColoredName(ns.data, equipped.item, equipped.bonus)
            .. " |cffb0b0b0power " .. Format.Number(Rows.Round(equipped.power)) .. "|r"
    end
    if not equipped or not equipped.link then
        if #(ns.SLOT_INVENTORY[slot] or {}) > 1 then
            return "|cff9d9d9dA slot is empty|r"
        end
        return "|cff9d9d9dNothing worn|r"
    end
    local label = #(ns.SLOT_INVENTORY[slot] or {}) > 1 and "Weaker worn: " or "Worn: "
    return label .. equipped.link .. " |cffb0b0b0power " .. Format.Number(Rows.Round(equipped.power)) .. "|r"
end

function Rows.Round(v)
    return math.floor(v * 10 + 0.5) / 10
end

-- The grey second line of an item row: level, tags, the auction price of a bind-on-equip item when Auctionator
-- has one, where it comes from, and a red note when the game's own stats for it differ (Core/Live.lua). In the
-- gear list window it
-- starts with "pick" or "alternative" (in red with the reason when a pick does not count) and the planned
-- enchant in green (in red when it does not count); elsewhere it ends with "on <list>" when the item is on the
-- selected list. level: the level the list is for, when it also holds items above that; their level is in red.
function Rows.DetailText(result, entry, onList, level)
    local parts = {}
    if entry then
        if entry.why then
            parts[1] = ("|cffff6060%s, not counted: %s|r"):format(entry.role, entry.why)
        elseif entry.role == "pick" then
            parts[1] = "|cff66bbffpick|r"
        else
            parts[1] = entry.role
        end
        if entry.enchant then
            local text = ns.Enchants.Text(ns.data, entry.enchant)
            parts[#parts + 1] = entry.enchantWhy and ("|cffff6060%s: %s|r"):format(text, entry.enchantWhy)
                or ("|cff1eff00%s|r"):format(text)
        end
    end
    local levelText = Format.Level(result.item)
    if level and result.item[F.AVAILABLE] > level then
        levelText = "|cffff6060" .. levelText .. "|r"
    end
    parts[#parts + 1] = levelText
    for _, tag in ipairs(Format.TagList(result.item)) do
        parts[#parts + 1] = tag
    end
    if ns.HasBit(result.item[F.FLAGS], ns.FLAG.BOE) then
        local price = ns.Price.Of(result.id, result.bonus)
        if price then
            parts[#parts + 1] = "AH " .. Format.Money(price)
        end
    end
    parts[#parts + 1] = result.item[F.LABEL]
    if result.ignored then
        parts[#parts + 1] = "ignored"
    end
    local diffs = result.id and ns.data and ns.data.items[result.id] and ns.Live.Check(ns.data, result.id, result.bonus)
    if diffs and #diffs > 0 then
        parts[#parts + 1] = "|cffff6060the game's stats differ|r"
    end
    if onList then
        parts[#parts + 1] = "|cff66bbffon " .. onList .. "|r"
    end
    return table.concat(parts, "  ·  ")
end

function Rows.Init(row, element)
    if not row.built then
        build(row)
        row.itemPlannerShowsPower = true -- so Core/Tooltip.lua adds no power line of its own
    end
    row.element = element
    showParts(row, element.kind)
    row:SetAlpha(1)
    if element.kind == "header" then
        local text = element.title or ns.SLOT_LABELS[element.slot] or element.slot
        if not element.title and ns.BY_ITEM_LEVEL[element.slot] then
            text = text .. " |cffb0b0b0(by item level)|r"
        end
        row.title:SetText(text)
        row.wearing:SetText(element.info or Rows.WearingText(element.slot, element.equipped))
        row.more:SetShown(element.showMore == true)
        row.more:SetText(("Show all %d"):format(element.count or 0))
    elseif element.kind == "note" then
        row.note:SetText(element.text or "")
    elseif element.kind == "choice" then
        initChoice(row, element)
    else
        local r = element.result
        local data = ns.data
        local entry = element.listEntry
        local _, shown = UI.ShownList()
        local onList = not entry and shown and ns.Lists.Find(shown, r.id, r.bonus) and shown.name or nil
        row.icon:SetTexture(iconOf(r.id))
        placeText(row, row.icon)
        row.name:SetText(Format.ColoredName(data, r.item, r.bonus))
        row.detail:SetText(Rows.DetailText(r, entry, onList, element.level))
        row.listBand:SetShown(onList ~= nil)
        local power = Rows.Round(r.power)
        if ns.BY_ITEM_LEVEL[element.slot] then
            row.power:SetText("ilvl " .. r.item[F.ITEMLEVEL])
            row.diff:SetText("|cffb0b0b0power " .. Format.Number(power) .. "|r")
        else
            row.power:SetText(Format.Number(power))
            local worn = element.equipped and element.equipped.power or 0
            row.diff:SetText(element.noDiff and "" or Format.Diff(Rows.Round(r.power - worn)))
        end
        if r.ignored or (entry and entry.why) then
            row:SetAlpha(0.45)
        elseif entry and entry.role ~= "pick" then
            row:SetAlpha(0.75)
        end
        row.tickKind = Rows.TickOf(data, r)
        local tick = Rows.TICKS[row.tickKind]
        if tick then
            row.tick:SetTexture(tick.texture)
            row.tick:SetDesaturated(tick.grey)
            row.tick:SetAlpha(tick.grey and 0.7 or 1)
            row.tick:Show()
        end
    end
end

-- Why an item's level is marked as an estimate ("~lvl 10"). An item that needs a profession skill and no
-- level has the level its skill can be reached at (DatabaseBuilder/src/Availability.php).
function Rows.EstimateText(item)
    if ns.HasBit(item[F.FLAGS], ns.FLAG.REQ_PROF) then
        return "The level is an estimate: the earliest its profession skill can be reached. The item's own tooltip says the skill."
    end
    return "The level is an estimate: nothing on record says when it can be had."
end

-- Tooltip lines saying whether the character has the item.
local function ownedLines(r)
    local data = ns.data
    local status = ns.Owned.Status(data, r.id, r.bonus)
    if status == "worn" then
        GameTooltip:AddLine("You are wearing this.", 0.2, 1, 0.2)
    elseif status == "bags" then
        GameTooltip:AddLine("You have this in your bags.", 0.2, 1, 0.2)
    elseif status == "bank" then
        GameTooltip:AddLine("You have this in your bank.", 0.2, 1, 0.2)
    elseif status == "other" then
        GameTooltip:AddLine(("You have it with another suffix: %s."):format(
            table.concat(ns.Owned.OtherSuffixes(data, r.id, r.bonus), ", ")), 0.7, 0.7, 0.7, true)
    end
    if ns.Profile.HasMark(r.id, r.bonus) then
        GameTooltip:AddLine("Marked: I have this.", 1, 0.82, 0)
    end
end

function Rows.OnEnter(row)
    local element = row.element
    if not element or UI.Drag.Current() then
        return
    end
    if element.kind == "header" then
        local cmp = element.equipped
        local link = cmp and ((cmp.fromList and cmp.id and ns.Stats.Link(cmp.id, cmp.bonus)) or cmp.link)
        if link then
            GameTooltip:SetOwner(row, anchorOf(row))
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        elseif element.explain then
            GameTooltip:SetOwner(row, anchorOf(row))
            GameTooltip:SetText(element.explain.title, 1, 1, 1)
            GameTooltip:AddLine(element.explain.text, 1, 0.82, 0, true)
            GameTooltip:Show()
        end
        return
    end
    if element.kind == "choice" then
        Rows.ChoiceTooltip(row, element)
        return
    end
    if element.kind ~= "item" then
        return
    end
    local r = element.result
    C_Item.RequestLoadItemDataByID(r.id) -- so the link is ready for Shift- or Ctrl-click
    GameTooltip:SetOwner(row, anchorOf(row))
    GameTooltip:SetHyperlink(ns.Stats.Link(r.id, r.bonus))
    GameTooltip:AddLine(" ")
    local power = Format.Number(Rows.Round(r.power))
    if element.noDiff then
        GameTooltip:AddLine("ItemPlanner: power " .. power, 0.2, 1, 0.6)
    else
        local cmp = element.equipped
        GameTooltip:AddLine(("ItemPlanner: power %s (%s than %s)"):format(power,
            Format.Diff(Rows.Round(r.power - (cmp and cmp.power or 0))), cmp and cmp.fromList and "the list's pick" or "worn"),
            0.2, 1, 0.6)
    end
    local le = element.listEntry
    if le and le.enchant then
        local text = ns.Enchants.Text(ns.data, le.enchant)
        if le.enchantWhy then
            GameTooltip:AddLine(("Enchant: %s (%s, so it does not count)"):format(text, le.enchantWhy), 1, 0.38, 0.38, true)
        else
            GameTooltip:AddLine(("Enchant: %s, power %s"):format(text, Format.Number(Rows.Round(le.enchantPower or 0))), 0.12, 1, 0)
            GameTooltip:AddLine("  " .. ns.Enchants.SourceText(ns.Enchants.SourceFor(ns.data, le.enchant, r.item, le.list.class, le.list.level)),
                0.8, 0.8, 0.8, true)
            if ns.Enchants.HasExtra(ns.data, le.enchant) then
                GameTooltip:AddLine("  It also does something the power does not count.", 0.8, 0.8, 0.8, true)
            end
            if ns.Enchants.TextDiffers(ns.data, le.enchant) then
                GameTooltip:AddLine("  " .. Rows.TEXT_DIFFERS, 0.8, 0.8, 0.8, true)
            end
        end
    end
    GameTooltip:AddLine("Comes from:", 1, 0.82, 0)
    for _, line in ipairs(ns.data.sources and ns.data.sources[r.id] or { r.item[F.LABEL] }) do
        GameTooltip:AddLine("  " .. line, 1, 1, 1, true)
    end
    if ns.HasBit(r.item[F.FLAGS], ns.FLAG.ESTIMATED) then
        GameTooltip:AddLine(Rows.EstimateText(r.item), 0.7, 0.7, 0.7, true)
    end
    ownedLines(r)
    local diffs = ns.Live.Check(ns.data, r.id, r.bonus)
    if diffs and #diffs > 0 then
        GameTooltip:AddLine("The game's stats differ from the database (the power uses the database's):", 1, 0.38, 0.38, true)
        for _, line in ipairs(diffs) do
            GameTooltip:AddLine("  " .. line, 1, 0.38, 0.38)
        end
    end
    GameTooltip:AddLine("Shift-click to link it, Ctrl-click to try it on, right-click for more.", 0.6, 0.6, 0.6, true)
    if element.listEntry then
        GameTooltip:AddLine("Drag it up or down the list to reorder.", 0.6, 0.6, 0.6, true)
    else
        GameTooltip:AddLine("Drag it onto the gear list window to put it on the list.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

function Rows.OnLeave()
    GameTooltip:Hide()
end

-- A choice row's tooltip: each item and its power, the power together, and the explanation.
function Rows.ChoiceTooltip(row, element)
    for _, r in ipairs(element.results) do
        C_Item.RequestLoadItemDataByID(r.id) -- so the links are ready for Shift- or Ctrl-click
    end
    GameTooltip:SetOwner(row, anchorOf(row))
    GameTooltip:SetText(element.title or "", 1, 1, 1)
    for _, r in ipairs(element.results) do
        GameTooltip:AddLine(("%s: power %s"):format(Format.ColoredName(ns.data, r.item, r.bonus),
            Format.Number(Rows.Round(r.power))), 1, 1, 1)
    end
    if #element.results > 1 then
        GameTooltip:AddLine("Together: power " .. Format.Number(Rows.Round(element.power)), 0.2, 1, 0.6)
    end
    if element.explain then
        GameTooltip:AddLine(element.explain, 1, 0.82, 0, true)
    end
    GameTooltip:AddLine(#element.results > 1 and "Shift-click to link them, Ctrl-click to try them on."
        or "Shift-click to link it, Ctrl-click to try it on.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

-- Shift-click links the item in chat and Ctrl-click tries it on, through the game's own handler, as
-- everywhere else in the game. On a slot header they act on the worn item, or the list's pick; on a choice
-- row, on each of its items.
local function modifiedClick(element)
    if element.kind == "choice" then
        local links, missing = {}, false
        for i, r in ipairs(element.results) do
            links[i] = Rows.ItemLink(r.id, r.bonus) or false -- asks the game for any it does not have yet
            missing = missing or not links[i]
        end
        if missing then
            ns.Print("the game is still loading those items. Try again in a moment.")
            return
        end
        for _, link in ipairs(links) do
            HandleModifiedItemClick(link)
        end
        return
    end
    local id, bonus, link
    if element.kind == "item" then
        id, bonus = element.result.id, element.result.bonus
    elseif element.kind == "header" and element.equipped then
        if element.equipped.fromList then
            id, bonus = element.equipped.id, element.equipped.bonus
        else
            link = element.equipped.link
        end
    end
    if id then
        link = Rows.ItemLink(id, bonus)
        if not link then
            ns.Print("the game is still loading that item. Try again in a moment.")
            return
        end
    end
    if link then
        HandleModifiedItemClick(link)
    end
end

-- Puts the item on a list, or takes it off, and says why when it cannot go on.
local function toggleOnList(list, slot, r)
    return function()
        if ns.Lists.Find(list, r.id, r.bonus, slot) then
            ns.Lists.RemoveItem(list, slot, r.id, r.bonus)
        else
            local ok, message = ns.Lists.Add(ns.data, list, slot, r.id, r.bonus)
            if not ok then
                ns.Print(message)
            end
        end
        UI.RefreshAll()
    end
end

-- One tick box per slot the item can go in: "On 19 Twink", or "On 19 Twink: main hand" and "...: off hand"
-- for a one-hander.
local function listCheckboxes(parent, list, text, r, group)
    local slots = ns.Lists.SlotsFor(group)
    for _, slot in ipairs(slots) do
        local label = text
        if #slots > 1 then
            label = label .. ": " .. ns.Lists.SLOT[slot].label:lower()
        end
        parent:CreateCheckbox(label, function()
            return ns.Lists.Find(list, r.id, r.bonus, slot) ~= nil
        end, toggleOnList(list, slot, r))
    end
end

-- The gear list part of a result's menu: the list the gear list window shows first (while it is open), then
-- a submenu with the others and a new list made with this item on it.
local function listEntries(root, element)
    local r = element.result
    local group = ns.Lists.GroupOf(r.item)
    if #ns.Lists.SlotsFor(group) == 0 then
        return
    end
    root:CreateDivider()
    local activeID, active = UI.ShownList()
    if active then
        listCheckboxes(root, active, "On " .. active.name, r, group)
    end
    local sub = root:CreateButton(active and "Other gear lists" or "Gear lists")
    for _, e in ipairs(ns.Lists.All()) do
        if e.id ~= activeID then
            listCheckboxes(sub, e.list, e.list.name, r, group)
        end
    end
    sub:CreateButton("New list with this item", function()
        local id = ns.Lists.Create(ns.Lists.FreeName("New list"))
        ns.Lists.Add(ns.data, ns.Lists.Get(id), ns.Lists.SlotsFor(group)[1], r.id, r.bonus)
        UI.RefreshAll()
        if UI.List then
            UI.List.Show(true)
        end
    end)
end

-- For the two enchants whose text and spell disagree (Lesser Deflection's "Defense +5" gives 2).
Rows.TEXT_DIFFERS = "The game's text for this enchant gives a different number from the spell behind it. The power counts the spell's number."

-- The Enchant submenu of an item on a gear list: no enchant, then every enchant that can go on the item,
-- strongest first under the list's weights, and a way to enchant every pick at once.
local function enchantMenu(root, element)
    local le = element.listEntry
    local entry = ns.Lists.Entries(le.list, le.slot)[le.index]
    local data = ns.data
    if not entry or not data.items[entry.id] then
        return
    end
    local options = ns.Enchants.For(data, data.items[entry.id], le.weights or {}, le.list.class, le.list.level)
    local sub = root:CreateButton(entry.enchant and ("Enchant: " .. ns.Enchants.Text(data, entry.enchant)) or "Enchant")
    if #options == 0 then
        sub:CreateTitle("No enchant can go on this item.")
        return
    end
    if sub.SetScrollMode then
        sub:SetScrollMode(480)
    end
    local function set(id)
        return function()
            local ok, message = ns.Lists.SetEnchant(data, le.list, le.slot, le.index, id)
            if UI.List and UI.List.Say then
                UI.List.Say(message, ok)
            end
            UI.RefreshAll()
        end
    end
    sub:CreateRadio("No enchant", function()
        return entry.enchant == nil
    end, set(nil))
    for _, o in ipairs(options) do
        local note = o.power ~= 0 and ("power " .. Format.Number(Rows.Round(o.power))) or "no power"
        if o.extra then
            note = note .. ", an effect not counted"
        end
        local radio = sub:CreateRadio(o.text .. "  |cffb0b0b0(" .. note .. ")|r", function()
            return entry.enchant == o.id
        end, set(o.id), o.id)
        if radio.SetTooltip then
            radio:SetTooltip(function(tooltip)
                tooltip:AddLine(o.text, 1, 1, 1)
                tooltip:AddLine(ns.Enchants.SourceText(o.source), 0.8, 0.8, 0.8, true)
                if o.extra then
                    tooltip:AddLine("It does something the power does not count.", 0.8, 0.8, 0.8, true)
                end
                if o.differs then
                    tooltip:AddLine(Rows.TEXT_DIFFERS, 0.8, 0.8, 0.8, true)
                end
            end)
        end
    end
    sub:CreateDivider()
    sub:CreateButton("The strongest enchant on every pick that has none", function()
        local n = ns.Lists.EnchantBest(data, le.list, le.weights or {})
        if UI.List and UI.List.Say then
            UI.List.Say(n > 0 and ("Planned enchants on %d %s of %s."):format(n, n == 1 and "pick" or "picks", le.list.name)
                or "Every pick has an enchant, or none adds power for the list's weights.")
        end
        UI.RefreshAll()
    end)
end

-- The menu of a row in the gear list window: reorder, enchant or remove.
local function listEntryMenu(root, element)
    local e = element.listEntry
    local list, slot, index = e.list, e.slot, e.index
    local count = #ns.Lists.Entries(list, slot)
    local function act(fn)
        return function()
            fn()
            UI.RefreshAll()
        end
    end
    if element.kind == "item" and index > 1 then
        root:CreateButton(ns.Lists.SLOT[slot].picks > 1 and "Move to the top" or "Make it the pick", act(function()
            ns.Lists.Move(list, slot, index, 1)
        end))
        root:CreateButton("Move up", act(function()
            ns.Lists.Move(list, slot, index, index - 1)
        end))
    end
    if element.kind == "item" and index < count then
        root:CreateButton("Move down", act(function()
            ns.Lists.Move(list, slot, index, index + 1)
        end))
    end
    if element.kind == "item" then
        enchantMenu(root, element)
    end
    root:CreateButton("Remove from the list", act(function()
        ns.Lists.Remove(list, slot, index)
    end))
end

-- The right-click menu: every suffix, "I have this" (this suffix) and "Ignore" (every suffix), then the
-- gear lists. In the gear list window: moving and removing, then every suffix and "I have this".
function Rows.Menu(element)
    local r = element.result
    return function(_, root)
        if not r then
            root:CreateTitle(element.text or "")
            listEntryMenu(root, element)
            return
        end
        root:CreateTitle(ns.Stats.Name(ns.data, r.item, r.bonus))
        if element.listEntry then
            listEntryMenu(root, element)
            root:CreateDivider()
        end
        if ns.Stats.Pool(ns.data, r.item) then
            root:CreateButton("Show every suffix", function()
                UI.Slot.OpenItem(element.slot, r.id)
            end)
        end
        -- Worn, in the bags or in the bank with this suffix: ticked, and greyed out, because the game says so.
        local status = ns.Owned.Status(ns.data, r.id, r.bonus)
        local owned = status == "worn" or status == "bags" or status == "bank"
        local text = "I have this"
        if status == "worn" then
            text = "I have this (wearing it)"
        elseif status == "bags" then
            text = "I have this (in your bags)"
        elseif status == "bank" then
            text = "I have this (in your bank)"
        end
        local have = root:CreateCheckbox(text, function()
            return owned or ns.Profile.HasMark(r.id, r.bonus)
        end, function()
            if owned then
                return
            end
            ns.Profile.SetHave(r.id, r.bonus, not ns.Profile.HasMark(r.id, r.bonus))
            UI.RedrawAll()
        end)
        if owned and have.SetEnabled then
            have:SetEnabled(false)
        end
        if element.listEntry then
            return
        end
        root:CreateCheckbox("Ignore", function()
            return ns.Profile.IsIgnored(r.id)
        end, function()
            ns.Profile.SetIgnored(r.id, not ns.Profile.IsIgnored(r.id))
            UI.RefreshAll()
        end)
        listEntries(root, element)
    end
end

-- Item rows can be dragged onto the gear list window (UI/Drag.lua).
function Rows.OnDragStart(row)
    local element = row.element
    if element and element.kind == "item" and element.result then
        UI.Drag.Start(element)
    end
end

function Rows.OnDragStop()
    UI.Drag.RowStopped()
end

-- An item from the bags let go on a row of the gear list window goes on the list.
function Rows.OnReceiveDrag(row)
    if UI.List and UI.List.OwnsRow and UI.List.OwnsRow(row) then
        return UI.List.ReceiveCursor(row)
    end
    return false
end

function Rows.OnClick(row, button)
    local element = row.element
    if not element then
        return
    end
    if CursorHasItem and CursorHasItem() and Rows.OnReceiveDrag(row) then
        return
    end
    if button == "LeftButton" and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
        modifiedClick(element)
    elseif button == "RightButton" and (element.kind == "item" or element.listEntry) then
        MenuUtil.CreateContextMenu(row, Rows.Menu(element))
    end
end

-- A ScrollBox list with a scroll bar inside parent, using these rows. tooltipAnchor is where its rows'
-- tooltips open: "ANCHOR_RIGHT" when not given. The gear list window, at the main window's right and so near
-- the screen's right edge, passes "ANCHOR_LEFT": to the right, the game put the worn item's tooltip between
-- the row and its own.
function Rows.CreateList(parent, tooltipAnchor)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
    box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -20, 4)
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(index, element)
        return Rows.Extent(index, element, box:GetWidth())
    end)
    view:SetElementInitializer("Button", function(row, element)
        row.tooltipAnchor = tooltipAnchor
        Rows.Init(row, element)
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    return box, bar
end

-- Shows a list of elements, keeping the scroll position when asked.
function Rows.SetElements(box, elements, keepScroll)
    local provider = CreateDataProvider(elements)
    local retain = keepScroll and ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition or nil
    box:SetDataProvider(provider, retain)
end

-- The scroll position of a list, 0 at the top, 1 at the bottom.
function Rows.GetScroll(box)
    return box.GetScrollPercentage and box:GetScrollPercentage() or 0
end

function Rows.SetScroll(box, percentage)
    if box.SetScrollPercentage and percentage then
        box:SetScrollPercentage(percentage)
    end
end

-- Every open list shows the latest search again (after an ignore, for example). The main window refreshes
-- the slot, weights and gear list windows too; the gear list window on its own when the main one is shut.
function UI.RefreshAll()
    if UI.Main and UI.Main.frame and UI.Main.frame:IsShown() then
        UI.Main.Refresh()
    elseif UI.List and UI.List.Refresh then
        UI.List.Refresh()
    end
end

-- Every open list draws its rows again without searching (a tick changed).
function UI.RedrawAll()
    if UI.Main and UI.Main.Redraw then
        UI.Main.Redraw()
    end
    if UI.Slot and UI.Slot.Redraw then
        UI.Slot.Redraw()
    end
    if UI.List and UI.List.Redraw then
        UI.List.Redraw()
    end
end
