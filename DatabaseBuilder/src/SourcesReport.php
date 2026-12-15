<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Sources\ItemSources;
use ItemPlanner\Builder\Sources\QuestieDb;

/**
 * Offline report on how much gear has a known source, per slot, before any harvest exists.
 * Quality comes from ItemSparse where it has a row; other items are counted as "quality unknown".
 */
final class SourcesReport
{
    public function __construct(
        private readonly GameData $g,
        private readonly Suffixes $suffixes,
        private readonly ItemSources $sources,
        private readonly QuestieDb $questie,
    ) {
    }

    /** @return list<string> report lines */
    public function run(int $sampleSize = 50): array
    {
        $table = [];
        $unknown = [];
        $kinds = [];
        foreach ($this->g->gearIds() as $id) {
            $invType = $this->g->items[$id]['invType'];
            $slot = ItemRecord::slotFile($invType) ?? "type $invType";
            $name = $this->g->sparse[$id]['name'] ?? (string) ($this->questie->field('Item', $id, QuestieDb::ITEM_NAME) ?? '');
            if ($name !== '' && ItemRecord::junkRule($name) !== null) {
                continue;
            }
            $quality = $this->g->sparse[$id]['quality'] ?? null;
            if ($quality !== null && $quality < 2) {
                continue; // poor and common gear is not what the report is about
            }
            $list = $this->sources->sources($id);
            $known = $list !== [] || $this->suffixes->isRandomSuffix($id);
            foreach ($list as $s) {
                $kinds[$s['kind']] = ($kinds[$s['kind']] ?? 0) + 1;
            }
            $era = $id >= 270000 ? 'new' : 'old';
            $table[$slot][$era][0] = ($table[$slot][$era][0] ?? 0) + ($known ? 1 : 0);
            $table[$slot][$era][1] = ($table[$slot][$era][1] ?? 0) + 1;
            if (!$known) {
                $unknown[] = [$id, $name === '' ? '(no name offline)' : $name, $slot];
            }
        }

        $out = ['Known source share, uncommon or better (or quality unknown), junk names excluded', ''];
        $out[] = sprintf('%-10s %20s %20s', 'slot', 'old IDs (<270000)', 'new IDs (>=270000)');
        $tot = ['old' => [0, 0], 'new' => [0, 0]];
        foreach (array_keys(ItemRecord::SLOT_FILES) as $slot) {
            $cells = [];
            foreach (['old', 'new'] as $era) {
                [$k, $n] = [$table[$slot][$era][0] ?? 0, $table[$slot][$era][1] ?? 0];
                $tot[$era][0] += $k;
                $tot[$era][1] += $n;
                $cells[] = $n === 0 ? '-' : sprintf('%d/%d (%d%%)', $k, $n, intdiv(100 * $k, $n));
            }
            $out[] = sprintf('%-10s %20s %20s', $slot, ...$cells);
        }
        $out[] = sprintf('%-10s %20s %20s', 'all',
            sprintf('%d/%d (%d%%)', $tot['old'][0], $tot['old'][1], intdiv(100 * $tot['old'][0], max(1, $tot['old'][1]))),
            sprintf('%d/%d (%d%%)', $tot['new'][0], $tot['new'][1], intdiv(100 * $tot['new'][0], max(1, $tot['new'][1]))));
        $out[] = '';
        $out[] = 'Sources by kind (an item can have several):';
        ksort($kinds);
        foreach ($kinds as $kind => $n) {
            $out[] = sprintf('  %-12s %6d', ItemSources::KIND_NAMES[$kind] ?? (string) $kind, $n);
        }
        $out[] = '';
        $out[] = sprintf('%d random items with no known source:', min($sampleSize, count($unknown)));
        mt_srand(7);
        $keys = count($unknown) > $sampleSize ? (array) array_rand($unknown, $sampleSize) : array_keys($unknown);
        foreach ($keys as $k) {
            [$id, $name, $slot] = $unknown[$k];
            $out[] = sprintf('  %6d  %-9s %s', $id, $slot, $name);
        }
        return $out;
    }
}
