<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/**
 * Checks the suffix formula against the game: for each harvested variant, what the game reports
 * minus the base item's stats must equal what the formula predicts.
 */
final class FormulaCheck
{
    public function __construct(private readonly GameData $g, private readonly Suffixes $suffixes, private readonly Harvest $harvest)
    {
    }

    /**
     * @return array{checked:int, passed:int, skipped:int, failures:list<string>, byIndexQuality:array<string, array{0:int,1:int}>, mapping:array<string,int>}
     */
    public function run(): array
    {
        $items = $this->harvest->items();
        $result = ['checked' => 0, 'passed' => 0, 'skipped' => 0, 'failures' => [], 'byIndexQuality' => [], 'mapping' => []];
        foreach ($this->harvest->variants() as $key => $variant) {
            if (preg_match('/^(\d+):(\d+)$/', (string) $key, $m) !== 1) {
                continue;
            }
            [$id, $bonus] = [(int) $m[1], (int) $m[2]];
            $base = $items[$id] ?? null;
            if ($base === null || !isset($base['info']['itemLevel'], $base['info']['quality'])) {
                $result['skipped']++;
                continue;
            }
            $unknown = [];
            $baseStats = Stats::fromGame($base['stats'] ?? [], $unknown);
            $variantStats = Stats::fromGame($variant['stats'] ?? [], $unknown);
            if ($variantStats === []) {
                $result['skipped']++;
                continue;
            }
            $actual = [];
            foreach ($variantStats + $baseStats as $stat => $_) {
                $diff = ($variantStats[$stat] ?? 0) - ($baseStats[$stat] ?? 0);
                if ($stat !== 'dps' && abs($diff) > 0.0001) {
                    $actual[$stat] = $diff;
                }
            }
            ksort($actual);
            $level = (int) $base['info']['itemLevel'];
            $quality = (int) $base['info']['quality'];
            $invType = $this->g->items[$id]['invType'] ?? 0;
            $expected = $this->suffixes->suffixStats($bonus, $level, $quality, $invType);

            $result['checked']++;
            $cell = Suffixes::budgetIndex($invType) . '|' . Suffixes::qualityColumn($quality);
            $result['byIndexQuality'][$cell] ??= [0, 0];
            $result['byIndexQuality'][$cell][1]++;
            if ($actual == $expected || $this->sameWhenFolded($variantStats, $baseStats, $expected)) {
                $result['passed']++;
                $result['byIndexQuality'][$cell][0]++;
                continue;
            }
            // Same values under different names means a stat code maps to another game stat.
            if (array_values($actual) == array_values($expected) && count($actual) === count($expected)) {
                foreach (array_combine(array_keys($expected), array_keys($actual)) as $want => $got) {
                    if ($want !== $got) {
                        $result['mapping']["$want shows in game as $got"] = ($result['mapping']["$want shows in game as $got"] ?? 0) + 1;
                    }
                }
            }
            $name = $this->suffixes->bonus($bonus)['name'] ?? '?';
            $result['failures'][] = sprintf('%d "%s" + %d %s (item level %d, quality %d, slot index %s): game %s, formula %s',
                $id, $base['info']['name'] ?? '?', $bonus, $name, $level, $quality, (string) Suffixes::budgetIndex($invType),
                json_encode($actual), json_encode($expected));
        }
        ksort($result['byIndexQuality']);
        return $result;
    }

    /**
     * Base plus formula equals the variant once "damage and healing" is folded the way the game shows it.
     *
     * @param array<string, int|float> $variant
     * @param array<string, int|float> $base
     * @param array<string, int|float> $suffix
     */
    private function sameWhenFolded(array $variant, array $base, array $suffix): bool
    {
        $predicted = $base;
        foreach ($suffix as $stat => $value) {
            $predicted[$stat] = ($predicted[$stat] ?? 0) + $value;
        }
        unset($predicted['dps'], $variant['dps']);
        return Stats::foldSpellPower($predicted) == Stats::foldSpellPower($variant);
    }
}
