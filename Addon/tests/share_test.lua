-- Tests for exporting and importing gear lists (Core/Share.lua, UI/ShareWindow.lua), run outside the game by
-- Addon/tests/run.py with ui_stubs.lua, in a fresh game of their own. Called with (ns, T, check).
-- The pretend character is Iva, a level 19 Alliance warrior.

local ns, T, check = ...
local UI, F, FLAG, Lists, Profile, Share = ns.UI, ns.F, ns.FLAG, ns.Lists, ns.Profile, ns.Share

T.fire("PLAYER_LOGIN")
SlashCmdList.ITEMPLANNER("")
local data = ns.data
check("share: window open, data loaded", data ~= nil, true)

local function fake(id, name, invType, flags, stats)
    local row = {}
    for k, v in pairs(data.items[12640]) do row[k] = v end
    row[F.NAME], row[F.INVTYPE], row[F.FLAGS], row[F.STATS] = name, invType, FLAG.KNOWN + (flags or 0), stats
    row[F.POOL] = 0
    data.items[id] = row
end
fake(900001, "Unique Band", 11, FLAG.UNIQUE_EQUIPPED, { sta = 4 })
fake(900002, "Plain Band", 11, 0, { str = 3 })
fake(900003, "Big Sword", 17, 0, { str = 10, dps = 20, speed = 3.6 })

local function slotsOf(list)
    local out = {}
    for slot, entries in pairs(list.slots) do
        out[slot] = {}
        for i, e in ipairs(entries) do out[slot][i] = { id = e.id, bonus = e.bonus } end
    end
    return out
end
local function decode(text)
    return Share.Decode(text, data)
end
local function problem(text)
    return select(2, decode(text))
end
local function listCount()
    local n = 0
    for _ in pairs(ns.db.lists) do n = n + 1 end
    return n
end

-- A list with a suffix item, rings (a unique one and two copies of a plain one), a two-hander and changed weights.
local twinkID = Lists.Create("19 Twink")
local twink = Lists.Get(twinkID)
local wristBonus = ns.Stats.Pool(data, data.items[15331])[1]
Lists.Add(data, twink, "wrist", 15331, wristBonus)
Lists.Add(data, twink, "finger", 900001)
Lists.Add(data, twink, "finger", 900002)
Lists.Add(data, twink, "finger", 900002)
Lists.Add(data, twink, "mainhand", 900003)
Profile.SetWeight("int", 5, twinkID)
check("share: the list to share", { twink.preset, twink.weights and twink.weights.int }, { "warrior_dps", 5 })

-- ------------------------------------------------------------------ the text
local text = Share.Encode(twink)
check("export: starts with the prefix", text:sub(1, #Share.PREFIX), "!IP:1!")
check("export: only letters, digits, - and _ after it", text:sub(#Share.PREFIX + 1):match("^[%w%-_]+$") ~= nil, true)
check("export: the same list gives the same text", Share.Encode(twink), text)
check("export: short (" .. #text .. " characters)", #text < 700, true)

local plan = decode(text)
check("read: what the list holds", plan and { plan.name, plan.class, plan.level, plan.faction, plan.preset, plan.missing, plan.leftOut, plan.unknownStats },
    { "19 Twink", "WARRIOR", 19, ns.FACTION.ALLIANCE, "warrior_dps", 0, 0, 0 })
check("read: the items, in order", plan and plan.slots, slotsOf(twink))
check("read: the weights in use", plan and plan.weights, Profile.Query(twinkID).weights)
check("read: spaces, line breaks and text around it do not matter",
    decode("Here it is: " .. text:sub(1, 30) .. "\n   " .. text:sub(31, 60) .. " \t" .. text:sub(61)) ~= nil, true)

-- Base64 at every length: names of 1 to 6 letters end the text at each place a group of three bytes can.
for n = 1, 6 do
    local id = Lists.Create(("abcdef"):sub(1, n))
    local back = decode(Share.Encode(Lists.Get(id)))
    check("read: name of " .. n .. " letters", back and back.name, ("abcdef"):sub(1, n))
    Lists.Delete(id)
end
Lists.Select(twinkID)

-- The fullest list there can be still fits.
local full = { name = "Full", class = "MAGE", level = 60, faction = ns.FACTION.HORDE, preset = "mage", weights = {}, slots = {} }
for _, group in ipairs(ns.Weights.GROUPS) do
    for _, stat in ipairs(group.stats) do full.weights[stat] = -123.456 end
end
for s, def in ipairs(Lists.SLOTS) do
    full.slots[def.key] = {}
    for i = 1, Lists.MAX_PER_SLOT do full.slots[def.key][i] = { id = 2000000 + s * 100 + i, bonus = 12345, enchant = 1234567 } end
end
local fullText = Share.Encode(full)
local fullPlan = decode(fullText)
check("full list: under the limit", #fullText - #Share.PREFIX < Share.MAX_LENGTH, true)
check("full list: read, its items and their enchants kept though the database lacks them", fullPlan and { fullPlan.missing, fullPlan.leftOut, fullPlan.enchantsMissing }, { 320, 0, 320 })

-- ------------------------------------------------------------------ texts that are refused
check("refused: not a list", problem("hello"), "That is not an ItemPlanner gear list. A list's text starts with !IP:1!.")
check("refused: a newer version", problem("!IP:2!abc"), "That list comes from a newer version of ItemPlanner. Update the addon, then import it again.")
local CUT = "The text is cut short or has been changed. Copy the whole of it again and paste it here."
check("refused: cut short", problem(text:sub(1, -5)), CUT)
check("refused: one letter cut", problem(text:sub(1, -2)), CUT)
local i = #text - 20
local changed = text:sub(1, i - 1) .. (text:sub(i, i) == "A" and "B" or "A") .. text:sub(i + 1)
check("refused: one letter changed", problem(changed), CUT)
check("refused: a letter base64 lacks", problem(text:sub(1, 20) .. "$" .. text:sub(22)), CUT)
check("refused: too long", problem(Share.PREFIX .. ("A"):rep(Share.MAX_LENGTH + 4)), "That text is too long to be a gear list.")
check("refused: nothing", problem(nil), "That is not an ItemPlanner gear list. A list's text starts with !IP:1!.")
check("refused: no database", select(2, Share.Decode(text, nil)), "The item database is not loaded.")

-- Made-up lines with a good check, as someone could write by hand.
local function body(lines)
    local base = { name = "Made up", class = "WARRIOR", level = "19", faction = "1" }
    for k, v in pairs(lines) do base[k] = v end
    local out = {}
    for _, k in ipairs({ "name", "class", "level", "faction", "preset", "weights" }) do
        if base[k] and base[k] ~= false then out[#out + 1] = k .. "=" .. base[k] end
    end
    for _, def in ipairs(Lists.SLOTS) do
        if base[def.key] then out[#out + 1] = def.key .. "=" .. base[def.key] end
    end
    for _, extra in ipairs(base) do out[#out + 1] = extra end
    return Share.Wrap(table.concat(out, "\n"))
end
check("made up: fine as it is", decode(body({})) ~= nil, true)
check("made up: a class the game lacks", problem(body({ class = "PIRATE" })), "The list is for a class this game does not have (PIRATE).")
check("made up: level 0", problem(body({ level = "0" })), "The list's level must be from 1 to 60.")
check("made up: level 61", problem(body({ level = "61" })), "The list's level must be from 1 to 60.")
check("made up: level 19.5", problem(body({ level = "19.5" })), "The list's level must be from 1 to 60.")
check("made up: faction 4", problem(body({ faction = "4" })), "The list's faction cannot be read.")
check("made up: no name", (decode(body({ name = false }))).name, "Imported list")
check("made up: a name too long", problem(body({ name = ("x"):rep(41) })), "The list's name is longer than 40 letters.")
check("made up: colours and pictures come out of a name, a typed pipe stays",
    (decode(body({ name = "A|cffff0000B|r |TInterface\\Icons\\X:0|t||C\1" }))).name, "Acffff0000Br TInterface\\Icons\\X:0t||C")
check("made up: a line that is not name=value", problem(body({ "nonsense" })), "The list cannot be read: a line of it is not in the form name=value.")
check("made up: a line twice", problem(body({ "level=20" })), "The list cannot be read: it has level twice.")
check("made up: a line this version does not know is skipped", decode(body({ "glyphs=ABC" })) ~= nil, true)
check("made up: talents that are no plan", problem(body({ "talents=ABC" })), "The list's talents cannot be read.")
check("made up: weights that are not numbers", problem(body({ weights = "str:abc" })), "The list's weights cannot be read.")
check("made up: a weight too big", problem(body({ weights = "str:5000" })), "The list's weights cannot be read.")
check("made up: a weight with no stat", problem(body({ weights = "str" })), "The list's weights cannot be read.")
local odd = decode(body({ weights = "bogus:1,str:2,sp:9,heal:1" }))
check("made up: an unknown stat is left out, sp is worked out", odd and { odd.unknownStats, odd.weights }, { 1, { str = 2, heal = 1, sp = 1 } })
check("made up: an item that is not a number", problem(body({ head = "12640,abc" })), "The list cannot be read: an item for Head is not an item.")
check("made up: suffix 0", problem(body({ wrist = "15331:0" })), "The list cannot be read: an item for Wrist is not an item.")
check("made up: item 0", problem(body({ head = "0" })), "The list cannot be read: an item for Head is not an item.")
check("made up: a huge item ID", problem(body({ head = "123456789012" })), "The list cannot be read: an item for Head is not an item.")
check("made up: too many items", problem(body({ head = ("12640,"):rep(21) })), "The list has more than 20 items for Head.")
local mixed = decode(body({ head = "1234567,12640", wrist = "15331:1,15331:" .. wristBonus, finger = "900001,900001,900002", feet = "15331" }))
check("made up: unknown items kept, wrong ones left out", mixed and { mixed.missing, mixed.leftOut, mixed.slots },
    { 1, 3, { head = { { id = 1234567 }, { id = 12640 } }, wrist = { { id = 15331, bonus = wristBonus } }, finger = { { id = 900001 }, { id = 900002 } } } })

-- Enchants: on their items by slot and position, after the items that were left out.
local enchanted = decode(body({ wrist = "15331:1,15331:" .. wristBonus, finger = "900001", mainhand = "1234567",
    "enchants=wrist.2:1885,finger.1:1885,wrist.1:1885,mainhand.1:4" }))
check("enchants: on the item that came across, wherever it now is", enchanted and enchanted.slots.wrist, { { id = 15331, bonus = wristBonus, enchant = 1885 } })
check("enchants: one that cannot go on its item, or whose item was left out, is left out",
    enchanted and { enchanted.enchantsLeftOut, enchanted.slots.finger[1].enchant }, { 2, nil })
check("enchants: one on an item the database lacks is kept", enchanted and enchanted.slots.mainhand[1].enchant, 4)
local unknownEnchant = decode(body({ wrist = "15331:" .. wristBonus, "enchants=wrist.1:7777777" }))
check("enchants: one the database lacks is kept", unknownEnchant and { unknownEnchant.enchantsMissing, unknownEnchant.slots.wrist[1].enchant }, { 1, 7777777 })
check("enchants: not an enchant", problem(body({ wrist = "15331:" .. wristBonus, "enchants=wrist.x:1885" })), "The list cannot be read: an enchant on it is not an enchant.")
check("enchants: a slot there is not", problem(body({ "enchants=nose.1:1885" })), "The list cannot be read: an enchant on it is not an enchant.")
local enchantList = Lists.Get(Lists.Create("Enchanted"))
Lists.Add(data, enchantList, "wrist", 15331, wristBonus)
Lists.Add(data, enchantList, "wrist", 15331, ns.Stats.Pool(data, data.items[15331])[2])
Lists.SetEnchant(data, enchantList, "wrist", 2, 1885)
local enchantText = Share.Encode(enchantList)
local enchantBack = decode(enchantText)
check("enchants: exported and read back", enchantBack and { enchantBack.slots.wrist[1].enchant, enchantBack.slots.wrist[2].enchant }, { nil, 1885 })
check("enchants: no line without enchants", decode(Share.Encode(twink)).enchantsLeftOut, 0)
Lists.Delete(Lists.Named("Enchanted"))
local enchantedID, enchantedMessage = Share.Import(enchantBack)
check("enchants: imported with the list", Lists.Get(enchantedID).slots.wrist[2].enchant, 1885)
check("enchants: the import says nothing of them when all came across", enchantedMessage:find("enchant", 1, true), nil)
local _, leftOutMessage = Share.Import(enchanted, "both")
check("enchants: the import says what was left out", leftOutMessage:find("Left out 2 enchants that cannot go on their items.", 1, true) ~= nil, true)
local _, oneLeftOut = Share.Import(decode(body({ name = "One out", wrist = "15331:" .. wristBonus, "enchants=wrist.2:1885" })), "both")
check("enchants: one left out", oneLeftOut:find("Left out 1 enchant that cannot go on its item.", 1, true) ~= nil, true)
local _, unknownMessage = Share.Import(unknownEnchant, "both")
check("enchants: the import says one is not in this database", unknownMessage:find("1 enchant is not in this database; it stays on its item but does not count.", 1, true) ~= nil, true)
Lists.Select(twinkID)
-- ------------------------------------------------------------------ importing
check("import: refused while a list has the name", { Share.Import(plan) }, { nil, "There is already a list called 19 Twink.", twinkID })
local before = listCount()
local bothID, message, short = Share.Import(plan, "both")
local both = Lists.Get(bothID)
check("import: keep both", { both.name, listCount(), Lists.Active() == bothID, short }, { "19 Twink 2", before + 1, true, "Imported 19 Twink 2." })
check("import: the message", message, "Imported 19 Twink 2: 5 items for a level 19 Warrior (Alliance).")
check("import: the items", slotsOf(both), slotsOf(twink))
check("import: the weights as the weights window keeps them", { both.preset, both.weights }, { "warrior_dps", twink.weights })
check("import: its own tables", both.slots.finger ~= twink.slots.finger and both.weights ~= twink.weights, true)
local bothAgain = Share.Import(plan, "both")
check("import: keep both again", Lists.Get(bothAgain).name, "19 Twink 3")
check("import: two imports of one text share nothing", Lists.Get(bothAgain).slots.finger ~= both.slots.finger, true)
Lists.Delete(bothAgain)
Lists.Delete(bothID)

Lists.Remove(twink, "finger", 3)
local twinkText = Share.Encode(twink)
local replacedID, _, replacedShort = Share.Import(decode(text), "replace")
check("import: replace keeps the id and puts the text's list there", { replacedID, replacedShort, #Lists.Get(twinkID).slots.finger },
    { twinkID, "Replaced 19 Twink.", 3 })
check("import: replace is chosen", Lists.Active(), twinkID)
twink = Lists.Get(twinkID)
check("import: the old table is gone", twinkText ~= Share.Encode(twink), true)

-- Presets on another account: built-in ones are always there; own ones may not be.
Lists.Select(nil)
local function weightsList(name, preset, weights)
    return { name = name, class = "WARRIOR", level = 19, faction = 1, preset = preset, weights = weights, slots = {} }
end
local plain = Share.Import(decode(Share.Encode(weightsList("Plain", nil, nil))))
check("presets: the class's own preset follows the class", { Lists.Get(plain).preset, Lists.Get(plain).weights }, { nil, nil })
local caster = Share.Import(decode(Share.Encode(weightsList("Caster", "mage", nil))))
check("presets: another built-in preset", { Lists.Get(caster).preset, Lists.Get(caster).weights }, { "mage", nil })
-- A text from an earlier version, naming a built-in preset this one no longer has: like an own preset the
-- account lacks, so the list ranks as it did.
local retired = { sta = 1.5, def = 1, dodge = 1 }
local oldPlan = decode(Share.Encode(weightsList("Old", nil, retired)))
oldPlan.preset = "tank"
local old = Share.Import(oldPlan)
check("presets: a built-in preset of an earlier version: its weights, as unsaved weights",
    { Lists.Get(old).preset, Lists.Get(old).weights, Profile.Query(old).weightsLabel }, { false, retired, "Unsaved weights" })
-- The same in the saved settings: the weights that were kept, or else the class's preset.
check("an earlier version's preset in a saved list: its changed weights stay, as unsaved weights",
    { select(3, Profile.WeightsOf({ preset = "tank", weights = retired }, "WARRIOR")) == retired, (Profile.WeightsOf({ preset = "tank", weights = retired }, "WARRIOR")) },
    { true, nil })
check("an earlier version's preset with no changes: the class's preset", { Profile.WeightsOf({ preset = "physical" }, "PRIEST") },
    { "priest_dps", ns.Weights.PRESETS.priest_dps, ns.Weights.PRESETS.priest_dps })
ns.db.presets.Twinky = { agi = 2, str = 1 }
local ownText = Share.Encode(weightsList("Own", "Twinky", nil))
local own = Share.Import(decode(ownText))
check("presets: an own preset this account has", { Lists.Get(own).preset, Lists.Get(own).weights }, { "Twinky", nil })
ns.db.presets.Twinky = { agi = 3 }
local _, ownChangedMessage = Share.Import(decode(ownText), "replace")
check("presets: the same name with other weights shows as changed", { Lists.Get(own).preset, Lists.Get(own).weights, Profile.Query(own).weightsLabel },
    { "Twinky", { agi = 2, str = 1 }, "Twinky, changed" })
check("presets: no word about it", ownChangedMessage:find("preset called") == nil, true)
ns.db.presets.Twinky = nil
local _, missingMessage = Share.Import(decode(ownText), "replace")
check("presets: an own preset this account lacks: unsaved weights", { Lists.Get(own).preset, Lists.Get(own).weights, Profile.Query(own).weightsLabel },
    { false, { agi = 2, str = 1 }, "Unsaved weights" })
check("presets: and the message says so", missingMessage,
    "Replaced Own: 0 items for a level 19 Warrior (Alliance). Its weights came from a preset called Twinky, which you do not have; they show as unsaved weights.")
local _, mixedMessage = Share.Import(decode(body({ name = "Mixed", weights = "bogus:1,str:2", head = "1234567,12640", wrist = "15331:1" })))
check("import: what did not come across", mixedMessage,
    "Imported Mixed: 2 items for a level 19 Warrior (Alliance). 1 of them is not in this database; it stays on the list, greyed out. "
    .. "Left out 1 item this database says cannot be there. Left out 1 weight for stats this version does not know.")
-- A list exported for "either faction" (before 2026-12-10) comes in for the importing character's faction.
local eitherID, eitherMessage = Share.Import(decode(body({ name = "Either", faction = "3" })))
check("import: either faction becomes the character's", { Lists.Get(eitherID).faction, eitherMessage },
    { ns.FACTION.ALLIANCE, "Imported Either: 0 items for a level 19 Warrior (Alliance)." })
Lists.Delete(eitherID)

-- ------------------------------------------------------------------ the window
Lists.Select(twinkID)
UI.List.Show()
check("window: export and import buttons", { UI.List.exportButton:GetText(), UI.List.importButton:GetText(), UI.List.exportButton:IsEnabled() },
    { "Export", "Import", true })
Lists.Select(nil)
UI.List.Refresh()
check("window: with none chosen it shows the first list, to export", { Lists.Active() ~= nil, UI.List.exportButton:IsEnabled() }, { true, true })
Lists.Select(twinkID)
UI.List.Refresh()

UI.List.exportButton:Click()
local S = UI.ShareWindow
check("export window: shown with the text, selected", { S.frame:IsShown(), S.frame._title, S.box:GetText(), T.focus == S.box },
    { true, "Export: 19 Twink", Share.Encode(twink), true })
check("export window: what it holds", S.message:GetText(), ("%d characters: the list's class, level, faction, weights and 5 items."):format(#Share.Encode(twink)))
check("export window: only Close", { S.primary:GetText(), S.primary:IsShown(), S.cancel:IsShown(), S.replace:IsShown() }, { "Close", true, false, false })
T.type(S.box, "oops")
check("export window: the text cannot be changed", S.box:GetText(), Share.Encode(twink))
S.primary:Click()
check("export window: Close", S.frame:IsShown(), false)

UI.List.importButton:Click()
check("import window: empty, Import greyed out", { S.frame:IsShown(), S.frame._title, S.box:GetText(), S.primary:GetText(), S.primary:IsEnabled(), S.cancel:IsShown() },
    { true, "Import a gear list", "", "Import", false, true })
T.type(S.box, "nonsense")
check("import window: Import once there is text", S.primary:IsEnabled(), true)
S.box:ClearFocus()
S.scroll:GetScript("OnMouseUp")(S.scroll, "LeftButton")
check("import window: a click below the text puts the cursor in the box", T.focus == S.box, true)
S.box:ClearFocus()
S.frame.Inset:GetScript("OnMouseUp")(S.frame.Inset, "LeftButton")
check("import window: so does a click on the box's edge", T.focus == S.box, true)
S.primary:Click()
check("import window: a bad text is refused, in red", { S.message:GetText(), S.frame:IsShown() },
    { "That is not an ItemPlanner gear list. A list's text starts with !IP:1!.", true })
T.type(S.box, text)
S.primary:Click()
check("import window: asks about a list of the same name", { S.message:GetText(), S.replace:IsShown(), S.keepBoth:IsShown(), S.primary:IsShown() },
    { "There is already a list called 19 Twink. Replace it with this one, or keep both? The new one would be called 19 Twink 2.", true, true, false })
T.type(S.box, text .. " ")
check("import window: typing again starts over", { S.replace:IsShown(), S.primary:IsShown(), S.message:GetText() }, { false, true, "" })
S.primary:Click()
before = listCount()
S.keepBoth:Click()
local newID = Lists.Active()
check("import window: keep both", { listCount(), Lists.Get(newID).name, UI.List.frame:IsShown(), UI.List.status:GetText() },
    { before + 1, "19 Twink 2", true, "Imported 19 Twink 2." })
check("import window: says what came across, then closes", { S.frame:IsShown(), S.message:GetText(), S.primary:GetText(), S.cancel:IsShown() },
    { true, "Imported 19 Twink 2: 5 items for a level 19 Warrior (Alliance).", "Close", false })
check("import window: the list menu has the new list, chosen", T.entry(T.menuOf(UI.List.listDrop), "19 Twink 2").isSelected(), true)
S.primary:Click()
check("import window: closed", S.frame:IsShown(), false)

T.choose(T.menuOf(UI.List.listDrop), "Import a list...")
check("menu: Import a list opens the window", { S.frame:IsShown(), S.frame._title, S.box:GetText() }, { true, "Import a gear list", "" })
T.type(S.box, text)
S.primary:Click()
before = listCount()
S.replace:Click()
check("import window: replace", { listCount(), Lists.Active(), UI.List.status:GetText() }, { before, twinkID, "Replaced 19 Twink." })
UI.List.importButton:Click()
T.press("ESCAPE")
check("import window: Escape closes it", S.frame:IsShown(), false)

-- ------------------------------------------------------------------ Pawn strings, from the weights window
local W = UI.Weights
UI.Main.editWeightsButton:Click()
check("pawn: the weights window's buttons", { W.target, W.importPawnButton:GetText(), W.exportPawnButton:GetText() }, { nil, "Import Pawn", "Export Pawn" })
W.exportPawnButton:Click()
check("pawn export: the search's weights, selected", { S.frame:IsShown(), S.frame._title, S.box:GetText(), T.focus == S.box, S.primary:GetText(), S.cancel:IsShown() },
    { true, "Pawn string: Warrior: DPS", (ns.Pawn.Encode("Warrior: DPS", ns.Weights.PRESETS.warrior_dps)), true, "Close", false })
check("pawn export: what Pawn has no stat for", S.message:GetText(),
    "Left out, as Pawn has no such stat: Melee critical strike rating, Melee hit rating and Armor penetration rating.")
T.type(S.box, "oops")
check("pawn export: the text cannot be changed", S.box:GetText(), (ns.Pawn.Encode("Warrior: DPS", ns.Weights.PRESETS.warrior_dps)))
S.primary:Click()

W.importPawnButton:Click()
check("pawn import: an empty box for the search's weights", { S.frame:IsShown(), S.frame._title, S.box:GetText(), S.primary:GetText(), S.primary:IsEnabled(),
    S.info:GetText():find("the main window's search", 1, true) ~= nil }, { true, "Import a Pawn string", "", "Import", false, true })
T.type(S.box, "hello")
S.primary:Click()
check("pawn import: not a Pawn string, refused", { S.message:GetText(), Profile.Query(nil).preset }, { ns.Pawn.NOT_PAWN, "warrior_dps" })
T.type(S.box, "( Pawn: v1: \"Rogue PvP\": Class=Rogue, Agility=1, CritRating=14, IsPlate=X )")
S.primary:Click()
local pawnQuery = Profile.Query(nil)
check("pawn import: in use, as unsaved weights", { pawnQuery.weights, pawnQuery.preset, pawnQuery.weightsLabel }, { { agi = 1, crit = 1 }, nil, "Unsaved weights" })
check("pawn import: says what it did", { S.message:GetText(), S.primary:GetText(), S.cancel:IsShown() }, {
    "The weights of Rogue PvP are in use now, as unsaved weights. To keep them, click Save in the weights window. Pawn counts crit, hit and the "
    .. "other ratings per percent; here they are per rating point (1% crit is 14 points, 1% hit 10). Not used: IsPlate.", "Close", false })
check("pawn import: the weights window shows them and offers the name", { W.rows.agi:IsShown(), W.rows.crit.box:GetText(), W.nameBox:GetText(),
    W.status:GetText() }, { true, "1", "Rogue PvP", "Pawn's weights are in use. Click Save to keep them as a preset." })
check("pawn import: the main window searched with them", UI.Main.query.weights, { agi = 1, crit = 1 })
W.saveButton:Click()
check("pawn import: Save keeps them as a preset", { ns.db.presets["Rogue PvP"], Profile.Query(nil).preset }, { { agi = 1, crit = 1 }, "Rogue PvP" })
S.primary:Click()

-- A gear list's weights.
Lists.Select(twinkID)
UI.List.Show()
UI.List.settingsRow.editWeights:Click()
check("pawn: the list's weights window", W.target, twinkID)
W.importPawnButton:Click()
check("pawn import: says it is for the list", S.info:GetText():find("19 Twink", 1, true) ~= nil, true)
T.type(S.box, "( Pawn: v1: \"Tank\": Stamina=1, DodgeRating=12 )")
S.primary:Click()
check("pawn import: on the list only", { Lists.Get(twinkID).weights, Lists.Get(twinkID).preset, Profile.Query(nil).preset }, { { sta = 1, dodge = 1 }, false, "Rogue PvP" })
S.primary:Click()
W.exportPawnButton:Click()
check("pawn export: unsaved weights take the list's name", { S.frame._title, S.box:GetText(), S.message:GetText() },
    { "Pawn string: 19 Twink", "( Pawn: v1: \"19 Twink\": Stamina=1, DodgeRating=12 )", "" })
S.primary:Click()
W.importPawnButton:Click()
Lists.Delete(twinkID)
T.type(S.box, "( Pawn: v1: \"Late\": Stamina=2 )")
S.primary:Click()
check("pawn import: its list deleted meanwhile", { S.message:GetText(), Profile.Query(nil).preset }, { "That gear list has been deleted.", "Rogue PvP" })
S.primary:SetEnabled(true)
T.press("ESCAPE")
