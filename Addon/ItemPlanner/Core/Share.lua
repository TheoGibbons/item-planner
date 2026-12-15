-- Gear lists as text, to copy out of the game and paste in on another account (plan, Phase 8).
--
-- The text is "!IP:1!" and then base64 (the URL-safe alphabet, no padding) of lines like these:
--   name=19 Twink
--   class=WARRIOR
--   level=19
--   faction=1                            ns.FACTION: 1 Alliance, 2 Horde, 3 either (no longer written since
--                                        2026-12-10; read as the importing character's faction)
--   preset=druid_bear                    where the weights came from: a built-in key or an own preset's name
--   weights=agi:1,sta:0.5,str:1          every weight in use, so a preset the other account lacks is no loss
--   finger=15331:12721,15331:12721,19    a slot's items in the list's order: item ID, or ID:suffix bonus ID
--   enchants=wrist.1:1885,finger.2:2564  enchants on items: slot.position:enchant ID (added 2026-12-10; older
--                                        versions skip the line, so their lists lose only the enchants)
--   talents=19552*5,19583*3,19596        the talent plan in the order the points are taken: a talent's spell
--                                        and how many points in a row go to it (Core/Talents.lua; added
--                                        2026-12-13, and skipped by older versions)
--   check=0a1b2c3d                       Adler-32 of every line above it, so a text cut short or changed is refused
-- A list with two items is about 400 characters and a full plan (two items with suffixes in every slot) about
-- 1,000, so the text is not compressed and no library is needed. Lines
-- this version does not know are skipped, so later versions can add some.
--
-- Reading a text runs nothing in it. Every line is checked against what a list can hold, and every item
-- against the database: items the database lacks are kept (another version's database may have them), and
-- items it says cannot be there (wrong slot, a suffix the item cannot have, one copy too many) are left out.

local _, ns = ...
local Lists, Profile, Weights = ns.Lists, ns.Profile, ns.Weights

local Share = {}
ns.Share = Share

Share.VERSION = 1
Share.PREFIX = "!IP:" .. Share.VERSION .. "!"
-- Characters after the prefix. A list as full as it can be (16 slots of 20 items with seven-digit IDs, suffixes
-- and enchants, every stat weighted) is under 18,000.
Share.MAX_LENGTH = 32000
local MAX_ID = 9999999
local MAX_WEIGHT = 1000 -- as in the weights window

local CUT = "The text is cut short or has been changed. Copy the whole of it again and paste it here."

-- ------------------------------------------------------------------ base64 and the check

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local DIGIT, VALUE = {}, {}
for i = 1, #ALPHABET do
    local c = ALPHABET:sub(i, i)
    DIGIT[i - 1], VALUE[c] = c, i - 1
end

-- Written with arithmetic: Lua 5.1 has no bit operators.
local function encode64(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local chunk = DIGIT[math.floor(n / 262144)] .. DIGIT[math.floor(n / 4096) % 64] .. DIGIT[math.floor(n / 64) % 64]
            .. DIGIT[n % 64]
        out[#out + 1] = chunk:sub(1, c and 4 or b and 3 or 2)
    end
    return table.concat(out)
end

-- nil when the text holds a character base64 does not, or ends where no base64 can.
local function decode64(s)
    if #s % 4 == 1 then
        return nil
    end
    local out = {}
    for i = 1, #s, 4 do
        local chunk = s:sub(i, i + 3)
        local n = 0
        for j = 1, 4 do
            local v = 0
            if j <= #chunk then
                v = VALUE[chunk:sub(j, j)]
                if not v then
                    return nil
                end
            end
            n = n * 64 + v
        end
        local bytes = string.char(math.floor(n / 65536), math.floor(n / 256) % 256, n % 256)
        out[#out + 1] = bytes:sub(1, #chunk - 1)
    end
    return table.concat(out)
end

local function adler32(s)
    local a, b = 1, 0
    for i = 1, #s do
        a = (a + s:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return ("%04x%04x"):format(b, a)
end

-- Text as the game may show it: no control characters, and no "|" except the "||" an edit box makes of a
-- typed one, so a name cannot carry colours, pictures or links. Trimmed.
local function clean(text)
    text = tostring(text or ""):gsub("%c", ""):gsub("||", "\1"):gsub("|", ""):gsub("\1", "||")
    return (text:match("^%s*(.-)%s*$"))
end
Share.Clean = clean

-- ------------------------------------------------------------------ writing

local function count(slots)
    local n = 0
    for _, entries in pairs(slots) do
        n = n + #entries
    end
    return n
end
Share.Count = count

-- The text for lines of a list: the prefix, then the lines and their check in base64.
function Share.Wrap(body)
    return Share.PREFIX .. encode64(body .. "\ncheck=" .. adler32(body))
end

-- The text for a list.
function Share.Encode(list)
    local preset, _, weights = Profile.WeightsOf(list, list.class)
    local lines = {
        "name=" .. clean(list.name),
        "class=" .. tostring(list.class or ""),
        "level=" .. tostring(list.level or ""),
        "faction=" .. tostring(list.faction or ns.FACTION.BOTH),
    }
    if type(preset) == "string" then
        lines[#lines + 1] = "preset=" .. clean(preset)
    end
    local stats = {}
    for stat, v in pairs(weights) do
        if stat ~= "sp" and v ~= 0 then
            stats[#stats + 1] = stat
        end
    end
    table.sort(stats)
    for i, stat in ipairs(stats) do
        stats[i] = stat .. ":" .. ("%.10g"):format(weights[stat])
    end
    lines[#lines + 1] = "weights=" .. table.concat(stats, ",")
    for _, def in ipairs(Lists.SLOTS) do
        local entries = list.slots[def.key]
        if entries and #entries > 0 then
            local parts = {}
            for i, e in ipairs(entries) do
                parts[i] = e.bonus and (e.id .. ":" .. e.bonus) or tostring(e.id)
            end
            lines[#lines + 1] = def.key .. "=" .. table.concat(parts, ",")
        end
    end
    local enchants = {}
    for _, def in ipairs(Lists.SLOTS) do
        for i, e in ipairs(list.slots[def.key] or {}) do
            if e.enchant then
                enchants[#enchants + 1] = ("%s.%d:%d"):format(def.key, i, e.enchant)
            end
        end
    end
    if #enchants > 0 then
        lines[#lines + 1] = "enchants=" .. table.concat(enchants, ",")
    end
    -- The plan as the list's class reads it, so a plan left over from another class is not passed on.
    local talents = ns.Talents.Encode((Lists.Talents(list)))
    if talents ~= "" then
        lines[#lines + 1] = "talents=" .. talents
    end
    return Share.Wrap(table.concat(lines, "\n"))
end

-- ------------------------------------------------------------------ reading

local function inPool(data, item, bonus)
    for _, b in ipairs(ns.Stats.Pool(data, item) or {}) do
        if b == bonus then
            return true
        end
    end
    return false
end

-- A whole number from min to max written as digits, or nil.
local function whole(text, min, max)
    local n = tostring(text or ""):match("^%d+$") and tonumber(text)
    return n and n >= min and n <= max and n or nil
end

-- Reads a list's text: anything around it is ignored, and so are spaces and line breaks inside it. data is
-- the database, for checking items. Returns what the list would hold:
--   { name, class, level, faction, preset (a name, or nil), weights (or nil: the preset's),
--     slots = { finger = { { id, bonus, enchant }, ... } }, missing = items not in the database (kept),
--     leftOut = items left out, unknownStats = weights left out, enchantsLeftOut = enchants that cannot go on
--     their items (or whose item was left out), enchantsMissing = enchants not in the database (kept),
--     talents = the talent plan's text (or nil), talentPoints = its points, talentsLeftOut = points of it
--     that do not fit the class's trees here }
-- or nil and why not.
function Share.Decode(text, data)
    if not data then
        return nil, "The item database is not loaded."
    end
    local version, body = tostring(text or ""):match("!IP:(%d+)!(.*)$")
    version = tonumber(version)
    if not version or version < 1 then
        return nil, ("That is not an ItemPlanner gear list. A list's text starts with %s."):format(Share.PREFIX)
    elseif version > Share.VERSION then
        return nil, "That list comes from a newer version of ItemPlanner. Update the addon, then import it again."
    end
    body = body:gsub("%s", "")
    if #body > Share.MAX_LENGTH then
        return nil, "That text is too long to be a gear list."
    end
    local raw = decode64(body)
    local content, sum = (raw or ""):match("^(.*)\ncheck=(%x+)$")
    if not content or sum ~= adler32(content) then
        return nil, CUT
    end

    local fields = {}
    for line in (content .. "\n"):gmatch("(.-)\n") do
        local key, value = line:match("^([%w_]+)=(.*)$")
        if not key then
            return nil, "The list cannot be read: a line of it is not in the form name=value."
        elseif fields[key] then
            return nil, ("The list cannot be read: it has %s twice."):format(key)
        end
        fields[key] = value
    end

    local plan = { slots = {}, missing = 0, leftOut = 0, unknownStats = 0, enchantsLeftOut = 0, enchantsMissing = 0 }
    plan.name = clean(fields.name)
    if plan.name == "" then
        plan.name = "Imported list"
    elseif #plan.name > Lists.MAX_NAME then
        return nil, ("The list's name is longer than %d letters."):format(Lists.MAX_NAME)
    end
    plan.class = fields.class
    if not ns.CLASS_NAMES[plan.class or ""] then
        return nil, ("The list is for a class this game does not have (%s)."):format(clean(plan.class):sub(1, 20))
    end
    plan.level = whole(fields.level, 1, math.max(Profile.MaxLevel(), 60))
    if not plan.level then
        return nil, ("The list's level must be from 1 to %d."):format(math.max(Profile.MaxLevel(), 60))
    end
    plan.faction = whole(fields.faction, 1, 3)
    if not plan.faction then
        return nil, "The list's faction cannot be read."
    end
    if fields.preset then
        local preset = clean(fields.preset)
        if #preset > 40 then
            return nil, "The name of the list's preset is too long."
        end
        plan.preset = preset ~= "" and preset or nil
    end
    if fields.weights then
        plan.weights = {}
        for part in fields.weights:gmatch("[^,]+") do
            local stat, value = part:match("^([%w_]+):([%d%.%-%+eE]+)$")
            local v = tonumber(value)
            if not stat or not v or v ~= v or math.abs(v) > MAX_WEIGHT then
                return nil, "The list's weights cannot be read."
            end
            if Weights.STAT_LABELS[stat] then
                plan.weights[stat] = v
            elseif stat ~= "sp" then
                plan.unknownStats = plan.unknownStats + 1
            end
        end
        Weights.Normalize(plan.weights)
    end

    -- Items go through Lists.Add, so the database's rules hold: the right slot, unique items once, two
    -- copies at most of a ring or trinket.
    local scratch = { name = plan.name, slots = plan.slots }
    local placed = {} -- slot => { position in the text => position on the list }, for the enchants
    for _, def in ipairs(Lists.SLOTS) do
        local value = fields[def.key]
        local n = 0
        placed[def.key] = {}
        for part in (value or ""):gmatch("[^,]+") do
            local idText, bonusText = part:match("^(%d+)$"), nil
            if not idText then
                idText, bonusText = part:match("^(%d+):(%d+)$")
            end
            local id, bonus = whole(idText, 1, MAX_ID), bonusText and whole(bonusText, 1, MAX_ID)
            if not id or (bonusText and not bonus) then
                return nil, ("The list cannot be read: an item for %s is not an item."):format(def.label)
            end
            n = n + 1
            if n > Lists.MAX_PER_SLOT then
                return nil, ("The list has more than %d items for %s."):format(Lists.MAX_PER_SLOT, def.label)
            end
            local item = data.items[id]
            if not item then
                local entries = plan.slots[def.key] or {}
                entries[#entries + 1] = { id = id, bonus = bonus }
                plan.slots[def.key] = entries
                plan.missing = plan.missing + 1
                placed[def.key][n] = #entries
            elseif bonus and not inPool(data, item, bonus) then
                plan.leftOut = plan.leftOut + 1
            elseif not Lists.Add(data, scratch, def.key, id, bonus) then
                plan.leftOut = plan.leftOut + 1
            else
                placed[def.key][n] = #plan.slots[def.key]
            end
        end
    end

    -- An enchant goes on its item when the item came across and the enchant can go on it. One the database
    -- does not have is kept, as items are: another version's database may have it.
    for part in (fields.enchants or ""):gmatch("[^,]+") do
        local slot, nText, idText = part:match("^(%a+)%.(%d+):(%d+)$")
        local n, id = whole(nText, 1, Lists.MAX_PER_SLOT), whole(idText, 1, MAX_ID)
        if not slot or not Lists.SLOT[slot] or not n or not id then
            return nil, "The list cannot be read: an enchant on it is not an enchant."
        end
        local at = placed[slot][n]
        local entry = at and plan.slots[slot][at]
        local item = entry and data.items[entry.id]
        if not entry then
            plan.enchantsLeftOut = plan.enchantsLeftOut + 1
        elseif not ns.Enchants.Get(data, id) then
            entry.enchant = id
            plan.enchantsMissing = plan.enchantsMissing + 1
        elseif not item or ns.Enchants.SourceFor(data, id, item) then
            entry.enchant = id
        else
            plan.enchantsLeftOut = plan.enchantsLeftOut + 1
        end
    end

    -- The talent plan is read against this version's trees, and only what can be followed is kept.
    plan.talentPoints, plan.talentsLeftOut = 0, 0
    if fields.talents then
        if not ns.Talents.IsText(fields.talents) then
            return nil, "The list's talents cannot be read."
        end
        local picks, leftOut = ns.Talents.Decode(plan.class, fields.talents, ns.Talents.PicksAt(Profile.MaxLevel()))
        plan.talentPoints, plan.talentsLeftOut = #picks, leftOut
        if #picks > 0 then
            plan.talents = ns.Talents.Encode(picks)
        end
    end
    return plan
end

-- ------------------------------------------------------------------ importing

local function copySlots(slots)
    local out = {}
    for slot, entries in pairs(slots) do
        out[slot] = {}
        for i, e in ipairs(entries) do
            out[slot][i] = { id = e.id, bonus = e.bonus, enchant = e.enchant }
        end
    end
    return out
end

-- The preset and weights a list gets, stored as the weights window would store them: a preset this account
-- has, with weights only when they differ from it; false and the weights for an own preset it lacks; nil
-- for the class's own preset.
local function presetFor(plan)
    local classWeights, classPreset = Weights.ForClass(plan.class)
    local key, weights = plan.preset, plan.weights
    local presetWeights = key and Profile.PresetWeights(key)
    if key and not presetWeights then
        return false, weights and Weights.Copy(weights)
    end
    if not key then
        key, presetWeights = classPreset, classWeights
    end
    if weights and Weights.Equal(weights, presetWeights) then
        weights = nil
    end
    if not weights and key == classPreset then
        key = nil
    end
    return key, weights and Weights.Copy(weights)
end

local function plural(n, one, many)
    return ("%d %s"):format(n, n == 1 and one or many)
end

local FACTION_TEXT = { [ns.FACTION.ALLIANCE] = "Alliance", [ns.FACTION.HORDE] = "Horde" }

-- "Imported 19 Twink: 14 items for a level 19 Warrior (Alliance)." and anything that did not come across.
local function summary(plan, list, replaced)
    local n = count(list.slots)
    local parts = {
        ("%s %s: %s for a level %d %s (%s)."):format(replaced and "Replaced" or "Imported", list.name,
            plural(n, "item", "items"), list.level, ns.CLASS_NAMES[list.class], FACTION_TEXT[list.faction]),
    }
    if plan.missing > 0 then
        parts[#parts + 1] = plan.missing == 1 and "1 of them is not in this database; it stays on the list, greyed out."
            or ("%d of them are not in this database; they stay on the list, greyed out."):format(plan.missing)
    end
    if plan.leftOut > 0 then
        parts[#parts + 1] = ("Left out %s this database says cannot be there."):format(plural(plan.leftOut, "item", "items"))
    end
    if plan.enchantsLeftOut > 0 then
        parts[#parts + 1] = ("Left out %s."):format(plural(plan.enchantsLeftOut, "enchant that cannot go on its item", "enchants that cannot go on their items"))
    end
    if plan.enchantsMissing > 0 then
        parts[#parts + 1] = plan.enchantsMissing == 1 and "1 enchant is not in this database; it stays on its item but does not count."
            or ("%d enchants are not in this database; they stay on their items but do not count."):format(plan.enchantsMissing)
    end
    if plan.unknownStats > 0 then
        parts[#parts + 1] = ("Left out %s for stats this version does not know."):format(plural(plan.unknownStats, "weight", "weights"))
    end
    if plan.talentPoints > 0 then
        parts[#parts + 1] = ("It has a talent plan of %s."):format(plural(plan.talentPoints, "point", "points"))
    end
    if plan.talentsLeftOut > 0 then
        parts[#parts + 1] = ("Left out %s that %s not fit this version's talent trees."):format(
            plural(plan.talentsLeftOut, "talent point", "talent points"), plan.talentsLeftOut == 1 and "does" or "do")
    end
    if list.preset == false and plan.weights then
        parts[#parts + 1] = ("Its weights came from a preset called %s, which you do not have; they show as unsaved weights."):format(plan.preset)
    end
    return table.concat(parts, " ")
end

-- Makes the list a Share.Decode answer describes, and chooses it for this character. how:
--   nil        refuse when a list has its name: answers nil, why, and that list's id, so the player can be asked
--   "both"     keep both: the new list gets a free name ("19 Twink 2")
--   "replace"  put it in place of the list with its name, which keeps its id
-- Returns the new list's id, a message, and a short one ("Imported 19 Twink.").
function Share.Import(plan, how)
    local existing = Lists.Named(plan.name)
    if existing and not how then
        return nil, ("There is already a list called %s."):format(Lists.Get(existing).name), existing
    end
    local preset, weights = presetFor(plan)
    -- Lists no longer have "either faction" (2026-12-10): one exported before then is for this character's.
    local faction = plan.faction
    if faction ~= ns.FACTION.ALLIANCE and faction ~= ns.FACTION.HORDE then
        faction = ns.Profile.OwnFaction()
    end
    local list = {
        v = Lists.FORMAT, name = plan.name, class = plan.class, level = plan.level, faction = faction,
        preset = preset, weights = weights, slots = copySlots(plan.slots), talents = plan.talents,
    }
    local replace = existing and how == "replace"
    if existing and not replace then
        list.name = Lists.FreeName(plan.name)
    end
    local id = Lists.Put(list, replace and existing or nil)
    Lists.Select(id)
    return id, summary(plan, list, replace), ("%s %s."):format(replace and "Replaced" or "Imported", list.name)
end
