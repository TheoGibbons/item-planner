-- Gear lists: named plans of items per equipment slot, each with the class, level, faction and weights it is
-- for. Kept for the whole account (plan, section 3), so a list can be planned on one character for another.
-- The list the gear list window shows is each character's own choice, ItemPlannerDB.chars[<name>].list. A
-- list's class, level, faction and weights are its own, changed in the gear list window (Profile.Set and the
-- others with the list's id); the main window's search never changes them, nor they it.
--
-- ItemPlannerDB.lists[id] = {
--   v = 1,                       format version (Lists.FORMAT)
--   name = "19 Twink",
--   class = "WARRIOR", level = 19, faction = ns.FACTION.ALLIANCE or HORDE (lists saved before 2026-12-10
--                                may say BOTH, "either faction"; Profile.Settings changes that when read),
--   preset, weights              as in the search settings (Profile): the preset, and unsaved changes to it
--   slots = { finger = { { id = 15331, bonus = 12721 }, { id = 19 } }, wrist = { { id = 1, enchant = 1885 } } }
--                                items per equipment slot in the player's order: the first is the pick (the
--                                first two for rings and trinkets), the rest are alternatives. enchant is the
--                                enchant planned for that item (Core/Enchants.lua); it moves with the item.
--   talents = "19552*5,19583*3"  the talent plan, in the order the points are taken (Core/Talents.lua); nil
--                                for none. It is for the list's class: after the class is changed it reads
--                                as no plan, and comes back with the class until a new plan is made.
-- }

local _, ns = ...
local F, FLAG = ns.F, ns.FLAG

local Lists = {}
ns.Lists = Lists

Lists.FORMAT = 1
Lists.MAX_NAME = 40
Lists.MAX_PER_SLOT = 20

-- Equipment slots in paper-doll order. Relics go in the ranged slot, as in the game.
Lists.SLOTS = {
    { key = "head", label = "Head", picks = 1 },
    { key = "neck", label = "Neck", picks = 1 },
    { key = "shoulder", label = "Shoulder", picks = 1 },
    { key = "back", label = "Back", picks = 1 },
    { key = "chest", label = "Chest", picks = 1 },
    { key = "shirt", label = "Shirt", picks = 1 },
    { key = "wrist", label = "Wrist", picks = 1 },
    { key = "hands", label = "Hands", picks = 1 },
    { key = "waist", label = "Waist", picks = 1 },
    { key = "legs", label = "Legs", picks = 1 },
    { key = "feet", label = "Feet", picks = 1 },
    { key = "finger", label = "Rings", picks = 2 },
    { key = "trinket", label = "Trinkets", picks = 2 },
    { key = "mainhand", label = "Main hand", picks = 1 },
    { key = "offhand", label = "Off hand", picks = 1 },
    { key = "ranged", label = "Ranged or relic", picks = 1 },
}
Lists.SLOT = {}
for _, def in ipairs(Lists.SLOTS) do
    Lists.SLOT[def.key] = def
end

-- The list slots an item of each result group can go in. The first is the one the group is compared with.
local SLOTS_OF_GROUP = {
    twohand = { "mainhand" }, onehand = { "mainhand", "offhand" }, mainhand = { "mainhand" },
    offhand = { "offhand" }, shield = { "offhand" }, holdable = { "offhand" }, ranged = { "ranged" }, relic = { "ranged" },
}
for _, group in ipairs(ns.SLOT_ORDER) do
    if not SLOTS_OF_GROUP[group] and Lists.SLOT[group] then
        SLOTS_OF_GROUP[group] = { group }
    end
end

local groupOfInvType = {}
for group, invTypes in pairs(ns.SLOTS) do
    for _, invType in ipairs(invTypes) do
        groupOfInvType[invType] = group
    end
end

-- The result group of an item ("onehand"), from its inventory type.
function Lists.GroupOf(item)
    return groupOfInvType[item[F.INVTYPE]]
end

function Lists.SlotsFor(group)
    return SLOTS_OF_GROUP[group] or {}
end

local function isUnique(item)
    local flags = item[F.FLAGS]
    return ns.HasBit(flags, FLAG.UNIQUE) or ns.HasBit(flags, FLAG.UNIQUE_EQUIPPED)
end

local function copy(v)
    if type(v) ~= "table" then
        return v
    end
    local t = {}
    for k, x in pairs(v) do
        t[k] = copy(x)
    end
    return t
end

-- ------------------------------------------------------------------ the lists

function Lists.Get(id)
    return id and ns.db.lists[id] or nil
end

-- Every list, sorted by name: { { id = 3, list = {...} }, ... }
function Lists.All()
    local out = {}
    for id, list in pairs(ns.db.lists) do
        out[#out + 1] = { id = id, list = list }
    end
    table.sort(out, function(a, b)
        local x, y = a.list.name:lower(), b.list.name:lower()
        if x ~= y then
            return x < y
        end
        return a.id < b.id
    end)
    return out
end

-- The list this character has chosen in the gear list window: id, list; nil when none is.
function Lists.Active()
    local c = ns.Profile.Get()
    local list = c.list and ns.db.lists[c.list]
    if not list then
        c.list = nil
        return nil
    end
    return c.list, list
end

-- The chosen list, or with none chosen (the first time, or after a delete) the first by name, which becomes
-- the chosen one: id, list; nil when there are no lists.
function Lists.Choose()
    local id, active = Lists.Active()
    if active then
        return id, active
    end
    local first = Lists.All()[1]
    if not first then
        return nil
    end
    Lists.Select(first.id)
    return first.id, first.list
end

-- Chooses the list the gear list window shows for this character; nil for none.
function Lists.Select(id)
    ns.Profile.Get().list = Lists.Get(id) and id or nil
end

local function checkName(name, exceptID)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then
        return nil, "Type a name for the list first."
    elseif #name > Lists.MAX_NAME then
        return nil, ("Keep the name under %d letters."):format(Lists.MAX_NAME)
    end
    for id, list in pairs(ns.db.lists) do
        if id ~= exceptID and list.name:lower() == name:lower() then
            return nil, ("There is already a list called %s."):format(list.name)
        end
    end
    return name
end

-- base, or "base 2", "base 3"... whichever no list is called yet.
function Lists.FreeName(base)
    base = base:sub(1, Lists.MAX_NAME - 3)
    local taken = {}
    for _, list in pairs(ns.db.lists) do
        taken[list.name:lower()] = true
    end
    if not taken[base:lower()] then
        return base
    end
    local n = 2
    while taken[(base .. " " .. n):lower()] do
        n = n + 1
    end
    return base .. " " .. n
end

local function newID()
    local id = ns.db.nextListID
    ns.db.nextListID = id + 1
    return id
end

-- A new, empty list with the main window's class, level, faction and weights, chosen for this character.
-- Returns its id and a message, or nil and why not.
function Lists.Create(name)
    local clean, problem = checkName(name)
    if not clean then
        return nil, problem
    end
    local q = ns.Profile.Query()
    local settings = ns.Profile.Settings()
    local id = newID()
    ns.db.lists[id] = {
        v = Lists.FORMAT, name = clean, class = q.class, level = q.level,
        faction = q.factionChoice or ns.Profile.OwnFaction(), preset = settings.preset, weights = copy(settings.weights),
        slots = {},
    }
    Lists.Select(id)
    return id, ("Made the list %s, for the main window's class, level, faction and weights."):format(clean)
end

function Lists.Rename(id, name)
    local list = Lists.Get(id)
    if not list then
        return false, "Pick a list first."
    end
    local clean, problem = checkName(name, id)
    if not clean then
        return false, problem
    elseif clean == list.name then
        return false, "That is already its name."
    end
    local old = list.name
    list.name = clean
    return true, ("Renamed %s to %s."):format(old, clean)
end

-- A copy of a list with all its items, selected. Named name, or "<name> copy" when no other name is given.
function Lists.Copy(id, name)
    local list = Lists.Get(id)
    if not list then
        return nil, "Pick a list first."
    end
    local clean, problem
    local typed = (name or ""):match("^%s*(.-)%s*$")
    if typed ~= "" and typed:lower() ~= list.name:lower() then
        clean, problem = checkName(typed)
    else
        clean = Lists.FreeName(list.name:sub(1, Lists.MAX_NAME - 8) .. " copy")
    end
    if not clean then
        return nil, problem
    end
    local newList = copy(list)
    newList.name = clean
    local cid = newID()
    ns.db.lists[cid] = newList
    Lists.Select(cid)
    return cid, ("Copied %s as %s."):format(list.name, clean)
end

-- Deletes a list. Characters that had it chosen have none chosen.
function Lists.Delete(id)
    local list = Lists.Get(id)
    if not list then
        return false, "Pick a list first."
    end
    ns.db.lists[id] = nil
    for _, c in pairs(ns.db.chars) do
        if type(c) == "table" and c.list == id then
            c.list = nil
        end
    end
    return true, ("Deleted %s."):format(list.name)
end

-- The id of the list called name, in any case, or nil.
function Lists.Named(name)
    local lower = (name or ""):lower()
    for id, list in pairs(ns.db.lists) do
        if list.name:lower() == lower then
            return id
        end
    end
    return nil
end

-- Stores a whole list (an imported one) under a new id, or in place of the list replaceID, which keeps its
-- id so characters that have it chosen stay on it. Returns the id.
function Lists.Put(list, replaceID)
    local id = replaceID or newID()
    ns.db.lists[id] = list
    return id
end

-- ------------------------------------------------------------------ talents

-- The list's talent plan for its class: the picks in order, and how many of the saved ones were left out
-- because they no longer fit (Talents.Decode).
function Lists.Talents(list)
    return ns.Talents.Decode(list.class, list.talents, ns.Talents.PicksAt(ns.Profile.MaxLevel()))
end

-- Saves a plan on the list; an empty one is no plan.
function Lists.SetTalents(list, picks)
    local text = ns.Talents.Encode(picks)
    list.talents = text ~= "" and text or nil
end

-- ------------------------------------------------------------------ items in a list

function Lists.Entries(list, slot)
    return list.slots[slot] or {}
end

local function same(e, id, bonus)
    return e.id == id and (e.bonus or 0) == (bonus or 0)
end

-- Where this item with this suffix is in the list (in slot, when given): slot, index; nil when it is not.
function Lists.Find(list, id, bonus, slot)
    for _, def in ipairs(Lists.SLOTS) do
        if not slot or slot == def.key then
            for i, e in ipairs(list.slots[def.key] or {}) do
                if same(e, id, bonus) then
                    return def.key, i
                end
            end
        end
    end
    return nil
end

-- "pick" or "alternative", for the item at index in slot.
function Lists.RoleText(slot, index)
    return index <= Lists.SLOT[slot].picks and "pick" or "alternative"
end

-- Adds an item with its suffix to a slot, at position at (dropped on a row) or at the end. Returns true and a
-- message, or false and why not.
function Lists.Add(data, list, slot, id, bonus, at)
    local item = data.items[id]
    if not item then
        return false, "That item is not in the database."
    end
    local name = ns.Stats.Name(data, item, bonus)
    local def, fits = Lists.SLOT[slot], false
    for _, s in ipairs(Lists.SlotsFor(Lists.GroupOf(item))) do
        fits = fits or s == slot
    end
    if not def or not fits then
        return false, ("%s does not go in that slot."):format(name)
    end
    -- The main window can search for another class than the list's, so an item dragged from it may not suit
    -- the list. Its level is not checked: a list can plan ahead.
    if list.class and not ns.Classes.CanUse(list.class, ns.Profile.MaxLevel(), item) then
        return false, ("A %s cannot use %s, so it cannot go on %s."):format(ns.CLASS_NAMES[list.class] or list.class, name, list.name)
    end
    local entries = list.slots[slot] or {}
    local copies = 0
    for _, e in ipairs(entries) do
        if same(e, id, bonus) then
            copies = copies + 1
        end
    end
    -- Two of the same ring or trinket can be worn, unless it is unique.
    local allowed = (def.picks > 1 and not isUnique(item)) and def.picks or 1
    if copies >= allowed then
        return false, ("%s is already on %s."):format(name, list.name)
    elseif #entries >= Lists.MAX_PER_SLOT then
        return false, ("%s already has %d items for %s."):format(list.name, Lists.MAX_PER_SLOT, def.label)
    end
    at = math.max(1, math.min(#entries + 1, at or #entries + 1))
    table.insert(entries, at, { id = id, bonus = bonus })
    list.slots[slot] = entries
    return true, ("Added %s to %s: %s, %s."):format(name, list.name, def.label, Lists.RoleText(slot, at))
end

-- Adds to the first slot of the item's that takes it (main hand before off hand for a one-hander), or to
-- slot when given and the item goes there.
function Lists.AddAnywhere(data, list, id, bonus, slot, at)
    local item = data.items[id]
    if not item then
        return false, "That item is not in the database."
    end
    local slots = Lists.SlotsFor(Lists.GroupOf(item))
    for _, s in ipairs(slots) do
        if s == slot then
            slots = { slot }
            break
        end
    end
    if #slots == 0 then
        return false, ("%s is not something a gear list holds."):format(ns.Stats.Name(data, item, bonus))
    end
    local ok, message
    for _, s in ipairs(slots) do
        ok, message = Lists.Add(data, list, s, id, bonus, s == slot and at or nil)
        if ok then
            break
        end
    end
    return ok, message
end

-- A group's results that are not ignored, best first. results is Search.All's first answer.
function Lists.Usable(results, group)
    local out = {}
    for _, r in ipairs(results[group] or {}) do
        if not r.ignored then
            out[#out + 1] = r
        end
    end
    return out
end

-- The most powerful first result of these groups, ignored items skipped.
local function bestOf(results, ...)
    local top
    for _, group in ipairs({ ... }) do
        local r = Lists.Usable(results, group)[1]
        if r and (not top or r.power > top.power) then
            top = r
        end
    end
    return top
end

-- The two ways to fill the hands, from the results, ignored items skipped: the best two-hander, and the best
-- one-hander or main-hand weapon with the best off hand. One-handers are not put in the off hand, since dual
-- wielding depends on class and level. Returns two-hander, main hand, off hand; any can be nil.
function Lists.WeaponOptions(results)
    return Lists.Usable(results, "twohand")[1], bestOf(results, "onehand", "mainhand"),
        bestOf(results, "offhand", "shield", "holdable")
end

-- The best weapons in the results: of Lists.WeaponOptions, whichever has more power together (the two-hander
-- when equal). Returns main hand, off hand (nil with a two-hander), and true when the main hand is a two-hander.
function Lists.BestWeapons(results)
    local two, one, off = Lists.WeaponOptions(results)
    local pair = (one and one.power or 0) + (off and off.power or 0)
    if two and two.power >= pair then
        return two, nil, true
    end
    return one, off, false
end

-- Puts the best results into the list's slots that have no picks yet: the best item of each slot (two for
-- rings and trinkets, by item level for trinkets as the results are), skipping ignored items. Weapons as
-- Lists.BestWeapons chooses them. Ranged weapons before relics. Slots that already have their picks are left
-- as they are. results is Search.All's first answer. Returns how many went in.
function Lists.FillBest(data, list, results)
    local added = 0
    local function usable(group)
        return Lists.Usable(results, group)
    end
    local function best(...)
        return bestOf(results, ...)
    end
    local function fill(slot, candidates)
        local picks = Lists.SLOT[slot].picks
        for _, r in ipairs(candidates) do
            if #(list.slots[slot] or {}) >= picks then
                return
            end
            if not Lists.Find(list, r.id, r.bonus, slot) and Lists.Add(data, list, slot, r.id, r.bonus) then
                added = added + 1
            end
        end
    end
    for _, def in ipairs(Lists.SLOTS) do
        local slot = def.key
        if slot == "ranged" then
            local ranged = usable("ranged")
            fill(slot, #ranged > 0 and ranged or usable("relic"))
        elseif slot ~= "mainhand" and slot ~= "offhand" then
            fill(slot, usable(slot))
        end
    end
    local main, off = list.slots.mainhand, list.slots.offhand
    local one, offHand = best("onehand", "mainhand"), best("offhand", "shield", "holdable")
    if not main and not off then
        local bestMain, bestOff = Lists.BestWeapons(results)
        fill("mainhand", { bestMain })
        fill("offhand", { bestOff })
    elseif not main then
        fill("mainhand", { one })
    elseif not off then
        local mainItem = data.items[main[1].id]
        if not (mainItem and Lists.GroupOf(mainItem) == "twohand") then
            fill("offhand", { offHand })
        end
    end
    return added
end

function Lists.Remove(list, slot, index)
    local entries = list.slots[slot]
    if not entries or not entries[index] then
        return false
    end
    table.remove(entries, index)
    if #entries == 0 then
        list.slots[slot] = nil
    end
    return true
end

-- Removes this item with this suffix from a slot (the last copy, when there are two).
function Lists.RemoveItem(list, slot, id, bonus)
    local entries = list.slots[slot] or {}
    for i = #entries, 1, -1 do
        if same(entries[i], id, bonus) then
            return Lists.Remove(list, slot, i)
        end
    end
    return false
end

-- Moves the item at index to position to (1 makes it the pick).
function Lists.Move(list, slot, index, to)
    local entries = list.slots[slot]
    if not entries or not entries[index] then
        return false
    end
    to = math.max(1, math.min(#entries, to))
    if to == index then
        return false
    end
    local e = table.remove(entries, index)
    table.insert(entries, to, e)
    return true
end

-- ------------------------------------------------------------------ picks and totals

-- Every pick, slot by slot: { slot, index, entry, item, counted, why }. A pick is not counted when the item
-- is not in the database, when it is an off hand behind a two-hander, or when it is a second copy of a
-- unique item.
function Lists.Picks(data, list)
    local out, uniqueSeen, mainItem = {}, {}, nil
    for _, def in ipairs(Lists.SLOTS) do
        local entries = list.slots[def.key] or {}
        for i = 1, math.min(def.picks, #entries) do
            local e = entries[i]
            local item = data.items[e.id]
            local pick = { slot = def.key, index = i, entry = e, item = item, counted = true }
            if not item then
                pick.counted, pick.why = false, "not in the database"
            elseif def.key == "offhand" and mainItem and Lists.GroupOf(mainItem) == "twohand" then
                pick.counted, pick.why = false, "the main hand is a two-hander"
            elseif isUnique(item) and uniqueSeen[e.id] then
                pick.counted, pick.why = false, "unique: only one can be worn"
            end
            if pick.counted and isUnique(item) then
                uniqueSeen[e.id] = true
            end
            if def.key == "mainhand" then
                mainItem = item
            end
            out[#out + 1] = pick
        end
    end
    return out
end

-- Why a list entry's pick does not count, or nil (also nil for alternatives).
function Lists.NotCounted(data, list, slot, index)
    for _, p in ipairs(Lists.Picks(data, list)) do
        if p.slot == slot and p.index == index then
            return p.why
        end
    end
    return nil
end

-- The stats of every counted pick and its enchant added up, their power under weights, how many picks counted
-- and how many of their enchants did.
function Lists.Totals(data, list, weights)
    local stats, count, enchanted = {}, 0, 0
    local function add(from)
        for stat, value in pairs(from) do
            stats[stat] = (stats[stat] or 0) + value
        end
    end
    for _, p in ipairs(Lists.Picks(data, list)) do
        if p.counted then
            count = count + 1
            add(ns.Stats.ForItem(data, p.item, p.entry.bonus))
            if p.entry.enchant and not Lists.EnchantProblem(data, p.entry, list) then
                enchanted = enchanted + 1
                add(ns.Enchants.Stats(data, p.entry.enchant))
            end
        end
    end
    return stats, ns.Score.Of(stats, weights), count, enchanted
end

-- ------------------------------------------------------------------ enchants

-- Why an entry's enchant does not count ("not in this database", "cannot go on this item", "needs level 60", as
-- Enchants.Problem says for the list's class and level), or nil when it counts or there is none.
function Lists.EnchantProblem(data, entry, list)
    if not entry.enchant then
        return nil
    end
    return ns.Enchants.Problem(data, entry.enchant, data.items[entry.id], list and list.class, list and list.level)
end

-- Puts an enchant on the item at index in slot, or takes it off (id nil). Returns true and a message, or false
-- and why not.
function Lists.SetEnchant(data, list, slot, index, id)
    local e = list.slots[slot] and list.slots[slot][index]
    if not e then
        return false, "That item is no longer on the list."
    end
    local item = data.items[e.id]
    local name = item and ns.Stats.Name(data, item, e.bonus) or ("item " .. e.id)
    if not id then
        if not e.enchant then
            return false, ("%s has no enchant."):format(name)
        end
        e.enchant = nil
        return true, ("Took the enchant off %s."):format(name)
    end
    if not item then
        return false, "That item is not in the database."
    end
    local why = ns.Enchants.Problem(data, id, item, list.class, list.level)
    if why == "cannot go on this item" then
        return false, ("%s cannot go on %s."):format(ns.Enchants.Text(data, id), name)
    elseif why then
        return false, ("%s cannot go on %s: %s."):format(ns.Enchants.Text(data, id), name, why)
    end
    e.enchant = id
    return true, ("Planned %s on %s."):format(ns.Enchants.Text(data, id), name)
end

-- Gives every counted pick that has no enchant the strongest one under weights, when one adds power. Returns
-- how many it enchanted.
function Lists.EnchantBest(data, list, weights)
    local done = 0
    for _, p in ipairs(Lists.Picks(data, list)) do
        if p.counted and not p.entry.enchant then
            local best = ns.Enchants.For(data, p.item, weights, list.class, list.level)[1]
            if best and best.power > 0 then
                p.entry.enchant = best.id
                done = done + 1
            end
        end
    end
    return done
end

-- What a result group is compared with when the list has items for its slot, shaped like
-- Equipped.ForSlot's answer: the weaker of the two picks for rings and trinkets, power 0 for a pick not made
-- yet. nil when the list has nothing for the slot, so the worn item is used instead.
function Lists.ComparePick(data, list, group, weights)
    local slot = Lists.SlotsFor(group)[1]
    local entries = slot and list.slots[slot]
    if not entries or #entries == 0 then
        return nil
    end
    local weakest
    for i = 1, Lists.SLOT[slot].picks do
        local e = entries[i]
        local item = e and data.items[e.id]
        local c = { fromList = true, power = 0, listSlot = slot }
        if item then
            c.id, c.bonus, c.item = e.id, e.bonus, item
            c.power = ns.Score.Of(ns.Stats.ForItem(data, item, e.bonus), weights)
        end
        if not weakest or c.power < weakest.power then
            weakest = c
        end
    end
    return weakest
end

-- ------------------------------------------------------------------ tooltips

-- The lists holding an item, one answer per list: { list, slot, pick, exact, bonus }. bonuses are the bonus
-- IDs of the item's link: an entry with a suffix is exact when the link has that suffix; otherwise the list
-- has the item with another suffix. Exact answers win, then picks.
function Lists.Where(id, bonuses)
    local has = {}
    for _, b in ipairs(bonuses or {}) do
        has[b] = true
    end
    local out = {}
    for _, e in ipairs(Lists.All()) do
        local best
        for _, def in ipairs(Lists.SLOTS) do
            for i, entry in ipairs(e.list.slots[def.key] or {}) do
                if entry.id == id then
                    local found = {
                        list = e.list, slot = def.key, pick = i <= def.picks, bonus = entry.bonus,
                        exact = entry.bonus == nil or has[entry.bonus] == true,
                    }
                    if not best or (found.exact and not best.exact) or (found.exact == best.exact and found.pick and not best.pick) then
                        best = found
                    end
                end
            end
        end
        if best then
            out[#out + 1] = best
        end
    end
    return out
end

-- The lines an item's tooltip gets: "ItemPlanner: on 19 Twink", "(alternative)" when it is not a pick, or
-- "19 Twink has it with another suffix (of the Monkey)".
function Lists.TooltipLines(id, bonuses)
    local lines = {}
    for _, w in ipairs(Lists.Where(id, bonuses)) do
        if w.exact then
            lines[#lines + 1] = ("ItemPlanner: on %s%s"):format(w.list.name, w.pick and "" or " (alternative)")
        else
            local def = ns.data and ns.data.bonuses and ns.data.bonuses[w.bonus]
            local suffix = def and def[1] and def[1] ~= "" and (" (" .. def[1] .. ")") or ""
            lines[#lines + 1] = ("ItemPlanner: %s has it with another suffix%s"):format(w.list.name, suffix)
        end
    end
    return lines
end
