<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/**
 * Permanent enchants a gear list can put on an item: Enchanting's recipes, Engineering's tinkers, and items
 * whose use puts an enchant on gear (Arcanums, armour kits, scopes, Zul'Gurub and Argent Dawn enchants).
 *
 * Tables:
 *   SpellItemEnchantment   the enchant: its text and up to three effects
 *   SpellEffect            which spell puts on which enchant (effect 53), and the auras of the spells that
 *                          enchants work through ("Strength +9" is an equip spell with a strength aura)
 *   SpellEquippedItems     what each of those spells can enchant: item class, inventory types, subclasses
 *   SpellName              the recipes' names
 *   SkillLineAbility       which spells are Enchanting or Engineering recipes
 *   ItemXItemEffect, ItemEffect   which item casts which spell when used. Optional: without ItemXItemEffect,
 *                          enchants that come from items are left out and the build report says so.
 *
 * Only items used to enchant count: a formula that teaches the recipe casts the same spell "on learn", and
 * Forever's enchant scrolls are named as the recipe they repeat, so a scroll is left out when the recipe is there.
 * Some enchants' texts disagree with the spells behind them (Lesser Deflection says "Defense +5" and gives 2):
 * the stats follow the spell, which is what the game applies, and F_TEXT_DIFFERS marks the enchant.
 *
 * Stats use the canonical names (Stats). Spell power is written as healing and spell damage, which scores the
 * same (the addon's weights keep sp = heal + spelldmg) and shows in a list's totals. Percent effects ("+1%
 * hit") become the unscored *_pct stats, as on items. An enchant with an effect the power cannot count (a
 * proc, run speed, threat, a percent) has F_EXTRA set.
 */
final class Enchants
{
    public const TABLES = ['SpellItemEnchantment', 'SpellEffect', 'SpellEquippedItems', 'SpellName', 'SkillLineAbility'];
    public const ITEM_TABLES = ['ItemXItemEffect', 'ItemEffect'];

    public const ENCHANTING = 333;
    public const ENGINEERING = 202;

    /** Flag: the enchant has an effect the power does not count. */
    public const F_EXTRA = 1;

    /** Flag: a number in the enchant's text is not one its spell gives. */
    public const F_TEXT_DIFFERS = 2;

    /** ItemEffect trigger type: the item is used. */
    private const ON_USE = 0;

    private const EFFECT_ENCHANT_ITEM = 53;
    private const EFFECT_APPLY_AURA = 6;

    // SpellItemEnchantment effect types.
    private const PROC = 1;
    private const DAMAGE = 2;
    private const EQUIP_SPELL = 3;
    private const RESISTANCE = 4;
    private const STAT = 5;

    /** Resistance effect argument (school) => stat. */
    private const SCHOOLS = [0 => 'armor', 1 => 'res_holy', 2 => 'res_fire', 3 => 'res_nature', 4 => 'res_frost',
        5 => 'res_shadow', 6 => 'res_arcane'];

    /** School mask of a resistance aura => stat. */
    private const RESIST_MASKS = [1 => 'armor', 2 => 'res_holy', 4 => 'res_fire', 8 => 'res_nature', 16 => 'res_frost',
        32 => 'res_shadow', 64 => 'res_arcane', 126 => 'res_all'];

    /** School mask of a spell damage aura => stat. */
    private const DAMAGE_MASKS = [2 => 'sd_holy', 4 => 'sd_fire', 8 => 'sd_nature', 16 => 'sd_frost', 32 => 'sd_shadow',
        64 => 'sd_arcane', 126 => 'spelldmg'];

    private const PRIMARY = [0 => 'str', 1 => 'agi', 2 => 'sta', 3 => 'int', 4 => 'spi'];

    /** Skill line of a skill aura => stat. */
    private const SKILL_STATS = [95 => 'def', 182 => 'skill_herbalism', 185 => 'skill_cooking', 186 => 'skill_mining',
        356 => 'skill_fishing', 393 => 'skill_skinning', 43 => 'skill_sword', 44 => 'skill_axe', 45 => 'skill_bow', 54 => 'skill_mace',
        55 => 'skill_2h_sword', 160 => 'skill_2h_mace', 172 => 'skill_2h_axe', 173 => 'skill_dagger',
        229 => 'skill_polearm', 473 => 'skill_fist'];

    /**
     * Auras whose amount is the stat. Melee, ranged and spell haste are one percent to the player, so their
     * auras give one haste_pct (the largest), not a sum.
     */
    private const AURA_STATS = [34 => 'health', 99 => 'ap', 124 => 'rap', 135 => 'heal', 274 => 'blockvalue',
        54 => 'hit_pct', 55 => 'spellhit_pct', 52 => 'crit_pct', 290 => 'crit_pct', 57 => 'spellcrit_pct',
        49 => 'dodge_pct', 47 => 'parry_pct', 51 => 'block_pct', 65 => 'haste_pct', 140 => 'haste_pct',
        319 => 'haste_pct', 342 => 'haste_pct'];

    /** Every class's bit in ItemSparse.AllowableClass (the addon's CLASS_BITS). */
    private const ALL_CLASSES = 1 | 2 | 4 | 8 | 16 | 64 | 128 | 256 | 1024;

    /** Item names that mark test and placeholder items. */
    private const TEST_ITEM = '/^QA|^(Test|TEST|Deprecated|OLD)\b|\[PH\]|\bDEPRECATED\b/';

    /**
     * @var array<int, array{text:string, stats:array<string, int|float>, flags:int, sources:list<array{0:string, 1:int, 2:int, 3:int, 4:int, 5:int, 6:int, 7:int}>, itemLevel:int}>
     *      enchant ID => text, stats, flags, every source and the lowest item level it goes on (0 any). A source is
     *      its name, item class (-1 any), inventory type mask (0 any), subclass mask (0 any), item ID (0 for a recipe),
     *      skill line (0 for an item), the level the item needs (0 none) and the classes that can use the item (0
     *      all; the game's class bits)
     */
    public array $enchants = [];

    /** @var array<string, int> */
    public array $counts = [];

    /** @var array<string, int> effect the stats could not hold => enchants with it */
    public array $unscored = [];

    /** @var array<int, string> enchant ID => its text and stats, for enchants whose text and spell disagree */
    public array $textDiffers = [];

    public bool $itemsRead = false;

    /** @var array<int, list<array<string, string>>> spell ID => SpellEffect rows */
    private array $effects = [];

    /** @var array<int, array{class:int, inv:int, sub:int}> */
    private array $equipped = [];

    /** @var array<int, string> */
    private array $spellNames = [];

    /** @var array<int, array<string, string>> */
    private array $rows = [];

    public static function load(GameData $g): self
    {
        $dir = $g->sourceDir;
        foreach (self::TABLES as $table) {
            if (!is_file(Csv::tablePath($dir, $table, $g->build))) {
                throw new BuildError("Missing table $table for build {$g->build}. Download it from https://wago.tools/db2/$table/csv?build={$g->build} into $dir");
            }
        }
        $e = new self();
        foreach (Csv::rows(Csv::tablePath($dir, 'SpellItemEnchantment', $g->build)) as $r) {
            $e->rows[(int) $r['ID']] = $r;
        }
        foreach (Csv::rows(Csv::tablePath($dir, 'SpellEffect', $g->build)) as $r) {
            if ((int) $r['DifficultyID'] === 0) {
                $e->effects[(int) $r['SpellID']][] = $r;
            }
        }
        foreach (Csv::rows(Csv::tablePath($dir, 'SpellEquippedItems', $g->build)) as $r) {
            $e->equipped[(int) $r['SpellID']] ??= [
                'class' => (int) $r['EquippedItemClass'], 'inv' => (int) $r['EquippedItemInvTypes'], 'sub' => (int) $r['EquippedItemSubclass'],
            ];
        }
        foreach (Csv::rows(Csv::tablePath($dir, 'SpellName', $g->build)) as $r) {
            $e->spellNames[(int) $r['ID']] = $r['Name_lang'];
        }

        // Enchanting's and Engineering's recipes.
        foreach (Csv::rows(Csv::tablePath($dir, 'SkillLineAbility', $g->build)) as $r) {
            $skill = (int) $r['SkillLine'];
            if ($skill === self::ENCHANTING || $skill === self::ENGINEERING) {
                $spell = (int) $r['Spell'];
                $e->addSource($spell, $e->spellNames[$spell] ?? "Spell $spell", 0, $skill, 0, 0);
            }
        }

        // Items that put an enchant on gear when used.
        $itemsPath = Csv::tablePath($dir, 'ItemXItemEffect', $g->build);
        if (is_file($itemsPath) && is_file(Csv::tablePath($dir, 'ItemEffect', $g->build))) {
            $spellOfEffect = [];
            foreach (Csv::rows(Csv::tablePath($dir, 'ItemEffect', $g->build)) as $r) {
                if ((int) $r['TriggerType'] === self::ON_USE) {
                    $spellOfEffect[(int) $r['ID']] = (int) $r['SpellID'];
                }
            }
            foreach (Csv::rows($itemsPath) as $r) {
                $item = (int) $r['ItemID'];
                $spell = $spellOfEffect[(int) $r['ItemEffectID']] ?? 0;
                $name = (string) ($g->sparse[$item]['name'] ?? '');
                if ($spell === 0 || $name === '') {
                    continue;
                }
                if (preg_match(self::TEST_ITEM, $name)) {
                    $e->count('test items left out');
                    continue;
                }
                $classes = $g->sparse[$item]['allowableClass'];
                $classes = $classes <= 0 || ($classes & self::ALL_CLASSES) === self::ALL_CLASSES ? 0 : $classes & self::ALL_CLASSES;
                $e->addSource($spell, $name, $item, 0, max(0, $g->sparse[$item]['reqLevel']), $classes);
            }
            $e->itemsRead = true;
        }
        ksort($e->enchants);
        foreach ($e->enchants as $id => &$def) {
            usort($def['sources'], static fn (array $a, array $b): int => [$a[5] === 0 ? 1 : 0, $a[0]] <=> [$b[5] === 0 ? 1 : 0, $b[0]]);
            if ($def['flags'] & self::F_EXTRA) {
                $e->count('with an effect the power does not count');
            }
            if ($def['flags'] & self::F_TEXT_DIFFERS) {
                $e->textDiffers[$id] = $def['text'] . ' gives ' . json_encode($def['stats']);
            }
        }
        unset($def);
        $e->count('enchants', count($e->enchants));
        $e->rows = $e->effects = $e->equipped = $e->spellNames = [];
        return $e;
    }

    /** Adds what spell enchants, when it puts a permanent enchant on gear, with this source. */
    private function addSource(int $spell, string $name, int $item, int $skill, int $level, int $classes): void
    {
        foreach ($this->effects[$spell] ?? [] as $fx) {
            if ((int) $fx['Effect'] !== self::EFFECT_ENCHANT_ITEM) {
                continue;
            }
            $id = (int) $fx['EffectMiscValue_0'];
            $row = $this->rows[$id] ?? null;
            $fit = $this->equipped[$spell] ?? null;
            if ($row === null || $fit === null) {
                $this->count($row === null ? 'spells with an unknown enchant' : 'spells with nothing they can enchant');
                continue;
            }
            if (!isset($this->enchants[$id])) {
                [$stats, $extra] = self::decode($row, $this->effects);
                foreach ($extra as $what) {
                    $this->unscored[$what] = ($this->unscored[$what] ?? 0) + 1;
                }
                $text = self::text($row, $this->effects);
                $this->enchants[$id] = [
                    'text' => $text ?? $name,
                    'stats' => $stats,
                    'flags' => ($extra !== [] ? self::F_EXTRA : 0) | ($text !== null && self::textDiffers($text, $stats) ? self::F_TEXT_DIFFERS : 0),
                    'sources' => [],
                    'itemLevel' => max(0, (int) $row['ItemLevelMin']),
                ];
            }
            if ($item !== 0 && in_array($name, array_column($this->enchants[$id]['sources'], 0), true)) {
                $this->count('scrolls that repeat a recipe left out');
                continue;
            }
            $source = [$name, $fit['class'], $fit['inv'], $fit['sub'], $item, $skill, $level, $classes];
            if (!in_array($source, $this->enchants[$id]['sources'], true)) {
                $this->enchants[$id]['sources'][] = $source;
                $this->count($item !== 0 ? 'sources: items' : ($skill === self::ENCHANTING ? 'sources: Enchanting' : 'sources: Engineering'));
            }
        }
    }

    /**
     * An enchant's stats, and what it does that they cannot hold.
     *
     * @param array<string, string> $row SpellItemEnchantment row
     * @param array<int, list<array<string, string>>> $effects spell ID => SpellEffect rows
     * @return array{0: array<string, int|float>, 1: list<string>}
     */
    public static function decode(array $row, array $effects): array
    {
        $stats = [];
        $extra = [];
        $add = static function (string $stat, int|float $value) use (&$stats): void {
            if (str_ends_with($stat, '_pct')) {
                $stats[$stat] = max($stats[$stat] ?? 0, $value);
            } else {
                $stats[$stat] = ($stats[$stat] ?? 0) + $value;
            }
        };
        for ($i = 0; $i < 3; $i++) {
            $type = (int) $row["Effect_$i"];
            $arg = (int) $row["EffectArg_$i"];
            $points = self::number($row["EffectPointsMin_$i"]);
            switch ($type) {
                case 0:
                    break;
                case self::DAMAGE:
                    $add('weapondmg', $points);
                    break;
                case self::RESISTANCE:
                    isset(self::SCHOOLS[$arg]) ? $add(self::SCHOOLS[$arg], $points) : $extra[] = "resistance school $arg";
                    break;
                case self::STAT:
                    $stat = Stats::CODES[$arg] ?? null;
                    $stat !== null ? $add($stat, $points) : $extra[] = "stat code $arg";
                    break;
                case self::EQUIP_SPELL:
                    $melee = $ranged = 0;
                    foreach ($effects[$arg] ?? [] as $fx) {
                        $kind = (int) $fx['Effect'];
                        if ($kind === 0) {
                            continue;
                        }
                        if ($kind !== self::EFFECT_APPLY_AURA) {
                            $extra[] = "spell effect $kind";
                            continue;
                        }
                        $aura = (int) $fx['EffectAura'];
                        $misc = (int) $fx['EffectMiscValue_0'];
                        $value = self::number($fx['EffectBasePointsF']);
                        $stat = match (true) {
                            $aura === 29 && $misc === -1 => 'all',
                            $aura === 29 => self::PRIMARY[$misc] ?? null,
                            $aura === 13 => self::DAMAGE_MASKS[$misc] ?? null,
                            $aura === 22 => self::RESIST_MASKS[$misc] ?? null,
                            $aura === 674 && $misc === 1 => 'armor',
                            $aura === 30 => self::SKILL_STATS[$misc] ?? null,
                            $aura === 85 && $misc === 0 => 'mp5',
                            $aura === 35 && $misc === 0 => 'mana',
                            default => self::AURA_STATS[$aura] ?? null,
                        };
                        if ($stat === 'all') {
                            foreach (self::PRIMARY as $p) {
                                $add($p, $value);
                            }
                        } elseif ($stat === 'ap') {
                            $melee += $value;
                        } elseif ($stat === 'rap') {
                            $ranged += $value;
                        } elseif ($stat !== null) {
                            $add($stat, $value);
                        } else {
                            $extra[] = "aura $aura" . ($misc !== 0 ? " ($misc)" : '');
                        }
                    }
                    // An item's "attack power" (ap) counts for melee and ranged alike: melee attack power is
                    // ap, and ranged attack power is rap for what goes beyond it.
                    if ($melee != 0) {
                        $add('ap', $melee);
                    }
                    if ($ranged > $melee) {
                        $add('rap', $ranged - max($melee, 0));
                    }
                    break;
                case self::PROC:
                    $extra[] = 'proc';
                    break;
                default:
                    $extra[] = "enchant effect $type";
            }
        }
        // Spell power scores as healing plus spell damage; written so, it also shows in a list's totals.
        if (isset($stats['sp'])) {
            $stats['heal'] = ($stats['heal'] ?? 0) + $stats['sp'];
            $stats['spelldmg'] = ($stats['spelldmg'] ?? 0) + $stats['sp'];
            unset($stats['sp']);
        }
        ksort($stats);
        foreach ($stats as $stat => $value) {
            if ($value == 0) {
                unset($stats[$stat]);
            } elseif (str_ends_with($stat, '_pct')) {
                $extra[] = $stat;
            }
        }
        return [$stats, array_values(array_unique($extra))];
    }

    /**
     * The enchant's text with its numbers filled in ("Stamina +$k2 and Armor +$k1" => "Stamina +4 and Armor +32"),
     * or null when it refers to text the tables do not hold.
     *
     * @param array<string, string> $row
     * @param array<int, list<array<string, string>>> $effects
     */
    public static function text(array $row, array $effects): ?string
    {
        $text = preg_replace_callback('/\$k([1-3])/', static fn (array $m): string =>
            (string) self::number($row['EffectPointsMin_' . ((int) $m[1] - 1)]), (string) $row['Name_lang']);
        $text = preg_replace_callback('/\$(\d+)[mM]([1-3])/', static function (array $m) use ($effects): string {
            foreach ($effects[(int) $m[1]] ?? [] as $fx) {
                if ((int) $fx['EffectIndex'] === (int) $m[2] - 1) {
                    return (string) abs(self::number($fx['EffectBasePointsF']));
                }
            }
            return $m[0];
        }, (string) $text);
        $text = trim((string) $text);
        return $text === '' || str_contains($text, '$') ? null : $text;
    }

    /**
     * True when a number in the text is not a value of the stats ("Defense +5" for { def = 2 }). Percents, "per 5
     * sec." and ranges ("Iron Spike (8-12)") are not checked, nor enchants with no stats.
     *
     * @param array<string, int|float> $stats
     */
    public static function textDiffers(string $text, array $stats): bool
    {
        if ($stats === []) {
            return false;
        }
        $values = array_map('floatval', array_values($stats));
        $plain = preg_replace(['/\d+(\.\d+)?%/', '/per \d+ sec/i', '/\d+-\d+/'], '', $text);
        preg_match_all('/\d+(\.\d+)?/', (string) $plain, $m);
        foreach ($m[0] as $n) {
            if (!in_array((float) $n, $values, true)) {
                return true;
            }
        }
        return false;
    }

    private static function number(string $s): int|float
    {
        $v = (float) $s;
        return $v == floor($v) ? (int) $v : $v;
    }

    private function count(string $what, int $n = 1): void
    {
        $this->counts[$what] = ($this->counts[$what] ?? 0) + $n;
    }
}
