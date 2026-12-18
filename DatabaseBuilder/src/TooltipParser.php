<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/**
 * Turns harvested tooltip lines into data. Phrasing follows the Classic client; lines that match
 * nothing are kept as "unscored effects" so the build report shows what still needs a pattern.
 */
final class TooltipParser
{
    public const CLASS_BITS = [
        'Warrior' => 1, 'Paladin' => 2, 'Hunter' => 4, 'Rogue' => 8, 'Priest' => 16,
        'Shaman' => 64, 'Mage' => 128, 'Warlock' => 256, 'Druid' => 1024,
    ];

    private const PROFESSIONS = 'Alchemy|Blacksmithing|Enchanting|Engineering|Herbalism|Leatherworking|Mining|Skinning|Tailoring|First Aid|Cooking|Fishing|Jewelcrafting|Inscription|Gnomish Engineering|Goblin Engineering|Armorsmith|Weaponsmith|Dragonscale Leatherworking|Elemental Leatherworking|Tribal Leatherworking';

    private const PVP_RANKS = 'Private|Corporal|Sergeant|Master Sergeant|Sergeant Major|Knight|Knight-Lieutenant|Knight-Captain|Knight-Champion|Lieutenant Commander|Commander|Marshal|Field Marshal|Grand Marshal|Scout|Grunt|Senior Sergeant|First Sergeant|Stone Guard|Blood Guard|Legionnaire|Centurion|Champion|Lieutenant General|General|Warlord|High Warlord';

    /** Equip lines that carry two stats => canonical stats, in capture order. */
    private const MULTI_PATTERNS = [
        '/^Equip: Increases healing done by up to (\d+) and damage done by up to (\d+) for all magical spells and effects\.?$/i' => ['heal', 'spelldmg'],
    ];

    /** "Equip: Increased Axes +1." and "Equip: Decreased Cooking -1.": skill name => canonical stat. */
    public const SKILLS = [
        'Axes' => 'skill_axe', 'Bows' => 'skill_bow', 'Daggers' => 'skill_dagger', 'Fist Weapons' => 'skill_fist',
        'Maces' => 'skill_mace', 'Polearms' => 'skill_polearm', 'Swords' => 'skill_sword', 'Two-Handed Axes' => 'skill_2h_axe',
        'Two-Handed Maces' => 'skill_2h_mace', 'Two-Handed Swords' => 'skill_2h_sword', 'Cooking' => 'skill_cooking',
        'Fishing' => 'skill_fishing', 'Herbalism' => 'skill_herbalism', 'Mining' => 'skill_mining', 'Skinning' => 'skill_skinning',
    ];

    /** Creature types in "+N Attack Power against X" and "damage done to X by magical spells": name => suffix. */
    public const CREATURES = [
        'Beasts' => 'beast', 'Demons' => 'demon', 'Dragonkin' => 'dragonkin', 'Elementals' => 'elemental',
        'Giants' => 'giant', 'Humanoids' => 'humanoid', 'Mechanical units' => 'mechanical', 'Undead' => 'undead',
    ];

    /**
     * Equip-line patterns => canonical stat. The value is the last captured number. Percent stats (see
     * Stats::UNSCORED) go to the "percent" list instead, because the game may already report them as a rating.
     * Skill lines and creature-type lines are matched through SKILLS and CREATURES instead.
     */
    private const EQUIP_PATTERNS = [
        '/^Equip: Increases (?:your )?attack power by (\d+)\.?$/i' => 'ap',
        '/^Equip: \+(\d+) Attack Power\.?$/i' => 'ap',
        '/^Equip: \+(\d+) ranged Attack Power\.?$/i' => 'rap',
        '/^Equip: Increases (?:your )?ranged attack power by (\d+)\.?$/i' => 'rap',
        '/^Equip: \+(\d+) Attack Power in Cat, Bear, and Dire Bear forms only\.?$/i' => 'feral_ap',
        '/^Equip: \+(\d+) Weapon Damage\.?$/i' => 'weapondmg',
        '/^Equip: Increases damage and healing done by magical spells and effects by up to (\d+)\.?$/i' => 'sp',
        '/^Equip: Increases (?:your )?spell power by (\d+)\.?$/i' => 'sp',
        '/^Equip: Increases healing done by (?:magical )?spells and effects by up to (\d+)\.?$/i' => 'heal',
        '/^Equip: Increases damage done by magical spells and effects by up to (\d+)\.?$/i' => 'spelldmg',
        '/^Equip: Your spells pierce (\d+) Magical Resistance\.?$/i' => 'spellpen',
        '/^Equip: Increases damage done by Holy spells and effects by up to (\d+)\.?$/i' => 'sd_holy',
        '/^Equip: Increases damage done by Fire spells and effects by up to (\d+)\.?$/i' => 'sd_fire',
        '/^Equip: Increases damage done by Nature spells and effects by up to (\d+)\.?$/i' => 'sd_nature',
        '/^Equip: Increases damage done by Frost spells and effects by up to (\d+)\.?$/i' => 'sd_frost',
        '/^Equip: Increases damage done by Shadow spells and effects by up to (\d+)\.?$/i' => 'sd_shadow',
        '/^Equip: Increases damage done by Arcane spells and effects by up to (\d+)\.?$/i' => 'sd_arcane',
        '/^Equip: Restores (\d+) mana (?:per|every) 5 sec\.?$/i' => 'mp5',
        '/^Equip: Restores (\d+) health (?:per|every) 5 sec\.?$/i' => 'hp5',
        '/^Equip: Increased Defense \+(\d+)\.?$/i' => 'def',
        '/^Equip: Increases (?:your )?defense rating by (\d+)\.?$/i' => 'def',
        '/^Equip: Increases (?:your )?dodge rating by (\d+)\.?$/i' => 'dodge',
        '/^Equip: Increases (?:your )?parry rating by (\d+)\.?$/i' => 'parry',
        '/^Equip: Increases (?:your )?(?:shield )?block rating by (\d+)\.?$/i' => 'block',
        '/^Equip: Increases the block value of your shield by (\d+)\.?$/i' => 'blockvalue',
        '/^Equip: (?:Increases|Improves) (?:your )?critical strike rating by (\d+)\.?$/i' => 'crit',
        '/^Equip: (?:Increases|Improves) (?:your )?hit rating by (\d+)\.?$/i' => 'hit',
        '/^Equip: Improves your chance to hit with spells by (\d+(?:[.,]\d+)?)%\.?$/i' => 'spellhit_pct',
        '/^Equip: Improves your chance to hit by (\d+(?:[.,]\d+)?)%\.?$/i' => 'hit_pct',
        '/^Equip: Improves your chance to hit with ranged weapons by (\d+(?:[.,]\d+)?)%\.?$/i' => 'hit_pct',
        '/^Equip: Improves your chance to get a critical strike with spells by (\d+(?:[.,]\d+)?)%\.?$/i' => 'spellcrit_pct',
        '/^Equip: Improves your chance to get a critical strike with melee and ranged attacks by (\d+(?:[.,]\d+)?)%\.?$/i' => 'crit_pct',
        '/^Equip: Improves your chance to get a critical strike by (\d+(?:[.,]\d+)?)%\.?$/i' => 'crit_pct',
        '/^Equip: Increases your chance to dodge an attack by (\d+(?:[.,]\d+)?)%\.?$/i' => 'dodge_pct',
        '/^Equip: Increases your chance to parry an attack by (\d+(?:[.,]\d+)?)%\.?$/i' => 'parry_pct',
        '/^Equip: Increases your chance to block attacks with a shield by (\d+(?:[.,]\d+)?)%\.?$/i' => 'block_pct',
        '/^Equip: Reduces chance to be Dodged or Parried by (\d+(?:[.,]\d+)?)%\.?$/i' => 'expertise_pct',
        '/^Equip: Increases your attack speed and casting speed by (\d+(?:[.,]\d+)?)%\.?$/i' => 'haste_pct',
    ];

    /** Effect lines with nothing to score and nothing to flag. */
    private const NOT_EFFECTS = [
        '/^Use: Add this appearance to your Account collection\.?$/i',
    ];

    /** Plain stat lines, used only when GetItemStats did not report the stat. */
    private const PLAIN_PATTERNS = [
        '/^\+(\d+) Strength$/' => 'str', '/^\+(\d+) Agility$/' => 'agi', '/^\+(\d+) Stamina$/' => 'sta',
        '/^\+(\d+) Intellect$/' => 'int', '/^\+(\d+) Spirit$/' => 'spi', '/^(\d+) Armor$/' => 'armor',
        '/^\+(\d+) Fire Resistance$/' => 'res_fire', '/^\+(\d+) Nature Resistance$/' => 'res_nature',
        '/^\+(\d+) Frost Resistance$/' => 'res_frost', '/^\+(\d+) Shadow Resistance$/' => 'res_shadow',
        '/^\+(\d+) Arcane Resistance$/' => 'res_arcane', '/^\+(\d+) Holy Resistance$/' => 'res_holy',
        '/^\+(\d+) (?:to )?All Resistances$/' => 'res_all',
    ];

    /**
     * @param list<array{l:string, r:string}> $lines
     * @return array{unique:bool, uniqueEquipped:bool, bind:?string, classMask:int, reqLevel:?int,
     *   requirements:list<array{kind:string, text:string}>, weapon:array<string, float|int>,
     *   effectStats:array<string, int|float>, plainStats:array<string, int>,
     *   percent:list<array{stat:string, value:float, line:string}>, unscored:list<string>, setName:?string,
     *   shieldBlock:int}
     */
    public static function parse(array $lines): array
    {
        $out = [
            'unique' => false, 'uniqueEquipped' => false, 'bind' => null, 'classMask' => 0, 'reqLevel' => null,
            'requirements' => [], 'weapon' => [], 'effectStats' => [], 'plainStats' => [], 'percent' => [],
            'unscored' => [], 'setName' => null, 'shieldBlock' => 0,
        ];
        $inSetBlock = false;
        foreach ($lines as $index => $line) {
            $l = $line['l'];
            $r = $line['r'];
            if ($index === 0 || $l === '') {
                continue;
            }
            if (preg_match('/^(.+) \((\d+)\/(\d+)\)$/', $l, $m) === 1) {
                $out['setName'] = $m[1];
                $inSetBlock = true;
                continue;
            }
            if (preg_match('/^\(\d+\) Set: /', $l) === 1) {
                continue;
            }
            if ($inSetBlock && !str_contains($l, ':')) {
                continue; // set piece names listed under the set header
            }
            if (preg_match('/^Unique-Equipped/i', $l) === 1) {
                $out['uniqueEquipped'] = true;
                continue;
            }
            if (preg_match('/^Unique(?: \(\d+\))?$/', $l) === 1) {
                $out['unique'] = true;
                continue;
            }
            $bind = match ($l) {
                'Binds when picked up' => 'pickup',
                'Binds when equipped' => 'equip',
                'Binds when used' => 'use',
                'Quest Item' => 'quest',
                default => null,
            };
            if ($bind !== null) {
                $out['bind'] = $bind;
                continue;
            }
            if (preg_match('/^Classes: (.+)$/', $l, $m) === 1) {
                foreach (preg_split('/,\s*/', $m[1]) ?: [] as $name) {
                    $out['classMask'] |= self::CLASS_BITS[trim($name)] ?? 0;
                }
                continue;
            }
            if (preg_match('/^Requires Level (\d+)$/', $l, $m) === 1) {
                $out['reqLevel'] = (int) $m[1];
                continue;
            }
            if (preg_match('/^Requires (.+)$/', $l, $m) === 1) {
                $out['requirements'][] = ['kind' => self::requirementKind($m[1]), 'text' => $m[1]];
                continue;
            }
            if (preg_match('/^(\d+) - (\d+)(?: \w+)? Damage$/', $l, $m) === 1 && !isset($out['weapon']['dmgmin'])) {
                $out['weapon']['dmgmin'] = (int) $m[1];
                $out['weapon']['dmgmax'] = (int) $m[2];
                if (preg_match('/^Speed (\d+(?:[.,]\d+)?)$/', $r, $s) === 1) {
                    $out['weapon']['speed'] = (float) str_replace(',', '.', $s[1]);
                }
                continue;
            }
            if (preg_match('/^\((\d+(?:[.,]\d+)?) damage per second\)$/', $l, $m) === 1) {
                $out['weapon']['dps'] = (float) str_replace(',', '.', $m[1]);
                continue;
            }
            // A shield's own block, under its armor: "40 Block". The game's stat list (C_Item.GetItemStats)
            // leaves it out, so the tooltip is the only place it can be read.
            if (preg_match('/^([\d,]+) Block$/', $l, $m) === 1) {
                $out['shieldBlock'] += (int) str_replace(',', '', $m[1]);
                continue;
            }
            foreach (self::PLAIN_PATTERNS as $re => $stat) {
                if (preg_match($re, $l, $m) === 1) {
                    $out['plainStats'][$stat] = ($out['plainStats'][$stat] ?? 0) + (int) $m[1];
                    continue 2;
                }
            }
            if (preg_match('/^(Equip|Use|Chance on hit): /', $l) === 1) {
                foreach (self::NOT_EFFECTS as $re) {
                    if (preg_match($re, $l) === 1) {
                        continue 2;
                    }
                }
                $named = self::namedEffect($l);
                if ($named !== null) {
                    $out['effectStats'][$named[0]] = ($out['effectStats'][$named[0]] ?? 0) + $named[1];
                    continue;
                }
                foreach (self::MULTI_PATTERNS as $re => $stats) {
                    if (preg_match($re, $l, $m) === 1) {
                        foreach ($stats as $i => $stat) {
                            $out['effectStats'][$stat] = ($out['effectStats'][$stat] ?? 0) + (int) $m[$i + 1];
                        }
                        continue 2;
                    }
                }
                foreach (self::EQUIP_PATTERNS as $re => $stat) {
                    if (preg_match($re, $l, $m) === 1) {
                        if (in_array($stat, Stats::UNSCORED, true)) {
                            $out['percent'][] = ['stat' => $stat, 'value' => (float) str_replace(',', '.', (string) end($m)), 'line' => $l];
                        } else {
                            $out['effectStats'][$stat] = ($out['effectStats'][$stat] ?? 0) + (int) end($m);
                        }
                        continue 2;
                    }
                }
                $out['unscored'][] = $l;
            }
        }
        return $out;
    }

    /**
     * Skill and creature-type lines: [canonical stat, value], or null.
     *
     * @return array{0:string, 1:int}|null
     */
    private static function namedEffect(string $line): ?array
    {
        if (preg_match('/^Equip: (?:Increased|Decreased) (.+?) ([+-]\d+)\.?$/', $line, $m) === 1 && isset(self::SKILLS[$m[1]])) {
            return [self::SKILLS[$m[1]], (int) $m[2]];
        }
        if (preg_match('/^Equip: \+(\d+) Attack Power against (.+?)\.?$/', $line, $m) === 1 && isset(self::CREATURES[$m[2]])) {
            return ['ap_' . self::CREATURES[$m[2]], (int) $m[1]];
        }
        if (preg_match('/^Equip: Increases damage done to (.+?) by magical spells and effects by up to (\d+)\.?$/', $line, $m) === 1
            && isset(self::CREATURES[$m[1]])) {
            return ['sd_' . self::CREATURES[$m[1]], (int) $m[2]];
        }
        return null;
    }

    public static function requirementKind(string $text): string
    {
        if (preg_match('/^(?:' . self::PROFESSIONS . ')(?: \(\d+\))?$/', $text) === 1) {
            return 'prof';
        }
        if (preg_match('/ - (?:Neutral|Friendly|Honored|Revered|Exalted)$/', $text) === 1) {
            return 'rep';
        }
        if (preg_match('/^(?:' . self::PVP_RANKS . ')$/', $text) === 1) {
            return 'pvp';
        }
        return 'other';
    }
}
