<?php

declare(strict_types=1);

/*
 * Builder tests. Run with `php build.php test` or `php tests/run.php` from DatabaseBuilder/.
 * They read the real game tables in Source/ and, when installed, QuestieDB.
 * Returns 0 when every test passes.
 */

namespace ItemPlanner\Builder\Tests;

use ItemPlanner\Builder\Availability;
use ItemPlanner\Builder\BuildComparison;
use ItemPlanner\Builder\BuildError;
use ItemPlanner\Builder\CmangosImport;
use ItemPlanner\Builder\DatabaseBuild;
use ItemPlanner\Builder\DataWriter;
use ItemPlanner\Builder\Enchants;
use ItemPlanner\Builder\FormulaCheck;
use ItemPlanner\Builder\GameData;
use ItemPlanner\Builder\Harvest;
use ItemPlanner\Builder\ItemRecord;
use ItemPlanner\Builder\Lua\LuaReader;
use ItemPlanner\Builder\Lua\LuaWriter;
use ItemPlanner\Builder\Sources\Cbor;
use ItemPlanner\Builder\Sources\Cmangos;
use ItemPlanner\Builder\Sources\ItemSources;
use ItemPlanner\Builder\Sources\QuestieDb;
use ItemPlanner\Builder\Sources\Recipes;
use ItemPlanner\Builder\Stats;
use ItemPlanner\Builder\Suffixes;
use ItemPlanner\Builder\TooltipParser;

$root = dirname(__DIR__);
error_reporting(E_ALL);
ini_set('display_errors', 'stderr');
set_error_handler(static function (int $level, string $message, string $file, int $line): bool {
    throw new \ErrorException($message, 0, $level, $file, $line);
});
spl_autoload_register(static function (string $class) use ($root): void {
    $prefix = 'ItemPlanner\\Builder\\';
    if (str_starts_with($class, $prefix)) {
        $file = $root . '/src/' . str_replace('\\', '/', substr($class, strlen($prefix))) . '.php';
        if (is_file($file)) {
            require_once $file;
        }
    }
});

$failures = 0;
$passes = 0;
$check = static function (string $name, mixed $actual, mixed $expected) use (&$failures, &$passes): void {
    if ($actual === $expected) {
        $passes++;
        return;
    }
    $failures++;
    echo "FAIL $name\n  expected: " . json_encode($expected) . "\n  actual:   " . json_encode($actual) . "\n";
};

// ---------------------------------------------------------------- game tables and the suffix formula
$build = GameData::newestBuild("$root/Source");
$g = GameData::load("$root/Source", $build);
$s = new Suffixes($g);
$inv = static fn (int $id): int => $g->items[$id]['invType'];

// 19069 on build 71346; 71427 added three staves of the World Tree.
$check('gear count', count($g->gearIds()), 19072);

// Budgets behind the in-game fixtures.
$check('budget ilvl 23 Good_2', $g->budgets[23]['Good'][2], 4);
$check('budget ilvl 37 Good_3', $g->budgets[37]['Good'][3], 6);
$check('budget ilvl 63 Good_1', $g->budgets[63]['Good'][1], 21);
$check('budget ilvl 42 Good_0', $g->budgets[42]['Good'][0], 17);

// In-game results, 2026-12-08: base item level, quality 2 (uncommon), slot from Item.csv.
$check('Wrangler\'s Wristbands of the Monkey', $s->suffixStats(12721, 23, 2, $inv(15331)), ['agi' => 3, 'sta' => 3]);
$check('Gloom Reaper of the Bear', $s->suffixStats(12722, 37, 2, $inv(863)), ['sta' => 4, 'str' => 4]);
$check('Master\'s Gloves of the Sorcerer', $s->suffixStats(12745, 63, 2, $inv(10251)), ['int' => 15, 'sp' => 8, 'sta' => 9]);
$check('Monk\'s Staff of Power', $s->suffixStats(12733, 42, 2, $inv(866)), ['ap' => 34]);
$check('rounding down would be wrong', (int) floor(6666 * 4 / 10000), 2);

// Base stats from ItemSparse shares use the same formula.
$base = static function (int $id) use ($g, $s): array {
    $row = $g->sparse[$id];
    $budget = $s->budget($row['itemLevel'], $row['quality'], $row['invType']);
    $out = [];
    foreach ($row['statShares'] as $code => $share) {
        $out[Stats::fromCode($code)] = Suffixes::roundHalfUp($share * $budget / 10000);
    }
    ksort($out);
    return $out;
};
$check('Lionheart Helm base stats', $base(12640), ['crit' => 28, 'hit' => 20, 'str' => 18]);
$check('Thunderfury base stats', $base(19019), ['agi' => 5, 'res_fire' => 8, 'res_nature' => 9, 'sta' => 8]);
$check('off-hand weapon uses index 3', $base(18847)['sta'] ?? null, 7);

// Pools.
$pool = $s->poolForItem(15331);
$names = array_map(static fn (int $b): ?string => $s->bonus($b)['name'], $s->namedStatBonuses($pool['bonuses']));
$check('15331 tree', $pool['tree'], 6318);
$check('15331 suffix count', count($names), 26);
$check('15331 can be of the Bear', in_array('of the Bear', $names, true), true);
$pool = $s->poolForItem(10251);
$names = array_map(static fn (int $b): ?string => $s->bonus($b)['name'], $s->namedStatBonuses($pool['bonuses']));
$check('10251 tree', $pool['tree'], 5654);
$check('10251 suffix count', count($names), 24);
$check('10251 cannot be of the Bear', in_array('of the Bear', $names, true), false);
$check('15331 is random-suffix', $s->isRandomSuffix(15331), true);
$tree6130 = array_search(6130, $g->treeOfItem, true);
$check('tree 6130 items are plain items', $s->isRandomSuffix((int) $tree6130), false);
$tree6138 = array_search(6138, $g->treeOfItem, true);
if ($tree6138 !== false) {
    $check('tree 6138 items have no suffix options yet', $s->isRandomSuffix((int) $tree6138), false);
}
$check('interface number', DataWriter::interfaceNumber('1.60.1.71309'), 16001);

// ---------------------------------------------------------------- Lua reading and writing
$text = <<<'LUA'
ItemPlannerHarvestDB = {
	["chars"] = {
		["Ann-MAGE"] = {
			["level"] = 19,
			["items"] = {
				[15331] = {
					["info"] = { ["name"] = "Wrangler's \"Wristbands\"\n", ["quality"] = 2, },
					["tip"] = {
						{ ["l"] = "Line one", }, -- [1]
						{ ["l"] = "Speed 1.90", ["r"] = "x\0651", }, -- [2]
					},
				},
			},
			["ratio"] = 1.5,
			["flag"] = true,
		},
	},
}
Second = nil
LUA;
$vars = LuaReader::assignments($text, 'test');
$item = $vars['ItemPlannerHarvestDB']['chars']['Ann-MAGE']['items'][15331];
$check('lua string escapes', $item['info']['name'], "Wrangler's \"Wristbands\"\n");
$check('lua positional entries', $item['tip'][2]['l'], 'Speed 1.90');
$check('lua decimal escape', $item['tip'][2]['r'], 'xA1');
$check('lua float', $vars['ItemPlannerHarvestDB']['chars']['Ann-MAGE']['ratio'], 1.5);
$check('lua nil assignment', array_key_exists('Second', $vars), true);
$sample = ['a "q"\\b', 3, 1.25, true, ['x' => 1, 'end' => 2, 'two words' => [1, 2, 3]], "ctrl\x01\x31"];
// Lua lists are 1-based, so they come back keyed from 1.
$check('lua round trip', LuaReader::parse(LuaWriter::value($sample)),
    [1 => 'a "q"\\b', 2 => 3, 3 => 1.25, 4 => true, 5 => ['x' => 1, 'end' => 2, 'two words' => [1 => 1, 2 => 2, 3 => 3]], 6 => "ctrl\x01\x31"]);

// ---------------------------------------------------------------- CBOR
$check('cbor map', Cbor::decode("\xA2\x01\x62ab\x02\x82\x01\x02"), [1 => 'ab', 2 => [1, 2]]);
$check('cbor negative', Cbor::decode("\x38\x63"), -100);
$check('cbor half float', Cbor::decode("\xF9\x3E\x00"), 1.5);

// ---------------------------------------------------------------- tooltip parsing
$tip = TooltipParser::parse([
    ['l' => 'Lionheart Helm', 'r' => ''],
    ['l' => 'Binds when equipped', 'r' => ''],
    ['l' => 'Unique-Equipped', 'r' => ''],
    ['l' => '44 - 115 Damage', 'r' => 'Speed 1.90'],
    ['l' => '(41.8 damage per second)', 'r' => ''],
    ['l' => 'Classes: Mage, Warlock', 'r' => ''],
    ['l' => 'Requires Level 56', 'r' => ''],
    ['l' => 'Requires Blacksmithing (300)', 'r' => ''],
    ['l' => 'Requires Timbermaw Hold - Honored', 'r' => ''],
    ['l' => 'Requires Knight-Lieutenant', 'r' => ''],
    ['l' => 'Equip: Increases attack power by 20.', 'r' => ''],
    ['l' => 'Equip: Improves your chance to get a critical strike by 1%.', 'r' => ''],
    ['l' => 'Use: Summons a pet.', 'r' => ''],
    ['l' => 'Battlegear of Might (0/8)', 'r' => ''],
    ['l' => 'Helm of Might', 'r' => ''],
    ['l' => '(3) Set: +20 Armor.', 'r' => ''],
]);
$check('tooltip bind', $tip['bind'], 'equip');
$check('tooltip unique-equipped', $tip['uniqueEquipped'], true);
$check('tooltip weapon', $tip['weapon'], ['dmgmin' => 44, 'dmgmax' => 115, 'speed' => 1.9, 'dps' => 41.8]);
$check('tooltip classes', $tip['classMask'], 128 | 256);
$check('tooltip required level', $tip['reqLevel'], 56);
$check('tooltip requirement kinds', array_column($tip['requirements'], 'kind'), ['prof', 'rep', 'pvp']);
$check('tooltip effect stats', $tip['effectStats'], ['ap' => 20]);
$check('tooltip percent lines kept apart', $tip['percent'],
    [['stat' => 'crit_pct', 'value' => 1.0, 'line' => 'Equip: Improves your chance to get a critical strike by 1%.']]);
$check('tooltip unscored lines', $tip['unscored'], ['Use: Summons a pet.']);
$check('tooltip set name', $tip['setName'], 'Battlegear of Might');

// A shield's own block is a plain line under its armor; the "block value" line is an effect, as on any item.
$tip = TooltipParser::parse([
    ['l' => 'Blessed Qiraji Bulwark', 'r' => ''],
    ['l' => 'Off Hand', 'r' => 'Shield'],
    ['l' => '2,964 Armor', 'r' => ''],
    ['l' => '55 Block', 'r' => ''],
    ['l' => '+20 Stamina', 'r' => ''],
    ['l' => 'Equip: Increases the Block Value of your shield by 15.', 'r' => ''],
]);
$check('tooltip: a shield\'s own block, apart from its block value effect', [$tip['shieldBlock'], $tip['effectStats'], $tip['plainStats']],
    [55, ['blockvalue' => 15], ['sta' => 20]]);
$check('tooltip: no shield block on other items', TooltipParser::parse([['l' => 'Lionheart Helm', 'r' => ''], ['l' => '565 Armor', 'r' => '']])['shieldBlock'], 0);

// Lines seen in the first real harvest (build 71346).
$tip = TooltipParser::parse([
    ['l' => 'Benediction', 'r' => ''],
    ['l' => '+6 to All Resistances', 'r' => ''],
    ['l' => 'Equip: Improves your chance to hit by 1.6%.', 'r' => ''],
    ['l' => 'Equip: Increases healing done by up to 112 and damage done by up to 37 for all magical spells and effects.', 'r' => ''],
    ['l' => 'Equip: +6 Attack Power against Undead.', 'r' => ''],
    ['l' => 'Equip: Increased Two-Handed Axes +1.', 'r' => ''],
    ['l' => 'Equip: +1 Weapon Damage.', 'r' => ''],
    ['l' => 'Equip: Increases healing done by magical spells and effects by up to 300.', 'r' => ''],
    ['l' => 'Equip: Reduces chance to be Dodged or Parried by 1.0%.', 'r' => ''],
    ['l' => 'Equip: Increases your attack speed and casting speed by 3.0%.', 'r' => ''],
    ['l' => 'Equip: Your spells pierce 27 Magical Resistance.', 'r' => ''],
    ['l' => 'Use: Add this appearance to your Account collection.', 'r' => ''],
    // From the full harvest.
    ['l' => 'Equip: Decreased Cooking -1.', 'r' => ''],
    ['l' => 'Equip: +18 Attack Power against Mechanical units.', 'r' => ''],
    ['l' => 'Equip: Increases damage done to Humanoids by magical spells and effects by up to 14.', 'r' => ''],
    ['l' => 'Equip: +420 Attack Power in Cat, Bear, and Dire Bear forms only.', 'r' => ''],
    ['l' => 'Equip: Increased Defense +7.', 'r' => ''],
]);
$check('tooltip: all resistances', $tip['plainStats'], ['res_all' => 6]);
$check('tooltip: decimal percents', array_map(fn($p) => [$p['stat'], $p['value']], $tip['percent']),
    [['hit_pct', 1.6], ['expertise_pct', 1.0], ['haste_pct', 3.0]]);
$check('tooltip: two-stat line and new effects', $tip['effectStats'],
    ['heal' => 412, 'spelldmg' => 37, 'ap_undead' => 6, 'skill_2h_axe' => 1, 'weapondmg' => 1, 'spellpen' => 27,
     'skill_cooking' => -1, 'ap_mechanical' => 18, 'sd_humanoid' => 14, 'feral_ap' => 420, 'def' => 7]);
$check('tooltip: nothing left unscored', $tip['unscored'], []);

$check('fold: sp goes into healing and damage when either is there', Stats::foldSpellPower(['sp' => 7, 'heal' => 26, 'spelldmg' => 9, 'int' => 4]),
    ['heal' => 33, 'int' => 4, 'spelldmg' => 16]);
$check('fold: sp alone stays', Stats::foldSpellPower(['sp' => 7, 'int' => 4]), ['sp' => 7, 'int' => 4]);

// ---------------------------------------------------------------- game stat names
$unknown = [];
$check('game stats: a resistance reported twice counts once',
    Stats::fromGame(['RESISTANCE2_NAME' => 18, 'ITEM_MOD_FIRE_RESISTANCE_SHORT' => 18, 'RESISTANCE0_NAME' => 394], $unknown),
    ['armor' => 394, 'res_fire' => 18]);
$check('game stats: feral attack power and mana per 5',
    Stats::fromGame(['ITEM_MOD_MELEE_ATTACK_POWER_SHORT' => 420, 'ITEM_MOD_POWER_REGEN0_SHORT' => 3, 'ITEM_MOD_MADE_UP_SHORT' => 1], $unknown),
    ['feral_ap' => 420, 'mp5' => 3]);
$check('game stats: a new key is reported', $unknown, ['ITEM_MOD_MADE_UP_SHORT']);
// Every game name lands on a stat the table codes use, a tooltip skill or creature line, or one of a few others,
// so a typo in a stat name shows here.
$tooltipStats = array_values(TooltipParser::SKILLS);
foreach (TooltipParser::CREATURES as $c) {
    $tooltipStats[] = "ap_$c";
    $tooltipStats[] = "sd_$c";
}
$check('game stats: every name maps to a known stat', array_values(array_diff(
    array_unique(array_values(Stats::GAME_KEYS)), array_values(Stats::CODES), $tooltipStats, ['weapondmg', 'res_all', 'dps', 'armor']
)), []);
$check('game stats: every tooltip skill has a game name', array_values(array_diff(array_values(TooltipParser::SKILLS), array_values(Stats::GAME_KEYS))), []);

// ---------------------------------------------------------------- enchants
$enchRow = static function (array $over): array {
    $row = ['ID' => '1', 'Name_lang' => 'x'];
    for ($i = 0; $i < 3; $i++) {
        $row["Effect_$i"] = $row["EffectPointsMin_$i"] = $row["EffectArg_$i"] = '0';
    }
    return array_merge($row, $over);
};
$aura = static fn (int $aura, int $misc, int|float $points, int $index = 0): array => ['Effect' => '6', 'EffectAura' => (string) $aura,
    'EffectMiscValue_0' => (string) $misc, 'EffectBasePointsF' => (string) $points, 'EffectIndex' => (string) $index];
$check('enchant: a stat effect, spell power as healing and damage',
    Enchants::decode($enchRow(['Effect_0' => '5', 'EffectArg_0' => '45', 'EffectPointsMin_0' => '12', 'Effect_1' => '5', 'EffectArg_1' => '7', 'EffectPointsMin_1' => '4']), []),
    [['heal' => 12, 'spelldmg' => 12, 'sta' => 4], []]);
$check('enchant: armour from a resistance effect, weapon damage',
    Enchants::decode($enchRow(['Effect_0' => '4', 'EffectArg_0' => '0', 'EffectPointsMin_0' => '32', 'Effect_1' => '2', 'EffectPointsMin_1' => '5']), []),
    [['armor' => 32, 'weapondmg' => 5], []]);
$check('enchant: melee and ranged attack power are one attack power',
    Enchants::decode($enchRow(['Effect_0' => '3', 'EffectArg_0' => '9']), [9 => [$aura(99, 0, 30), $aura(124, 0, 30, 1)]]), [['ap' => 30], []]);
$check('enchant: ranged attack power alone',
    Enchants::decode($enchRow(['Effect_0' => '3', 'EffectArg_0' => '9']), [9 => [$aura(124, 0, 24)]]), [['rap' => 24], []]);
$check('enchant: all stats, all resistances, defense, mana per 5',
    Enchants::decode($enchRow(['Effect_0' => '3', 'EffectArg_0' => '9']), [9 => [$aura(29, -1, 4), $aura(22, 126, 5, 1), $aura(30, 95, 7, 2), $aura(85, 0, 4, 3)]]),
    [['agi' => 4, 'def' => 7, 'int' => 4, 'mp5' => 4, 'res_all' => 5, 'spi' => 4, 'sta' => 4, 'str' => 4], []]);
$check('enchant: spell damage and healing auras, one school',
    Enchants::decode($enchRow(['Effect_0' => '3', 'EffectArg_0' => '9']), [9 => [$aura(13, 126, 18), $aura(135, 126, 18, 1), $aura(13, 16, 20, 2)]]),
    [['heal' => 18, 'sd_frost' => 20, 'spelldmg' => 18], []]);
$check('enchant: percents are kept unscored, haste once',
    Enchants::decode($enchRow(['Effect_0' => '3', 'EffectArg_0' => '9']), [9 => [$aura(54, 0, 1), $aura(55, 0, 1, 1), $aura(319, 0, 1, 2), $aura(140, 0, 1, 3)]]),
    [['haste_pct' => 1, 'hit_pct' => 1, 'spellhit_pct' => 1], ['haste_pct', 'hit_pct', 'spellhit_pct']]);
$check('enchant: a proc and an unknown aura are named, not scored',
    Enchants::decode($enchRow(['Effect_0' => '1', 'EffectArg_0' => '20007', 'Effect_1' => '3', 'EffectArg_1' => '9']), [9 => [$aura(42, 0, 0)]]),
    [[], ['proc', 'aura 42']]);
$check('enchant text: $k numbers', Enchants::text($enchRow(['Name_lang' => 'Stamina +$k2 and Armor +$k1', 'EffectPointsMin_0' => '32', 'EffectPointsMin_1' => '4']), []),
    'Stamina +4 and Armor +32');
$check('enchant text: another spell\'s numbers', Enchants::text($enchRow(['Name_lang' => '+$1220596M1% Critical Strike Chance']), [1220596 => [$aura(52, 0, 1)]]),
    '+1% Critical Strike Chance');
$check('enchant text: a spell description it cannot fill in', Enchants::text($enchRow(['Name_lang' => '$@spelldesc1225951']), []), null);
$check('enchant text: agrees with its stats', [
    Enchants::textDiffers('Stamina +4 and Armor +32', ['armor' => 32, 'sta' => 4]),
    Enchants::textDiffers('Mana Regen 4 per 5 sec.', ['mp5' => 4]),
    Enchants::textDiffers('Attack Power +26 and +1% Critical Strike', ['ap' => 26, 'crit_pct' => 1]),
    Enchants::textDiffers('Iron Spike (8-12)', []),
], [false, false, false, false]);
$check('enchant text: disagrees with its stats', Enchants::textDiffers('Defense +5', ['def' => 2]), true);

$enchants = Enchants::load($g);
$en = $enchants->enchants;
$check('enchants: Enchanting recipes read', ($enchants->counts['sources: Enchanting'] ?? 0) >= 180, true);
$check('enchants: Superior Strength on bracers', [$en[1885]['text'], $en[1885]['stats'], $en[1885]['sources']],
    ['Strength +9', ['str' => 9], [['Enchant Bracer - Superior Strength', 4, 512, 30, 0, Enchants::ENCHANTING, 0, 0]]]);
$check('enchants: Strength +15 from three recipes for three kinds of item', array_column($en[2563]['sources'], 0),
    ['Enchant 2H Weapon - Lesser Strength', 'Enchant Gloves - Superior Strength', 'Enchant Weapon - Strength']);
$check('enchants: Spell Power on a weapon', [$en[2504]['stats'], $en[2504]['sources'][0][1]], [['heal' => 30, 'spelldmg' => 30], 2]);
$check('enchants: Crusader is a proc', [$en[1900]['stats'], $en[1900]['flags']], [[], Enchants::F_EXTRA]);
$check('enchants: Forever\'s new Living Stats', $en[7645]['stats'], ['agi' => 4, 'int' => 4, 'res_nature' => 15, 'spi' => 4, 'sta' => 4, 'str' => 4]);
$check('enchants: an Engineering tinker named after its recipe', [$en[7919]['text'], $en[7919]['sources'][0][5]], ['Tinker: Teleport', Enchants::ENGINEERING]);
if ($enchants->itemsRead) {
    $check('enchants: an armour kit', [$en[8487]['text'] ?? null, $en[8487]['stats'] ?? null, $en[8487]['sources'] ?? null],
        ['Stamina +4 and Armor +32', ['armor' => 32, 'sta' => 4], [['Thick Armor Kit', 4, 1050016, 30, 8173, 0, 30, 0]]]);
    $check('enchants: armour kits go on gear of an item level', [$en[8481]['itemLevel'] ?? null, $en[8487]['itemLevel'] ?? null, $en[1885]['itemLevel']], [0, 25, 0]);
    $check('enchants: a Zul\'Gurub head and leg enchant is for one class at level 60', array_slice($en[2583]['sources'][0] ?? [], 6), [60, 1]);
    $check('enchants: a druid\'s item', array_slice($en[7124]['sources'][0] ?? [], 6), [40, 1024]);
    $check('enchants: an item every class can use', array_slice($en[2544]['sources'][0] ?? [], 6), [0, 0]);
    $check('enchants: an Arcanum for the head and legs', [$en[2544]['stats'] ?? null, $en[2544]['sources'][0][2] ?? null, $en[2544]['sources'][0][4] ?? null],
        [['heal' => 8, 'spelldmg' => 8], (1 << 1) | (1 << 7), 18330]);
    $check('enchants: a Zul\'Gurub shoulder enchant', [$en[2606]['stats'] ?? null, $en[2606]['sources'][0][4] ?? null], [['ap' => 30], 20077]);
    $check('enchants: a scope', [$en[2523]['stats'] ?? null, $en[2523]['flags'] ?? null, $en[2523]['sources'][0][1] ?? null], [['hit_pct' => 3], Enchants::F_EXTRA, 2]);
    $check('enchants: a formula that teaches the recipe is not a source', array_column($en[1885]['sources'], 4), [0]);
    $check('enchants: Forever\'s scrolls that repeat a recipe are not sources',
        [array_column($en[2563]['sources'], 4), ($enchants->counts['scrolls that repeat a recipe left out'] ?? 0) > 100], [[0, 0, 0], true]);
    $check('enchants: QA items are left out', isset($en[7603]) ? array_column($en[7603]['sources'], 0) : null, ['Enchant Shield - Law of Nature']);
} else {
    echo "(ItemXItemEffect not downloaded: item enchant tests skipped)\n";
}
// ---------------------------------------------------------------- unused-item rules
$check('low-level copies: a new level 1 copy of a level 60 item, and nothing else', ItemRecord::lowLevelCopies([
    18821 => ['name' => 'Quick Strike Ring', 'reqLevel' => 60],
    288927 => ['name' => 'Quick Strike Ring', 'reqLevel' => 1],
    18429 => ['name' => "First Sergeant's Plate Bracers", 'reqLevel' => 58],
    272580 => ['name' => "First Sergeant's Plate Bracers", 'reqLevel' => 45],
    12015 => ['name' => 'Swamp Ring', 'reqLevel' => 52],
    270052 => ['name' => 'Swamp Ring', 'reqLevel' => 0],
    22003 => ['name' => 'Darkmantle Boots', 'reqLevel' => 0],
    226851 => ['name' => 'Darkmantle Boots', 'reqLevel' => 0],
    289500 => ['name' => 'Some New Ring', 'reqLevel' => 1],
]), [288927 => 18821]);
$check('set classes: the open pieces of a set take the class its ring names; other sets are left alone', ItemRecord::setClasses([
    22476 => ['itemSet' => 524, 'classMask' => 0],      // Bonescythe Breastplate
    22477 => ['itemSet' => 524, 'classMask' => 0],      // Bonescythe Legplates
    23060 => ['itemSet' => 524, 'classMask' => 8],      // Bonescythe Ring: Classes: Rogue
    16866 => ['itemSet' => 209, 'classMask' => 1],      // Helm of Might: every piece names the class already
    16861 => ['itemSet' => 209, 'classMask' => 1],
    15056 => ['itemSet' => 141, 'classMask' => 0],      // a crafted set open to everyone
    15055 => ['itemSet' => 141, 'classMask' => 0],
    90001 => ['itemSet' => 900, 'classMask' => 0],      // pieces that name different classes: nothing to go by
    90002 => ['itemSet' => 900, 'classMask' => 8],
    90003 => ['itemSet' => 900, 'classMask' => 1024],
    18821 => ['itemSet' => 0, 'classMask' => 0],        // not in a set
    18822 => ['itemSet' => 0, 'classMask' => 8],
]), [22476 => 8, 22477 => 8]);
$check('junk: monster weapon', ItemRecord::junkRule('Monster - Axe, 2H Large Double Bladed'), 'monster weapon');
$check('junk: QA test ring', ItemRecord::junkRule('QATest +1000 Spell Dmg Ring'), 'test item');
$check('junk: developer name', ItemRecord::junkRule('90 Epic Warrior Neck'), 'developer name');
$check('junk: D02 name', ItemRecord::junkRule('Black Leather D02 Bracers'), 'developer name');
$check('junk: DNT', ItemRecord::junkRule('Hidden Ring (DNT)'), 'do not use');
$check('not junk: Testament', ItemRecord::junkRule('Testament of Hope'), null);
$check('not junk: Old', ItemRecord::junkRule('Old Moneybag'), null);
$check('junk: OLD run into the name', [ItemRecord::junkRule('OLDWinterhoof Cleansing Totem'), ItemRecord::junkRule('OLDMonster - Chest, Plate Silver')],
    ['old or unused', 'old or unused']);
$check('not junk: Olde', ItemRecord::junkRule('Olde Lamplighter Cap'), null);
$check('not junk: real item', ItemRecord::junkRule('Lionheart Helm'), null);

// ---------------------------------------------------------------- factions and availability rules
$check('race mask 0 is both', ItemSources::raceFaction(0), ItemSources::BOTH);
$check('all Alliance races', ItemSources::raceFaction(4294967373), ItemSources::ALLIANCE);
$check('all Horde races', ItemSources::raceFaction(8589934770), ItemSources::HORDE);
$check('tauren only', ItemSources::raceFaction(32), ItemSources::HORDE);
$check('human and gnome', ItemSources::raceFaction(65), ItemSources::ALLIANCE);

$av = new Availability([2 => 5, 3 => 5, 4 => 5]);
$quest = static fn (int $level, int $faction = 3, int $classes = 0): array => ['kind' => ItemSources::QUEST, 'level' => $level, 'faction' => $faction, 'classMask' => $classes, 'label' => 'Quest: x', 'raid' => false, 'specific' => true];
$drop = ['kind' => ItemSources::DROP, 'level' => 0, 'faction' => 3, 'classMask' => 0, 'label' => 'Drop: y', 'raid' => false, 'specific' => true];
$r = $av->compute(0, 30, 2, 0, [$quest(40)], false);
$check('quest level raises available-from', $r['availableFrom'], 40);
$r = $av->compute(30, 35, 2, 0, [$quest(40), $drop], false);
$check('easiest source wins', $r['availableFrom'], 30);
$r = $av->compute(10, 15, 2, 0, [$quest(10, ItemSources::ALLIANCE)], false);
$check('faction from quest', $r['faction'], ItemSources::ALLIANCE);
$r = $av->compute(10, 15, 2, 0, [$quest(10, 3, 128)], false);
$check('class quest limits class', $r['classMask'], 128);
$r = $av->compute(0, 60, 4, 0, [], false);
$check('no source: level estimated', [$r['availableFrom'], $r['estimated'], $r['known']], [55, true, false]);
// Zandalar bracers (Zul'Gurub, item level 61, no required level) must not show as available at level 0.
$r = $av->compute(0, 61, 4, 0, [$drop], false);
$check('no required level, drop only: level estimated', [$r['availableFrom'], $r['estimated'], $r['known']], [56, true, true]);
// Resurgence Rod: quest at 45, plus a vendor with no level; the quest is the real gate.
$r = $av->compute(0, 53, 3, 0, [$quest(45), $drop], false);
$check('no required level, quest and drop: quest level, not estimated', [$r['availableFrom'], $r['estimated']], [45, false]);
$check('details: every source, easiest first, with level and faction', $r['details'], ['Drop: y', 'Quest: x · level 45']);
$r = $av->compute(0, 53, 3, 0, [$quest(45, ItemSources::HORDE), ['label' => 'Drop: Ragnaros', 'raid' => true] + $drop], false);
$check('details: faction and raid notes', $r['details'], ['Drop: Ragnaros · raid', 'Quest: x · level 45 · Horde']);
$bare = ['label' => 'Drop'] + $drop;
$check('details: a bare "Drop" beside a named drop is left out', $av->compute(0, 53, 3, 0, [$quest(45), $drop, $bare], false)['details'], ['Drop: y', 'Quest: x · level 45']);
$check('details: nothing left to add after that', $av->compute(0, 53, 3, 0, [$drop, $bare], false)['details'], []);
$check('details: a bare "Drop" with no named one stays', $av->compute(0, 53, 3, 0, [$quest(45), $bare], false)['details'], ['Drop', 'Quest: x · level 45']);
$r = $av->compute(20, 25, 2, 0, [$drop], false);
$check('required level set, drop only: required level', [$r['availableFrom'], $r['estimated']], [20, false]);
$check('details: none for a single source', $r['details'], []);
$r = $av->compute(0, 23, 2, 0, [], true);
$check('random suffix with no source is a world drop', [$r['known'], ($r['kinds'] & ItemSources::WORLDDROP) !== 0], [true, true]);
// Green Tinted Goggles: item level 30, no required level, needs Engineering 150, which a level 10 can reach.
$craft = ['kind' => ItemSources::CRAFTED, 'label' => 'Crafted: Engineering'] + $drop;
$check('skill levels: none, Apprentice, Journeyman, Expert, Artisan',
    array_map(Availability::skillLevel(...), [0, 1, 75, 76, 150, 151, 225, 226, 300]), [0, 5, 5, 10, 10, 20, 20, 35, 35]);
$r = $av->compute(0, 30, 2, 0, [$craft], false, true, 150);
$check('needs a profession skill, no required level: the level the skill opens at', [$r['availableFrom'], $r['estimated']], [10, true]);
$r = $av->compute(0, 30, 2, 0, [$craft], false, true);
$check('the same item with no skill needed: the item-level estimate', [$r['availableFrom'], $r['estimated']], [25, true]);
$r = $av->compute(0, 50, 2, 0, [], false, false, 235);
$check('needs a profession skill, no source: the skill level too', [$r['availableFrom'], $r['estimated'], $r['known']], [35, true, false]);
$r = $av->compute(40, 45, 2, 0, [$craft], false, true, 150);
$check('needs a profession skill below its required level: the required level', [$r['availableFrom'], $r['estimated']], [40, false]);
$r = $av->compute(30, 45, 2, 0, [$craft], false, true, 300);
$check('needs a profession skill above its required level: the skill level', [$r['availableFrom'], $r['estimated']], [35, true]);
$r = $av->compute(0, 30, 2, 0, [$quest(40)], false, false, 150);
$check('needs a profession skill, from a higher quest: the quest level', [$r['availableFrom'], $r['estimated']], [40, false]);
$r = $av->compute(0, 30, 2, 0, [$quest(8)], false, false, 150);
$check('needs a profession skill, from a lower quest: the skill level', [$r['availableFrom'], $r['estimated']], [10, true]);
$check('measured gaps', Availability::measureGaps([
    ['itemLevel' => 30, 'reqLevel' => 25, 'quality' => 2, 'known' => true],
    ['itemLevel' => 40, 'reqLevel' => 34, 'quality' => 2, 'known' => true],
    ['itemLevel' => 50, 'reqLevel' => 46, 'quality' => 2, 'known' => true],
    ['itemLevel' => 60, 'reqLevel' => 0, 'quality' => 2, 'known' => true],
]), [2 => 5]);
$check('bind on pickup quest reward: the quest level holds it back', $av->compute(15, 20, 2, 0, [$quest(30)], false)['availableFrom'], 30);
$r = $av->compute(15, 20, 2, 0, [$quest(30), $drop], false, true);
$check('bind on equip quest reward: another character can do the quest', [$r['availableFrom'], $r['estimated']], [15, false]);
$check('bind on equip quest reward: the tooltip says so', $r['details'], ['Drop: y', 'Quest: x · level 30 · binds on equip, so another character can do it']);
$check('bind on equip, quest no higher than the item: nothing to say', $av->compute(30, 35, 2, 0, [$quest(30), $drop], false, true)['details'], ['Drop: y', 'Quest: x · level 30']);
$naxx = ['label' => 'Drop: Naxxramas', 'raid' => true, 'raids' => ItemRecord::F_RAID_NAXX, 'outside' => false] + $drop;
$mc = ['label' => 'Drop: Molten Core', 'raid' => true, 'raids' => ItemRecord::F_RAID_MC, 'outside' => false] + $drop;
$vendor = ['kind' => ItemSources::VENDOR, 'label' => 'Vendor: z'] + $drop;
$check('raids: a raid drop alone', $av->compute(60, 88, 4, 0, [$naxx], false)['raids'], ItemRecord::F_RAID_NAXX);
$check('raids: two raids', $av->compute(60, 66, 4, 0, [$naxx, $mc], false)['raids'], ItemRecord::F_RAID_NAXX | ItemRecord::F_RAID_MC);
$check('raids: a quest for a raid drop stays in the raid', $av->compute(60, 88, 4, 0, [$naxx, $quest(60)], false)['raids'], ItemRecord::F_RAID_NAXX);
$check('raids: none when a vendor sells it too', $av->compute(60, 88, 4, 0, [$naxx, $vendor], false)['raids'], 0);
$check('raids: none when it also drops outside', $av->compute(60, 66, 4, 0, [['outside' => true] + $mc], false)['raids'], 0);
$check('raids: none from a quest alone', $av->compute(60, 66, 4, 0, [$quest(60)], false)['raids'], 0);
$check('raids: a drop from nowhere known does not count against it', $av->compute(60, 88, 4, 0, [$naxx, ['outside' => false] + $drop], false)['raids'], ItemRecord::F_RAID_NAXX);

// ---------------------------------------------------------------- CMaNGOS's loot tables
$check('cmangos: rows of an INSERT', CmangosImport::tuples("VALUES (1,'a, (b)',-2.5),(3,'it''s \\'so\\'',NULL);"), [['1', 'a, (b)', '-2.5'], ['3', "it's 'so'", 'NULL']]);
$dump = static function (array $tables): array {
    $columns = [
        'creature_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef', 'gameobject_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef',
        'item_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef', 'fishing_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef',
        'pickpocketing_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef', 'reference_loot_template' => 'entry item ChanceOrQuestChance mincountOrRef',
        'reference_loot_template_names' => 'entry name', 'creature_template' => 'Entry Name LootId PickpocketLootId', 'gameobject_template' => 'entry type name data1',
        'npc_vendor' => 'entry item', 'item_template' => 'entry class InventoryType startquest', 'quest_template' => 'entry SrcItemId ReqItemId1 RewChoiceItemId1 RewItemId1',
    ];
    $lines = [];
    foreach ($columns as $table => $names) {
        $lines[] = "CREATE TABLE `$table` (\n";
        foreach (explode(' ', $names) as $name) {
            $lines[] = "  `$name` int(10) NOT NULL,\n";
        }
        $lines[] = ") ENGINE=MyISAM;\n";
        if (isset($tables[$table])) {
            $lines[] = "INSERT INTO `$table` VALUES\n";
            $lines[] = $tables[$table] . ";\n";
        }
    }
    return $lines;
};
$loot = [
    'item_template' => '(1,4,1,0),(2,4,1,0),(3,4,1,0),(4,4,1,0),(5,2,13,0),(6,4,1,0),(7,4,1,0),(8,4,1,0),(9,15,23,0),(10,4,1,0),(90,15,0,0),(91,1,18,0),(92,12,0,0),(93,12,0,300)',
    // Creature 100 has loot list 500, and so does 101; 102 has 501; 103 has none.
    'creature_template' => "(100,'One',500,0),(101,'Two',500,0),(102,'Three',501,600),(103,'Four',0,0)",
    'creature_loot_template' => '(500,1,10,1),(500,70,0.5,-70),(501,71,0.5,-71),(0,8,1,1),(500,90,10,1),(500,91,10,1),(501,92,10,1),(501,93,10,1)',
    'reference_loot_template' => '(70,2,0,1),(71,3,0,1),(71,72,0,-72),(72,4,0,1)',
    'reference_loot_template_names' => "(70,'NPC LOOT (Blue World Drop) - (Item Levels: 1-2)'),(71,'Deadmines (Boss Loot)')",
    'gameobject_template' => "(200,3,'Chest',502),(201,5,'Sign',502)",
    'gameobject_loot_template' => '(502,5,10,1),(502,70,1,-70)',
    'pickpocketing_loot_template' => '(600,5,1,1)',
    'fishing_loot_template' => '(40,9,1,1)',
    'npc_vendor' => '(103,6)',
    // Quest 300 rewards 7 and hands over 8; quest 301 hands over 10 and takes it back; quest 302 asks for 92.
    'quest_template' => '(300,8,0,7,0),(301,10,10,0,0),(302,0,92,0,0)',
];
$items = (new CmangosImport())->run($dump($loot));
$check('cmangos: a creature\'s own list, and every creature that uses it', $items[1], ['npc' => [100, 101]]);
$check('cmangos: a world drop names no creature, but keeps its chest', $items[2], ['world' => [0], 'object' => [200]]);
$check('cmangos: a boss\'s list', $items[3], ['npc' => [102]]);
$check('cmangos: a list inside a list', $items[4], ['npc' => [102]]);
$check('cmangos: a chest and a pocket; a sign holds nothing', $items[5], ['object' => [200], 'pickpocket' => [102]]);
$check('cmangos: a vendor', $items[6], ['vendor' => [103]]);
$check('cmangos: a quest reward, and an item the quest leaves with you (and no loot for creatures without a list)', [$items[7], $items[8]], [['quest' => [300]], ['quest' => [300]]]);
$check('cmangos: a fish held in the off hand', $items[9], ['fishing' => [40]]);
$check('cmangos: what a quest asks for, and what starts one', [$items[92], $items[93]], [['npc' => [102]], ['npc' => [102]]]);
$check('cmangos: no item a quest takes back, nothing that is not worn, no bags', array_intersect([10, 90, 91], array_keys($items)), []);
$failed = static function (callable $f): string {
    try {
        $f();
        return '';
    } catch (BuildError $e) {
        return $e->getMessage();
    }
};
$check('cmangos: a row that does not fit its columns stops the import',
    str_contains($failed(fn () => (new CmangosImport())->run($dump(['npc_vendor' => '(103,6,1)'] + $loot))), 'npc_vendor'), true);
$check('cmangos: another dump stops the import', str_contains($failed(fn () => (new CmangosImport())->run(["CREATE TABLE `x` (\n", ")\n"])), 'creature_loot_template'), true);
$path = sys_get_temp_dir() . '/itemplanner-cmangos-' . getmypid() . '.csv';
Cmangos::write($path, $items, 'z1');
$read = Cmangos::load($path);
$check('cmangos: written and read back', [$read?->version, $read?->count(), $read?->ids(1, 'npc'), $read?->has(2, 'world'), $read?->has(1, 'world'), $read?->ids(99, 'npc')],
    ['z1', count($items), [100, 101], true, false, []]);
file_put_contents("$path.more", "# by hand\nitem,kind,ids\n1,npc,5\n1,vendor,7\n99,npc,8\n");
$read = Cmangos::load($path, "$path.more");
$check('cmangos: the hand-kept list fills gaps, and does not replace', [$read?->version, $read?->ids(1, 'npc'), $read?->ids(1, 'vendor'), $read?->ids(99, 'npc')], ['z1', [100, 101], [7], [8]]);
unlink("$path.more");
file_put_contents($path, "item,kind,ids\n1,wrong,2\n");
$check('cmangos: an unknown kind stops the build', str_contains($failed(fn () => Cmangos::load($path)), 'line 2'), true);
unlink($path);
$check('cmangos: no file', Cmangos::load($path), null);

// ---------------------------------------------------------------- real source data (when installed)
$addons = 'C:/World of Warcraft/_forever_/Interface/AddOns';
if (is_file("$addons/QuestieDB/QuestieDB_Forever.toc")) {
    $questie = QuestieDb::load($addons);
    $recipes = Recipes::load($g);
    $sources = new ItemSources($questie, Cmangos::load("$root/Cmangos/sources.csv", "$root/Cmangos/more.csv"), $recipes);
    $avail = new Availability([2 => 5, 3 => 5, 4 => 5]);
    $run = static function (int $id, int $req, int $ilvl, int $quality) use ($sources, $avail, $s): array {
        return $avail->compute($req, $ilvl, $quality, 0, $sources->sources($id), $s->isRandomSuffix($id));
    };
    $check('Thunderbrew\'s Boot Flask available from 40', $run(744, 0, 45, 2)['availableFrom'], 40);
    $check('Bracers of the People\'s Militia available from 8', $run(710, 0, 10, 2)['availableFrom'], 8);
    $check('Thunderfury available from 60', $run(19019, 60, 80, 5)['availableFrom'], 60);
    $r = $run(270227, 13, 18, 3);
    $check('Ephemeral Choker: drop, 13, both factions', [$r['availableFrom'], $r['faction'], ($r['kinds'] & ItemSources::DROP) !== 0], [13, ItemSources::BOTH, true]);
    $r = $run(10251, 58, 63, 2);
    $check('Master\'s Gloves: world drop, both factions', [($r['kinds'] & ItemSources::WORLDDROP) !== 0, $r['faction']], [true, ItemSources::BOTH]);
    $r = $run(12640, 56, 61, 4);
    $check('Lionheart Helm: crafted, known', [($r['kinds'] & ItemSources::CRAFTED) !== 0, $r['known']], [true, true]);
    $check('Lionheart Helm: the game\'s recipe is the one source', array_column($sources->sources(12640), 'label'), ['Crafted: Blacksmithing']);
    $r = $run(250482, 0, 20, 3);
    $check('Glowing Copper Boots: Forever\'s own recipe, crafted and known', [($r['kinds'] & ItemSources::CRAFTED) !== 0, $r['known'], $r['label']],
        [true, true, 'Crafted: Blacksmithing']);
    $check('Glowing Copper Boots: the recipe was its only source', $sources->fromRecipes[250482] ?? null, true);
    $r = $run(210781, 0, 30, 3);
    $check('Phoenix Bindings: a Season of Discovery recipe alone is not a source', [$r['known'], isset($recipes->seasonOnly[210781])], [false, true]);
    $check('Greater Mystic Wand: a classic recipe that makes the new ID counts', $recipes->professions(217287), ['Enchanting']);
    $r = $run(16908, 60, 66, 4);
    $check('Bloodfang Hood: raid drop', [($r['kinds'] & ItemSources::DROP) !== 0, $r['raid']], [true, true]);
    $check('Bloodfang Hood: Onyxia only (tier 2 helms drop there)', $r['raids'], ItemRecord::F_RAID_ONYXIA);
    $check('Dreadnaught Breastplate: Naxxramas only (token drop, then a quest)', $run(22416, 60, 88, 4)['raids'], ItemRecord::F_RAID_NAXX);
    $check('Onyxia Blood Talisman: Onyxia only (the head quest)', $run(18406, 60, 74, 4)['raids'], ItemRecord::F_RAID_ONYXIA);
    $check('Blazefury Medallion: world bosses only', $run(17111, 60, 71, 4)['raids'], ItemRecord::F_RAID_WORLD);
    $check('The Lion Horn of Stormwind: drops outside the raids too, so no raid', $run(14557, 60, 63, 4)['raids'], 0);
    $check('Glyph of Deflection: Naxxramas, though QuestieDB has no zone for Sapphiron', $run(23040, 60, 86, 4)['raids'], ItemRecord::F_RAID_NAXX);
    $r = $run(226849, 0, 60, 4);
    $check('Darkmantle Helm: unknown, level estimated', [$r['known'], $r['estimated'], $r['availableFrom']], [false, true, 55]);
    $check('quest 7787 level', $sources->questLevel(7787, []), 60);
    $r = $run(20429, 18, 23, 3);
    $check('Legionnaire\'s Band: Horde vendor only, not both', $r['faction'], ItemSources::HORDE);
    $check('Legionnaire\'s Band: vendor named with the zone', str_starts_with($r['label'], 'Vendor: Kelm Hargunth (') && str_ends_with($r['label'], ')'), true);
    $check('Protector\'s Band: Alliance vendor only', $run(20439, 18, 23, 3)['faction'], ItemSources::ALLIANCE);
    $r = $run(17743, 0, 53, 3);
    $check('Resurgence Rod: quest at 45, not sold by Keeper Marandis (not a vendor)',
        [($r['kinds'] & ItemSources::VENDOR) !== 0, $r['availableFrom'], str_starts_with($r['label'], 'Quest: Corruption of Earth and Seed')],
        [false, 45, true]);
    $labels = static fn (int $id): array => array_column($sources->sources($id), 'label');
    $check('Edgemaster\'s Handguards: a world drop, from CMaNGOS', $run(14551, 44, 49, 4)['label'], 'World drop');
    $check('Support Girdle: a rare\'s drop, named and placed by QuestieDB', $labels(1215), ['Drop: Boss Galgosh (Loch Modan)']);
    $check('15 Pound Salmon: fishing', $labels(13901), ['Fishing']);
    $check('Bloodsail Shirt: a container, when nothing else gives it', $labels(22742), ["Contained in Buccaneer's Uniform"]);
    $check('Magnificent Cloak: a world drop, not the grab bag that also holds it', $labels(15671), ['World drop']);
    $check('Runic Breastplate: crafted only', $labels(12613), ['Crafted: Blacksmithing']);
    $check('Totemic Leather Helm: the pattern teaches it', $recipes->patterns(252456), [252817]);
    $check('Totemic Leather Helm: crafted only; the bosses QuestieDB lists drop its pattern', [$labels(252456), count($sources->patternDrops[252456] ?? [])],
        [['Crafted: Leatherworking'], 14]);
    $check('Copper Chain Vest: a drop its pattern does not share stays', [in_array(ItemSources::DROP, array_column($sources->sources(3471), 'kind'), true), isset($sources->patternDrops[3471])],
        [true, false]);
    $check('Brilliant Gold Ring: only a parcel for a quest, so no source', $labels(9362), []);
    $check('a world drop with random suffixes is counted once', $run(15680, 56, 61, 2)['label'], 'World drop');
    $check('Striker\'s Hauberk: a quest Questie hides, for a token from the temple', [$labels(21366), $run(21370, 60, 81, 4)['label'], $run(21370, 60, 81, 4)['raids']],
        [["Quest: Striker's Diadem (Temple of Ahn'Qiraj)"], "Quest: Striker's Hauberk (Temple of Ahn'Qiraj)", ItemRecord::F_RAID_AQ40]);
    $check('Cape of Eternal Justice: the ruins, though its idols drop in both', [$run(21397, 60, 67, 4)['raids'], $run(21397, 60, 67, 4)['faction']], [ItemRecord::F_RAID_AQ20, ItemSources::BOTH]);
    $check('Zandalar Vindicator\'s Breastplate: Zul\'Gurub, at the quest\'s level', [$run(19822, 0, 65, 4)['raids'], $run(19822, 0, 65, 4)['availableFrom']], [ItemRecord::F_RAID_ZG, 60]);
    $check('Rage of Mugamba: wants only the raid\'s reputation', $run(19577, 0, 65, 4)['raids'], ItemRecord::F_RAID_ZG);
    $check('Thunderfury: Molten Core', $run(19019, 60, 80, 5)['raids'], ItemRecord::F_RAID_MC);
    $check('Atiesh: the last of the raids it needs', $run(22589, 60, 90, 5)['raids'], ItemRecord::F_RAID_NAXX);
    $check('Bracers of the People\'s Militia: no raid', $run(710, 0, 10, 2)['raids'], 0);
    $check('a quest removed from Forever gives nothing', [isset($questie->removedQuests[8905]), isset($questie->hiddenQuests[8905])], [true, false]);
    $check('Verigan\'s Fist: a paladin quest from an Alliance giver stays with the Alliance', $run(6953, 0, 25, 3)['faction'], ItemSources::ALLIANCE);
    $check('places: a summoned boss, a chest in a dungeon, and mobs that also stand outside', [$labels(10777), $labels(18495), str_contains($labels(9397)[0], '(Uldaman) and 18 more')],
        [["Drop: Tuten'kash (Razorfen Downs)"], ['Chest: Gordok Tribute (Dire Maul)'], true]);
    $check('Pauldrons of the Unrelenting: from the hand-kept list', $labels(21639), ["Drop: Fankriss the Unyielding (Temple of Ahn'Qiraj)"]);
    $noClassic = new ItemSources($questie, null, $recipes);
    $check('without CMaNGOS the build still runs', [$noClassic->sources(14551), count($noClassic->sources(710)) > 0], [[], true]);

    // ------------------------------------------------------------ end to end on a sample harvest
    $harvest = Harvest::load(__DIR__ . '/fixtures/ItemPlannerHarvest.lua');
    $check('harvest: primary character', $harvest->primary, 'Testchar-WARRIOR');
    $check('harvest: build', $harvest->build(), '1.60.1.71309');

    $formula = (new FormulaCheck($g, $s, $harvest))->run();
    $check('formula check: counts (Runed Ring of Healing passes folded)', [$formula['checked'], $formula['passed'], count($formula['failures'])], [4, 3, 1]);
    $check('formula check: names the wrong variant', str_contains($formula['failures'][0] ?? '', '15331'), true);

    $db = new DatabaseBuild($g, $s, $harvest, $sources);
    $db->run();
    $check('build: rows', array_keys($db->rows), [862, 866, 12640, 15331, 21269]);
    $check('build: dropped monster weapon', $db->dropped, ['monster weapon' => 1]);
    $check('build: non-gear counted', $db->counts['not gear'] ?? 0, 1);
    $check('build: a shield\'s own block counts as block value, with the block value on top; the own part is kept beside it',
        [$db->rows[21269]['stats'], $db->counts['shields with their own block'] ?? 0],
        [['armor' => 2964, 'block' => 15, 'blockvalue' => 70, 'def' => 8, 'shieldblock' => 55, 'sta' => 20], 1]);
    $helm = $db->rows[12640];
    $check('build: helm stats merge tooltip attack power, fire resistance once', $helm['stats'],
        ['ap' => 20, 'armor' => 565, 'crit' => 28, 'hit' => 20, 'res_fire' => 10, 'str' => 18]);
    $check('build: helm flags', [
        (bool) ($helm['flags'] & ItemRecord::F_BOE), (bool) ($helm['flags'] & ItemRecord::F_UNSCORED),
        (bool) ($helm['flags'] & ItemRecord::F_KNOWN), (bool) ($helm['flags'] & ItemRecord::F_RANDOM_SUFFIX),
    ], [true, true, true, false]);
    $check('build: helm level and label', [$helm['availableFrom'], $helm['label']], [56, 'Crafted: Blacksmithing']);
    $wrist = $db->rows[15331];
    $check('build: wristbands are random-suffix with a pool', [(bool) ($wrist['flags'] & ItemRecord::F_RANDOM_SUFFIX), $wrist['pool'] > 0], [true, true]);
    $check('build: staff weapon stats from tooltip', [$db->rows[866]['stats']['speed'] ?? null, $db->rows[866]['stats']['dmgmax'] ?? null, $db->rows[866]['stats']['dps'] ?? null], [3.2, 119, 31.25]);
    // The 2.0% crit line is covered by the crit rating the game reported, so only the other line is unparsed.
    $check('build: unparsed effect counted', $db->unparsed, ['Equip: Your attacks have a chance to make you feel brave.' => 1]);

    $out = sys_get_temp_dir() . '/itemplanner-test-' . getmypid();
    $files = (new DataWriter($out))->write($g, $s, $db, ['build' => $g->build, 'itemCount' => count($db->rows)], $enchants);
    $check('build: every source of the Runed Ring, for the tooltip', count($db->details[862] ?? []) >= 2, true);
    $check('build: no source list for a single-source item', isset($db->details[12640]), false);
    $check('writer: files', array_keys($files), ['Meta.lua', 'Suffixes.lua', 'Sources.lua', 'Enchants.lua', 'Items_head.lua', 'Items_wrist.lua', 'Items_finger.lua', 'Items_shield.lua', 'Items_twohand.lua', 'ItemPlanner_Data.toc']);
    $check('writer: sources table', str_contains((string) file_get_contents("$out/Data/Sources.lua"), 'S[862]={"'), true);
    $check('writer: sources in the toc', str_contains((string) file_get_contents("$out/ItemPlanner_Data.toc"), "Data\\Sources.lua"), true);
    $toc = (string) file_get_contents("$out/ItemPlanner_Data.toc");
    $check('writer: toc is load on demand for 16001', [str_contains($toc, '## LoadOnDemand: 1'), str_contains($toc, '## Interface: 16001'), str_contains($toc, '## X-License: GPL-3.0-only')], [true, true, true]);
    $metaVars = LuaReader::assignments((string) file_get_contents("$out/Data/Meta.lua"), 'Meta.lua');
    $check('writer: meta fields', $metaVars['ItemPlannerData']['fields'][1] ?? null, 'name');
    $check('writer: item line', str_contains((string) file_get_contents("$out/Data/Items_wrist.lua"), 'I[15331]={"Wrangler\'s Wristbands",2,23,18,'), true);
    $check('writer: an enchant line', str_contains((string) file_get_contents("$out/Data/Enchants.lua"), 'E[1885]={"Strength +9",{str=9},0,{{"Enchant Bracer - Superior Strength",4,512,30,0,333,0,0}},0}'), true);
    $check('writer: enchants in the toc', str_contains($toc, "Data\\Enchants.lua"), true);
    $suffixLua = (string) file_get_contents("$out/Data/Suffixes.lua");
    $check('writer: budgets for item level 23', str_contains($suffixLua, 'R[23]={{'), true);
    $check('writer: Monkey bonus', preg_match('/B\[12721\]=\{"of the Monkey",\{agi=\d+,sta=\d+\},0\}/', $suffixLua), 1);

    // The last build, read back, against the same rows and against changed ones.
    $previous = BuildComparison::readPrevious("$out/Data");
    $check('last build: read back', [$previous['build'] ?? null, count($previous['rows'] ?? []), $previous['rows'][15331]['name'] ?? null, $previous['rows'][15331]['stats'] ?? null],
        [$g->build, count($db->rows), 'Wrangler\'s Wristbands', $db->rows[15331]['stats']]);
    $check('last build: nothing changed', array_map('trim', BuildComparison::lines($previous, $db->rows, $g->build)),
        ['Changes since the last build:', 'added                                 0', 'removed                               0',
            'now with a known source               0', 'no longer with a known source         0', 'available from another level          0',
            'other stats                           0', 'another faction                       0', 'other classes                         0',
            'another source label                  0']);
    $changed = $db->rows;
    $first = array_key_first($changed);
    unset($changed[$first]);
    $changed[15331]['availableFrom'] += 2;
    $changed[15331]['stats']['agi'] = ($changed[15331]['stats']['agi'] ?? 0) + 1;
    $changed[15331]['classMask'] = 8;
    $changed[999999] = ['name' => 'New Thing'] + $db->rows[15331];
    $lines = array_map('trim', BuildComparison::lines($previous, $changed, '9.9.9'));
    $check('last build: from another game build', $lines[0], "Changes since the last build (game build {$g->build}):");
    $check('last build: added, removed, level, stats and classes', [
        in_array('999999 New Thing', $lines, true),
        in_array("$first {$db->rows[$first]['name']}", $lines, true),
        in_array(sprintf('15331 Wrangler\'s Wristbands (%d to %d)', $db->rows[15331]['availableFrom'], $db->rows[15331]['availableFrom'] + 2), $lines, true),
        in_array('other stats                           1', $lines, true),
        in_array('other classes                         1', $lines, true),
    ], [true, true, true, true, true]);
    $check('last build: none in an empty folder', BuildComparison::readPrevious("$out/nowhere"), null);
    array_map('unlink', glob("$out/Data/*") ?: []);
    rmdir("$out/Data");
    unlink("$out/ItemPlanner_Data.toc");
    rmdir($out);
} else {
    echo "(QuestieDB not installed: source tests skipped)\n";
}

echo sprintf("%d passed, %d failed\n", $passes, $failures);
return $failures === 0 ? 0 : 1;
