<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Sources;

use ItemPlanner\Builder\Csv;
use ItemPlanner\Builder\GameData;

/**
 * Which profession makes which item, from the game's own tables: SkillLineAbility says which spells are a
 * profession's recipes, and SpellEffect which item a spell creates (effect 24). They
 * know Forever's own recipes too (Sterling Silver, the Chain sets, the Enchanting wands and relics), which nothing
 * else lists.
 *
 * The client still holds Season of Discovery's recipes (spells 400000 to 999999). Nothing shows that the server
 * teaches them, so an item only they make is left out and listed in the build report. Classic spells (below
 * 400000) and Forever's own (1000000 and up) count.
 */
final class Recipes
{
    public const TABLES = ['SkillLineAbility', 'SpellEffect'];

    /** Optional: which item teaches which recipe. Without them no item is known as a pattern. */
    public const PATTERN_TABLES = ['ItemXItemEffect', 'ItemEffect'];

    /** Professions that make gear, by skill line, with their names. */
    public const PROFESSIONS = [
        164 => 'Blacksmithing', 165 => 'Leatherworking', 197 => 'Tailoring', 202 => 'Engineering', 333 => 'Enchanting',
        171 => 'Alchemy', 129 => 'First Aid', 185 => 'Cooking', 186 => 'Mining', 356 => 'Fishing', 755 => 'Jewelcrafting',
    ];

    private const CREATE_ITEM = 24;

    /** ItemEffect's trigger type for a pattern's effect: learning the recipe spell. */
    private const LEARN_SPELL = 6;
    private const SEASON_FIRST = 400000;
    private const SEASON_LAST = 999999;

    /** @var array<int, list<string>> item ID => professions that make it */
    private array $makers = [];

    /** @var array<int, list<int>> item ID => the Season of Discovery recipe spells that alone make it */
    public array $seasonOnly = [];

    /** @var array<int, list<int>> item ID => the items (patterns, plans, formulas) that teach a recipe for it */
    private array $patterns = [];

    /** Null when a table is missing: the build then goes on without them. */
    public static function load(GameData $g): ?self
    {
        foreach (self::TABLES as $table) {
            if (!is_file(Csv::tablePath($g->sourceDir, $table, $g->build))) {
                return null;
            }
        }
        $skillOf = [];
        foreach (Csv::rows(Csv::tablePath($g->sourceDir, 'SkillLineAbility', $g->build)) as $r) {
            $skill = (int) $r['SkillLine'];
            if (isset(self::PROFESSIONS[$skill])) {
                $skillOf[(int) $r['Spell']] = $skill;
            }
        }
        $byItem = [];
        foreach (Csv::rows(Csv::tablePath($g->sourceDir, 'SpellEffect', $g->build)) as $r) {
            $spell = (int) $r['SpellID'];
            $item = (int) $r['EffectItemType'];
            if ((int) $r['Effect'] === self::CREATE_ITEM && (int) $r['DifficultyID'] === 0 && $item > 0 && isset($skillOf[$spell])) {
                $byItem[$item][$spell] = $skillOf[$spell];
            }
        }
        $recipes = new self();
        foreach ($byItem as $item => $spells) {
            $professions = [];
            foreach ($spells as $spell => $skill) {
                if (!self::isSeason($spell)) {
                    $professions[self::PROFESSIONS[$skill]] = true;
                }
            }
            if ($professions !== []) {
                $recipes->makers[$item] = array_keys($professions);
                sort($recipes->makers[$item]);
            } else {
                $recipes->seasonOnly[$item] = array_keys($spells);
            }
        }
        $recipes->readPatterns($g, $byItem);
        return $recipes;
    }

    /** @return list<string> the professions that make the item, by name */
    public function professions(int $item): array
    {
        return $this->makers[$item] ?? [];
    }

    /** @return list<int> the items that teach a recipe for the item */
    public function patterns(int $item): array
    {
        return $this->patterns[$item] ?? [];
    }

    /**
     * A pattern's item effects are a "Learning" spell and, with trigger type 6, the recipe spell it teaches.
     *
     * @param array<int, array<int, int>> $byItem item ID => recipe spell => skill line
     */
    private function readPatterns(GameData $g, array $byItem): void
    {
        foreach (self::PATTERN_TABLES as $table) {
            if (!is_file(Csv::tablePath($g->sourceDir, $table, $g->build))) {
                return;
            }
        }
        $makes = [];
        foreach ($byItem as $item => $spells) {
            foreach (array_keys($spells) as $spell) {
                if (!self::isSeason($spell)) {
                    $makes[$spell][] = $item;
                }
            }
        }
        $learns = [];
        foreach (Csv::rows(Csv::tablePath($g->sourceDir, 'ItemEffect', $g->build)) as $r) {
            if ((int) $r['TriggerType'] === self::LEARN_SPELL && isset($makes[(int) $r['SpellID']])) {
                $learns[(int) $r['ID']] = (int) $r['SpellID'];
            }
        }
        foreach (Csv::rows(Csv::tablePath($g->sourceDir, 'ItemXItemEffect', $g->build)) as $r) {
            $spell = $learns[(int) $r['ItemEffectID']] ?? null;
            foreach ($spell === null ? [] : $makes[$spell] as $item) {
                $this->patterns[$item][] = (int) $r['ItemID'];
            }
        }
    }

    private static function isSeason(int $spell): bool
    {
        return $spell >= self::SEASON_FIRST && $spell <= self::SEASON_LAST;
    }
}
