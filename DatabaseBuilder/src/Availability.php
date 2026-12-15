<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Sources\ItemSources;

/**
 * Works out, once per item, the level it is available from, the factions and classes that can get
 * it, and whether it is known to be obtainable at all.
 */
final class Availability
{
    /** @var array<int, int> quality => usual item level minus required level */
    private array $gaps;

    /** @param array<int, int> $gaps from measureGaps() */
    public function __construct(array $gaps)
    {
        $this->gaps = $gaps;
    }

    /**
     * Measures the usual gap between item level and required level per quality, from items that have
     * a known source and a real level requirement.
     *
     * @param iterable<array{itemLevel:int, reqLevel:int, quality:int, known:bool}> $items
     * @return array<int, int>
     */
    public static function measureGaps(iterable $items): array
    {
        $by = [];
        foreach ($items as $it) {
            if ($it['known'] && $it['reqLevel'] > 1 && $it['itemLevel'] > 0) {
                $by[$it['quality']][] = $it['itemLevel'] - $it['reqLevel'];
            }
        }
        $out = [];
        foreach ($by as $quality => $gaps) {
            sort($gaps);
            $out[$quality] = $gaps[intdiv(count($gaps), 2)];
        }
        ksort($out);
        return $out;
    }

    /**
     * @param list<array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool, raids?:int, outside?:bool}> $sources
     * @return array{availableFrom:int, estimated:bool, known:bool, faction:int, classMask:int, kinds:int, label:string, raid:bool, raids:int}
     *
     * bindOnEquip: a quest reward can then be fetched by another character and passed on, so the quest's level
     * does not hold the item back.
     *
     * skillRank: the profession skill the item needs to be worn (150 for "Requires Engineering (150)"), or 0.
     * The level that skill can be reached at holds the item back, and stands in for the item-level estimate.
     */
    public function compute(int $reqLevel, int $itemLevel, int $quality, int $itemClassMask, array $sources, bool $randomSuffix, bool $bindOnEquip = false, int $skillRank = 0): array
    {
        $skillLevel = self::skillLevel($skillRank);
        if ($randomSuffix && !$this->hasSpecific($sources) && !in_array(ItemSources::WORLDDROP, array_column($sources, 'kind'), true)) {
            $sources[] = ['kind' => ItemSources::WORLDDROP, 'level' => 0, 'faction' => ItemSources::BOTH, 'classMask' => 0, 'label' => 'World drop', 'raid' => false, 'specific' => false, 'raids' => 0, 'outside' => true];
        }

        $known = $sources !== [];
        $estimated = false;
        if ($known) {
            // Drops, vendors, chests and recipes carry no level. On an item with no required level that would
            // read as "level 0" (Zandalar bracers from Zul'Gurub), so those sources use the item-level estimate.
            $sourceLevel = PHP_INT_MAX;
            $fromEstimate = false;
            foreach ($sources as $s) {
                $level = $bindOnEquip && $s['kind'] === ItemSources::QUEST ? 0 : $s['level'];
                $guess = $level === 0 && $reqLevel === 0;
                if ($guess) {
                    $level = $skillLevel > 0 ? $skillLevel : $this->estimate($itemLevel, $quality);
                }
                if ($level < $sourceLevel || ($level === $sourceLevel && !$guess)) {
                    $sourceLevel = $level;
                    $fromEstimate = $guess;
                }
            }
            $availableFrom = max($reqLevel, $sourceLevel, $skillLevel);
            $estimated = ($fromEstimate || $skillLevel > $sourceLevel) && $availableFrom > $reqLevel;
        } else {
            $estimate = $skillLevel > 0 ? $skillLevel : $this->estimate($itemLevel, $quality);
            $availableFrom = max($reqLevel, $estimate);
            $estimated = $availableFrom > $reqLevel;
        }

        $faction = 0;
        $kinds = 0;
        $raid = false;
        $allClassLimited = $known;
        $classMask = 0;
        foreach ($sources as $s) {
            $faction |= $s['faction'];
            $kinds |= $s['kind'];
            $raid = $raid || $s['raid'];
            if ($s['classMask'] === 0) {
                $allClassLimited = false;
            } else {
                $classMask |= $s['classMask'];
            }
        }
        $classMask = $allClassLimited ? $classMask : 0;
        if ($itemClassMask !== 0) {
            $classMask = $classMask === 0 ? $itemClassMask : ($classMask & $itemClassMask);
        }

        return [
            'availableFrom' => $availableFrom,
            'estimated' => $estimated,
            'known' => $known,
            'faction' => $faction ?: ItemSources::BOTH,
            'classMask' => $classMask,
            'kinds' => $kinds,
            'label' => $this->label($sources, $availableFrom),
            'details' => $this->details($sources, $bindOnEquip ? $availableFrom : null),
            'raid' => $raid,
            'raids' => $this->raidsOnly($sources),
        ];
    }

    /**
     * Every source as a line for the addon's tooltip, easiest first, with its level and faction when it has
     * them: "Quest: Corruption of Earth and Seed · level 45". Empty with fewer than two sources: the label
     * already says it all. With tradeableAbove, a quest above that level says another character can do it.
     *
     * @param list<array<string, mixed>> $sources
     * @return list<string>
     */
    public function details(array $sources, ?int $tradeableAbove = null): array
    {
        // A bare "Drop" or "Vendor" says nothing a named source of
        // the same kind does not.
        $named = [];
        foreach ($sources as $s) {
            if (!in_array($s['label'], self::BARE_LABELS, true)) {
                $named[$s['kind']] = true;
            }
        }
        $sources = array_values(array_filter($sources,
            static fn (array $s): bool => !in_array($s['label'], self::BARE_LABELS, true) || !isset($named[$s['kind']])));
        if (count($sources) < 2) {
            return [];
        }
        $lines = [];
        foreach (self::easiestFirst($sources) as $s) {
            $notes = [];
            if ($s['level'] > 0) {
                $notes[] = 'level ' . $s['level'];
            }
            if ($s['faction'] === ItemSources::ALLIANCE) {
                $notes[] = 'Alliance';
            } elseif ($s['faction'] === ItemSources::HORDE) {
                $notes[] = 'Horde';
            }
            if ($s['raid']) {
                $notes[] = 'raid';
            }
            if ($tradeableAbove !== null && $s['kind'] === ItemSources::QUEST && $s['level'] > $tradeableAbove) {
                $notes[] = 'binds on equip, so another character can do it';
            }
            $line = $s['label'] . ($notes !== [] ? ' · ' . implode(' · ', $notes) : '');
            if (!in_array($line, $lines, true)) {
                $lines[] = $line;
            }
        }
        return $lines;
    }

    /**
     * Lowest level first, then raid sources, then named sources before bare ones ("Drop", "Vendor"), then by kind.
     *
     * @param list<array<string, mixed>> $sources
     * @return list<array<string, mixed>>
     */
    private static function easiestFirst(array $sources): array
    {
        $rank = [ItemSources::QUEST => 1, ItemSources::DROP => 2, ItemSources::CRAFTED => 3, ItemSources::VENDOR => 4, ItemSources::PVP => 5,
            ItemSources::OBJECT => 6, ItemSources::CONTAINER => 7, ItemSources::WORLDDROP => 8, ItemSources::OTHER => 9];
        usort($sources, static function (array $a, array $b) use ($rank): int {
            return [$a['level'], $a['raid'] ? 0 : 1, strlen($a['label']) <= 6 ? 1 : 0, $rank[$a['kind']] ?? 9]
                <=> [$b['level'], $b['raid'] ? 0 : 1, strlen($b['label']) <= 6 ? 1 : 0, $rank[$b['kind']] ?? 9];
        });
        return $sources;
    }

    /**
     * The raid bits of an item that comes only from raids, or 0. A quest counts as part of the raid when the item
     * also comes from one: the quest wants something that dropped there (Onyxia's head, a Naxxramas token). A source
     * whose place is not known does not count against it.
     *
     * @param list<array<string, mixed>> $sources
     */
    public function raidsOnly(array $sources): int
    {
        $raids = 0;
        foreach ($sources as $s) {
            $raids |= $s['raids'] ?? 0;
        }
        if ($raids === 0) {
            return 0;
        }
        foreach ($sources as $s) {
            if (($s['outside'] ?? true) && $s['kind'] !== ItemSources::QUEST) {
                return 0;
            }
        }
        return $raids;
    }

    /** Source labels that name no quest, NPC, place or profession. */
    private const BARE_LABELS = ['Drop', 'Vendor', 'Vendors', 'Quest', 'Crafted', 'Chests', 'Containers', 'Other'];

    /**
     * The level each profession rank can be learned at, by the highest skill the rank reaches: Apprentice
     * (to 75) at 5, Journeyman (to 150) at 10, Expert (to 225) at 20, and Artisan above that at 35. These are
     * Classic's levels. The game's tables do not hold them: the trainers' rules are on the server.
     */
    private const RANK_LEVELS = [75 => 5, 150 => 10, 225 => 20];
    private const ARTISAN_LEVEL = 35;

    /** The lowest level a character can have a profession skill of $rank at; 0 when no skill is needed. */
    public static function skillLevel(int $rank): int
    {
        if ($rank <= 0) {
            return 0;
        }
        foreach (self::RANK_LEVELS as $top => $level) {
            if ($rank <= $top) {
                return $level;
            }
        }
        return self::ARTISAN_LEVEL;
    }

    public function estimate(int $itemLevel, int $quality): int
    {
        $gap = $this->gaps[$quality] ?? ($this->gaps[2] ?? 5);
        return max(1, min(60, $itemLevel - $gap));
    }

    /** @param list<array<string, mixed>> $sources */
    private function hasSpecific(array $sources): bool
    {
        foreach ($sources as $s) {
            if ($s['specific'] && in_array($s['kind'], [ItemSources::QUEST, ItemSources::CRAFTED, ItemSources::DROP, ItemSources::PVP], true)) {
                return true;
            }
        }
        return false;
    }

    /**
     * The label of the easiest source: lowest level first, then the most informative kind.
     *
     * @param list<array<string, mixed>> $sources
     */
    private function label(array $sources, int $availableFrom): string
    {
        if ($sources === []) {
            return 'Source unknown';
        }
        $sources = self::easiestFirst($sources);
        $label = $sources[0]['label'];
        if (count($sources) > 1) {
            $label .= ' (+' . (count($sources) - 1) . ')';
        }
        return $label;
    }
}
