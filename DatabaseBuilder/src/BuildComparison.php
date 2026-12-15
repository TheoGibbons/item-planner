<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Lua\LuaReader;

/**
 * What changed since the last build: the item rows the data addon holds before a build writes over them,
 * compared with the new ones. Items added and removed, items that gained or lost a known source, and items whose
 * level, stats, faction, classes or source label changed.
 */
final class BuildComparison
{
    /** How many example items each change lists. */
    private const EXAMPLES = 8;

    /**
     * The game build and item rows of a data addon written earlier, or null when there is none.
     *
     * @return array{build:string, rows:array<int, array<string, mixed>>}|null rows: item ID => row by field name
     */
    public static function readPrevious(string $dataDir): ?array
    {
        $files = glob($dataDir . '/Items_*.lua') ?: [];
        if ($files === []) {
            return null;
        }
        $build = '';
        $meta = @file_get_contents($dataDir . '/Meta.lua');
        if (is_string($meta) && preg_match('/game build (\S+)\.\s/', $meta, $m)) {
            $build = $m[1];
        }
        $rows = [];
        foreach ($files as $file) {
            foreach (file($file, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
                if (!preg_match('/^I\[(\d+)\]=(\{.*\})$/', $line, $m)) {
                    continue;
                }
                $values = LuaReader::parse($m[2], basename($file));
                $row = [];
                foreach (ItemRecord::FIELDS as $i => $field) {
                    $row[$field] = $values[$i + 1] ?? null;
                }
                $rows[(int) $m[1]] = $row;
            }
        }
        return ['build' => $build, 'rows' => $rows];
    }

    /**
     * @param array{build:string, rows:array<int, array<string, mixed>>}|null $previous
     * @param array<int, array<string, mixed>> $rows the new rows, item ID => row by field name
     * @return list<string> report lines
     */
    public static function lines(?array $previous, array $rows, string $build): array
    {
        if ($previous === null) {
            return ['Changes since the last build: no earlier build to compare with.'];
        }
        $old = $previous['rows'];
        $from = $previous['build'] !== '' && $previous['build'] !== $build ? " (game build {$previous['build']})" : '';
        $out = ["Changes since the last build$from:"];

        $added = array_diff_key($rows, $old);
        $removed = array_diff_key($old, $rows);
        $out = array_merge($out, self::section('added', $added));
        $out = array_merge($out, self::section('removed', $removed));

        $changes = ['now with a known source' => [], 'no longer with a known source' => [], 'available from another level' => [],
            'other stats' => [], 'another faction' => [], 'other classes' => [], 'another source label' => []];
        foreach (array_intersect_key($rows, $old) as $id => $row) {
            $was = $old[$id];
            $knownNow = ((int) $row['flags'] & ItemRecord::F_KNOWN) !== 0;
            $knownThen = ((int) $was['flags'] & ItemRecord::F_KNOWN) !== 0;
            if ($knownNow && !$knownThen) {
                $changes['now with a known source'][$id] = $row;
            } elseif ($knownThen && !$knownNow) {
                $changes['no longer with a known source'][$id] = $row;
            }
            if ((int) $row['availableFrom'] !== (int) $was['availableFrom']) {
                $changes['available from another level'][$id] = $row + ['note' => "{$was['availableFrom']} to {$row['availableFrom']}"];
            }
            if (!self::sameStats((array) $row['stats'], (array) $was['stats'])) {
                $changes['other stats'][$id] = $row;
            }
            if ((int) $row['faction'] !== (int) $was['faction']) {
                $changes['another faction'][$id] = $row;
            }
            if ((int) $row['classMask'] !== (int) $was['classMask']) {
                $changes['other classes'][$id] = $row;
            }
            if ((string) $row['label'] !== (string) $was['label']) {
                $changes['another source label'][$id] = $row;
            }
        }
        foreach ($changes as $what => $list) {
            $out = array_merge($out, self::section($what, $list));
        }
        return $out;
    }

    /**
     * @param array<int, array<string, mixed>> $list
     * @return list<string>
     */
    private static function section(string $what, array $list): array
    {
        $out = [sprintf('  %-32s %6d', $what, count($list))];
        // The best items first, as they matter most.
        uasort($list, static fn (array $a, array $b): int => [(int) $b['quality'], (int) $b['itemLevel']] <=> [(int) $a['quality'], (int) $a['itemLevel']]);
        foreach (array_slice($list, 0, self::EXAMPLES, true) as $id => $row) {
            $out[] = sprintf('      %d %s%s', $id, $row['name'], isset($row['note']) ? " ({$row['note']})" : '');
        }
        if (count($list) > self::EXAMPLES) {
            $out[] = sprintf('      ... and %d more', count($list) - self::EXAMPLES);
        }
        return $out;
    }

    /**
     * @param array<string, int|float> $a
     * @param array<string, int|float> $b
     */
    private static function sameStats(array $a, array $b): bool
    {
        if (count($a) !== count($b)) {
            return false;
        }
        foreach ($a as $stat => $value) {
            if (!isset($b[$stat]) || abs((float) $value - (float) $b[$stat]) > 0.0005) {
                return false;
            }
        }
        return true;
    }
}
