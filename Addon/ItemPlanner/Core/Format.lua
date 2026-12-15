-- Text shared by the chat commands and the window: numbers, stat lists, item tags and links. No game calls.

local _, ns = ...
local F, FLAG = ns.F, ns.FLAG

local Format = {}
ns.Format = Format

-- 12, 12.5, -3.2
function Format.Number(v)
    if v == math.floor(v) then
        return tostring(v)
    end
    return ("%.1f"):format(v)
end

-- A price, short enough for a row: "12g 34s", "250g" from 100 gold up, "34s", "56c".
function Format.Money(copper)
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    if gold >= 100 or (gold > 0 and silver == 0) then
        return gold .. "g"
    elseif gold > 0 then
        return ("%dg %ds"):format(gold, silver)
    elseif silver > 0 then
        return silver .. "s"
    end
    return math.floor(copper) .. "c"
end

-- "+3.5" in green, "-2" in red, "0" in grey.
function Format.Diff(d)
    if math.abs(d) < 0.05 then
        return "|cff9d9d9d0|r"
    elseif d > 0 then
        return "|cff20ff20+" .. Format.Number(d) .. "|r"
    end
    return "|cffff4040" .. Format.Number(d) .. "|r"
end

-- A weapon's damage range, and a shield's own block, which is already part of its block value.
local HIDDEN_STATS = { dmgmin = true, dmgmax = true, shieldblock = true }

-- "agi 3, armor 36, sta 3": every stat, sorted by name, without the hidden ones and the weapon kinds.
function Format.Stats(stats)
    local keys = {}
    for k in pairs(stats) do
        if not HIDDEN_STATS[k] and not ns.Stats.WEAPON_KIND_KEYS[k] then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        parts[#parts + 1] = k .. " " .. Format.Number(stats[k])
    end
    return table.concat(parts, ", ")
end

-- "~lvl 18", the level an item is available from, marked when it is an estimate.
function Format.Level(item)
    return (ns.HasBit(item[F.FLAGS], FLAG.ESTIMATED) and "~" or "") .. "lvl " .. item[F.AVAILABLE]
end

-- Bind, unique, requirement and unscored-effect tags, in that order.
function Format.TagList(item)
    local flags, out = item[F.FLAGS], {}
    if ns.HasBit(flags, FLAG.BOP) then
        out[#out + 1] = "BoP"
    elseif ns.HasBit(flags, FLAG.BOE) then
        out[#out + 1] = "BoE"
    elseif ns.HasBit(flags, FLAG.BOU) then
        out[#out + 1] = "BoU"
    end
    if ns.HasBit(flags, FLAG.UNIQUE) then
        out[#out + 1] = "unique"
    elseif ns.HasBit(flags, FLAG.UNIQUE_EQUIPPED) then
        out[#out + 1] = "unique-equipped"
    end
    if ns.HasBit(flags, FLAG.REQ_PVP) then out[#out + 1] = "needs PvP rank" end
    if ns.HasBit(flags, FLAG.REQ_REP) then out[#out + 1] = "needs reputation" end
    if ns.HasBit(flags, FLAG.REQ_PROF) then out[#out + 1] = "needs profession" end
    if ns.HasBit(flags, FLAG.REQ_OTHER) then out[#out + 1] = "has a requirement" end
    if ns.HasBit(flags, FLAG.UNSCORED) then out[#out + 1] = "*effect not scored" end
    return out
end

-- "lvl 18 | BoE | World drop": level, tags and source label, as /ip top prints them.
function Format.Tags(item)
    local out = { Format.Level(item) }
    for _, tag in ipairs(Format.TagList(item)) do
        out[#out + 1] = tag
    end
    out[#out + 1] = item[F.LABEL]
    return table.concat(out, " | ")
end

-- The item's name with its suffix, in its quality colour.
function Format.ColoredName(data, item, bonus)
    local color = ns.QUALITY_COLORS[item[F.QUALITY]] or "ffffffff"
    return ("|c%s%s|r"):format(color, ns.Stats.Name(data, item, bonus))
end

-- A chat link for an item and suffix, built from the database's own name.
function Format.ItemLink(data, id, item, bonus)
    local color = ns.QUALITY_COLORS[item[F.QUALITY]] or "ffffffff"
    return ("|c%s|H%s|h[%s]|h|r"):format(color, ns.Stats.Link(id, bonus), ns.Stats.Name(data, item, bonus))
end
