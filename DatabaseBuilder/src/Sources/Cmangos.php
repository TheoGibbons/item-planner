<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Sources;

use ItemPlanner\Builder\BuildError;

/**
 * What gives each old item, from the loot tables of CMaNGOS's Classic-DB (https://github.com/cmangos/classic-db,
 * GPL-3.0). `php build.php import-cmangos` makes the file read here from their dump; see CmangosImport.
 *
 * It is Classic data: it says nothing about items added by Forever, and only IDs are taken from it. The names and
 * zones of the creatures, and whether a quest still exists, come from QuestieDB.
 */
final class Cmangos
{
    /** What gives an item. 'world' has no IDs: it stands for a world drop. */
    public const KINDS = ['npc', 'world', 'object', 'container', 'vendor', 'quest', 'fishing', 'pickpocket'];

    /** @param array<int, array<string, list<int>>> $items item => kind => IDs */
    public function __construct(private readonly array $items, public readonly string $version = 'unknown')
    {
    }

    /**
     * Null when the file is not there: the build then goes on without it. $more is the short hand-kept list of what
     * CMaNGOS lacks, in the same form.
     */
    public static function load(string $path, ?string $more = null): ?self
    {
        if (!is_file($path)) {
            return null;
        }
        $version = 'unknown';
        $items = self::read($path, $version);
        if ($more !== null && is_file($more)) {
            $ignored = '';
            foreach (self::read($more, $ignored) as $item => $kinds) {
                $items[$item] = ($items[$item] ?? []) + $kinds;
            }
        }
        return new self($items, $version);
    }

    /** @return array<int, array<string, list<int>>> */
    private static function read(string $path, string &$version): array
    {
        $items = [];
        foreach (file($path, FILE_IGNORE_NEW_LINES) ?: [] as $n => $line) {
            if (str_starts_with($line, '#')) {
                if (preg_match('/^# Version: (.+)$/', $line, $m) === 1) {
                    $version = $m[1];
                }
                continue;
            }
            if ($line === '' || $line === 'item,kind,ids') {
                continue;
            }
            $cells = explode(',', $line);
            if (count($cells) !== 3 || !in_array($cells[1], self::KINDS, true)) {
                throw new BuildError("$path: line " . ($n + 1) . ' is not "item,kind,ids".');
            }
            $items[(int) $cells[0]][$cells[1]] = array_map('intval', explode(' ', $cells[2]));
        }
        return $items;
    }

    /** @param array<int, array<string, list<int>>> $items */
    public static function write(string $path, array $items, string $version): void
    {
        $out = [
            '# Which creatures, chests, containers, vendors and quests give each item that can be worn or held,',
            '# and each item a quest asks for or starts from.',
            '# Taken from the CMaNGOS Classic-DB, https://github.com/cmangos/classic-db, under the GPL, version 3.',
            '# Made by `php build.php import-cmangos`; do not edit.',
            "# Version: $version",
            'item,kind,ids',
        ];
        foreach ($items as $item => $kinds) {
            foreach ($kinds as $kind => $ids) {
                $out[] = "$item,$kind," . implode(' ', $ids);
            }
        }
        file_put_contents($path, implode("\n", $out) . "\n");
    }

    /** @return list<int> */
    public function ids(int $itemId, string $kind): array
    {
        return $this->items[$itemId][$kind] ?? [];
    }

    public function has(int $itemId, string $kind): bool
    {
        return isset($this->items[$itemId][$kind]);
    }

    public function count(): int
    {
        return count($this->items);
    }
}
