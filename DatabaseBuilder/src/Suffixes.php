<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/**
 * Random suffixes ("of the Monkey"): which ones each item can roll, and what they give.
 *
 * value = round(share × budget / 10000), rounding halves up, where
 * budget = RandPropPoints[item level].<Good|Superior|Epic>_<slot index>.
 */
final class Suffixes
{
    /** ItemBonus row types. */
    public const TYPE_STAT = 2;
    public const TYPE_NAME = 5;
    public const TYPE_EFFECT = 23;
    public const TYPE_CASTER_WEAPON = 54;

    /** Inventory type => RandPropPoints column index. Off-hand weapons (22) use 3, confirmed against ItemSparse. */
    public const BUDGET_INDEX = [
        1 => 0, 5 => 0, 7 => 0, 20 => 0, 17 => 0,
        3 => 1, 6 => 1, 8 => 1, 10 => 1, 12 => 1,
        2 => 2, 9 => 2, 11 => 2, 16 => 2, 14 => 2, 23 => 2,
        13 => 3, 21 => 3, 22 => 3,
        15 => 4, 25 => 4, 26 => 4, 28 => 4,
    ];

    /** @var array<int, array{bonuses:list<int>, contextDependent:bool}> */
    private array $treeCache = [];

    /** @var array<int, array{name:?string, stats:array<int,int>, types:list<int>}> */
    private array $bonusCache = [];

    public function __construct(private readonly GameData $g)
    {
    }

    /**
     * The suffix bonuses an item can roll. Nodes tied to an item context are left out and mark the
     * tree as context-dependent.
     *
     * @return array{tree:int, bonuses:list<int>, contextDependent:bool}|null
     */
    public function poolForItem(int $itemId): ?array
    {
        $tree = $this->g->treeOfItem[$itemId] ?? null;
        if ($tree === null) {
            return null;
        }
        $resolved = $this->resolveTree($tree, []);
        return ['tree' => $tree] + $resolved;
    }

    /**
     * @param array<int, true> $visiting
     * @return array{bonuses:list<int>, contextDependent:bool}
     */
    private function resolveTree(int $tree, array $visiting): array
    {
        if (isset($this->treeCache[$tree])) {
            return $this->treeCache[$tree];
        }
        if (isset($visiting[$tree])) {
            return ['bonuses' => [], 'contextDependent' => false];
        }
        $visiting[$tree] = true;
        $bonuses = [];
        $context = false;
        foreach ($this->g->treeNodes[$tree] ?? [] as $node) {
            if ($node['context'] !== 0) {
                $context = true;
                continue;
            }
            if ($node['childList'] > 0) {
                $bonuses[$node['childList']] = true;
            }
            if ($node['childTree'] > 0) {
                $child = $this->resolveTree($node['childTree'], $visiting);
                foreach ($child['bonuses'] as $b) {
                    $bonuses[$b] = true;
                }
                $context = $context || $child['contextDependent'];
            }
        }
        $list = array_keys($bonuses);
        sort($list);
        return $this->treeCache[$tree] = ['bonuses' => $list, 'contextDependent' => $context];
    }

    /** @return array{name:?string, stats:array<int,int>, types:list<int>} */
    public function bonus(int $listId): array
    {
        if (isset($this->bonusCache[$listId])) {
            return $this->bonusCache[$listId];
        }
        $name = null;
        $stats = [];
        $types = [];
        foreach ($this->g->bonusRows[$listId] ?? [] as $row) {
            $types[$row['type']] = true;
            if ($row['type'] === self::TYPE_NAME) {
                $name = $this->g->nameDescriptions[$row['v'][0]] ?? null;
            } elseif ($row['type'] === self::TYPE_STAT) {
                $stats[$row['v'][0]] = ($stats[$row['v'][0]] ?? 0) + $row['v'][1];
            }
        }
        $types = array_keys($types);
        sort($types);
        return $this->bonusCache[$listId] = ['name' => $name, 'stats' => $stats, 'types' => $types];
    }

    /** A random-suffix item: its pool has two or more named stat bonuses and does not depend on context. */
    public function isRandomSuffix(int $itemId): bool
    {
        $pool = $this->poolForItem($itemId);
        if ($pool === null || $pool['contextDependent']) {
            return false;
        }
        return count($this->namedStatBonuses($pool['bonuses'])) >= 2;
    }

    /**
     * @param list<int> $bonuses
     * @return list<int>
     */
    public function namedStatBonuses(array $bonuses): array
    {
        $out = [];
        foreach ($bonuses as $b) {
            $def = $this->bonus($b);
            if ($def['name'] !== null && $def['stats'] !== [] && strcasecmp($def['name'], 'Test') !== 0) {
                $out[] = $b;
            }
        }
        return $out;
    }

    public static function budgetIndex(int $invType): ?int
    {
        return self::BUDGET_INDEX[$invType] ?? null;
    }

    public static function qualityColumn(int $quality): string
    {
        return $quality >= 4 ? 'Epic' : ($quality === 3 ? 'Superior' : 'Good');
    }

    public function budget(int $itemLevel, int $quality, int $invType): ?int
    {
        $index = self::budgetIndex($invType);
        $row = $this->g->budgets[$itemLevel] ?? null;
        if ($index === null || $row === null) {
            return null;
        }
        return $row[self::qualityColumn($quality)][$index];
    }

    public static function roundHalfUp(float $x): int
    {
        return (int) floor($x + 0.5);
    }

    /**
     * What one suffix adds to one item.
     *
     * @return array<string, int> canonical stat => value
     */
    public function suffixStats(int $bonus, int $itemLevel, int $quality, int $invType): array
    {
        $budget = $this->budget($itemLevel, $quality, $invType);
        if ($budget === null) {
            return [];
        }
        $out = [];
        foreach ($this->bonus($bonus)['stats'] as $code => $share) {
            $value = self::roundHalfUp($share * $budget / 10000);
            if ($value !== 0) {
                $key = Stats::fromCode($code);
                $out[$key] = ($out[$key] ?? 0) + $value;
            }
        }
        ksort($out);
        return $out;
    }
}
