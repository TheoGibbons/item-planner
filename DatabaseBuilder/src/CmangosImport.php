<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Sources\Cmangos;

/**
 * Reads the loot tables of a CMaNGOS Classic-DB dump (Full_DB/ClassicDB_*.sql.gz) and keeps, for each item
 * that can be worn or held and each item a quest asks for or starts from, only the IDs of what gives it. Cmangos reads the result back; the 13 MB dump is not kept.
 *
 * In the dump a creature, chest or container has a list of items and of references, and a reference is a shared
 * list of items (or of further references). World drops are references: their names say so ("NPC LOOT (Blue World
 * Drop) - ..."), and hundreds of creatures share them, so an item in one is a world drop, not a drop of each.
 */
final class CmangosImport
{
    private const LOOT = [
        'creature_loot_template' => 'npc', 'gameobject_loot_template' => 'object', 'item_loot_template' => 'container',
        'fishing_loot_template' => 'fishing', 'pickpocketing_loot_template' => 'pickpocket',
    ];
    private const TABLES = [
        'creature_loot_template', 'gameobject_loot_template', 'item_loot_template', 'fishing_loot_template', 'pickpocketing_loot_template',
        'reference_loot_template', 'reference_loot_template_names', 'creature_template', 'gameobject_template', 'npc_vendor',
        'item_template', 'quest_template',
    ];
    /** gameobject_template types that hold loot: chests and fishing holes. Their loot list is data1. */
    private const LOOT_OBJECTS = [3, 25];
    /** item_template inventory types that are not gear: none, bag, ammunition and quiver. */
    private const NOT_GEAR = [0, 18, 24, 27];

    /** @var array<string, list<string>> table => its columns, in order */
    private array $columns = [];
    /** @var array<int, true> */
    private array $gear = [];
    /** @var array<int, true> references that are world drops */
    private array $world = [];
    /** @var array<string, array<int, list<int>>> kind => loot list => the creatures or objects that use it */
    private array $owners = ['npc' => [], 'object' => [], 'pickpocket' => []];
    /** @var array<int, array<string, array<int, true>>> item => kind => IDs */
    private array $items = [];
    /** @var array<int, list<int>> item => the references it is in */
    private array $itemReferences = [];
    /** @var array<int, array<int, true>> item => the quests that hand it over when they are accepted */
    private array $handedOver = [];
    /** @var array<int, true> items a quest asks for */
    private array $takenBack = [];
    /** @var array<int, true> items that start a quest (the Head of Onyxia) */
    private array $startsQuest = [];
    /** @var array<int, array<string, array<int, true>>> reference => kind => IDs that use it directly */
    private array $users = [];
    /** @var array<int, list<int>> reference => the references it is in */
    private array $parents = [];

    /**
     * @param iterable<string> $lines the dump, line by line
     * @return array<int, array<string, list<int>>> item => kind => IDs
     */
    public function run(iterable $lines): array
    {
        $loot = [];
        foreach ($this->rows($lines) as [$table, $row]) {
            switch ($table) {
                case 'item_template':
                    if (!in_array((int) $row['InventoryType'], self::NOT_GEAR, true)) {
                        $this->gear[(int) $row['entry']] = true;
                    }
                    if ((int) $row['startquest'] !== 0) {
                        $this->startsQuest[(int) $row['entry']] = true;
                    }
                    break;
                case 'reference_loot_template_names':
                    if (stripos($row['name'], 'World Drop') !== false) {
                        $this->world[(int) $row['entry']] = true;
                    }
                    break;
                case 'creature_template':
                    $this->owners['npc'][(int) $row['LootId']][] = (int) $row['Entry'];
                    $this->owners['pickpocket'][(int) $row['PickpocketLootId']][] = (int) $row['Entry'];
                    break;
                case 'gameobject_template':
                    if (in_array((int) $row['type'], self::LOOT_OBJECTS, true)) {
                        $this->owners['object'][(int) $row['data1']][] = (int) $row['entry'];
                    }
                    break;
                case 'npc_vendor':
                    $this->items[(int) $row['item']]['vendor'][(int) $row['entry']] = true;
                    break;
                case 'quest_template':
                    $this->quest($row);
                    break;
                default:
                    // The tables come in alphabetical order, so a loot list can come before what uses it.
                    $loot[] = [$table, (int) $row['entry'], (int) $row['item'], (int) $row['mincountOrRef']];
            }
        }
        foreach ($loot as [$table, $entry, $item, $countOrReference]) {
            $this->loot($table, $entry, $item, $countOrReference);
        }
        // A tool the quest leaves with you (Egan's Blaster) is gear; one it takes back (Brilliant Gold Ring) is not.
        foreach (array_diff_key($this->handedOver, $this->takenBack) as $item => $quests) {
            $this->items[$item]['quest'] = ($this->items[$item]['quest'] ?? []) + $quests;
        }
        foreach ($this->itemReferences as $item => $references) {
            foreach ($references as $reference) {
                foreach ($this->usersOf($reference, []) as $kind => $ids) {
                    $this->items[$item][$kind] = ($this->items[$item][$kind] ?? []) + $ids;
                }
            }
        }

        $out = [];
        foreach ($this->items as $item => $kinds) {
            if (!isset($this->gear[$item]) && !isset($this->takenBack[$item]) && !isset($this->startsQuest[$item])) {
                continue;
            }
            foreach (Cmangos::KINDS as $kind) {
                if (($kinds[$kind] ?? []) !== []) {
                    $ids = array_keys($kinds[$kind]);
                    sort($ids);
                    $out[$item][$kind] = $ids;
                }
            }
        }
        ksort($out);
        return $out;
    }

    /** @param array<string, string> $row */
    private function quest(array $row): void
    {
        $quest = (int) $row['entry'];
        foreach ($row as $column => $value) {
            if ($value !== '0' && preg_match('/^(RewChoiceItemId|RewItemId|ReqItemId)\d$|^SrcItemId$/', $column, $m) === 1) {
                match ($m[1] ?? '') {
                    'ReqItemId' => $this->takenBack[(int) $value] = true,
                    '' => $this->handedOver[(int) $value][$quest] = true,
                    default => $this->items[(int) $value]['quest'][$quest] = true,
                };
            }
        }
    }

    private function loot(string $table, int $entry, int $item, int $countOrReference): void
    {
        $reference = $countOrReference < 0 ? -$countOrReference : 0;
        if ($table === 'reference_loot_template') {
            if ($reference !== 0) {
                $this->parents[$reference][] = $entry;
            } else {
                $this->itemReferences[$item][] = $entry;
            }
            return;
        }
        $kind = self::LOOT[$table];
        // A container's list has the container's own ID; a fishing list has a zone's.
        $ids = isset($this->owners[$kind]) ? ($entry !== 0 ? $this->owners[$kind][$entry] ?? [] : []) : [$entry];
        foreach ($ids as $id) {
            if ($reference !== 0) {
                $this->users[$reference][$kind][$id] = true;
            } else {
                $this->items[$item][$kind][$id] = true;
            }
        }
    }

    /**
     * What gives the items of a reference. The creatures of a world drop are left out for the one fact that
     * matters: 'world' => [0].
     *
     * @param array<int, true> $visiting
     * @return array<string, array<int, true>>
     */
    private function usersOf(int $reference, array $visiting): array
    {
        $visiting[$reference] = true;
        $out = $this->users[$reference] ?? [];
        foreach ($this->parents[$reference] ?? [] as $parent) {
            if (!isset($visiting[$parent])) {
                foreach ($this->usersOf($parent, $visiting) as $kind => $ids) {
                    $out[$kind] = ($out[$kind] ?? []) + $ids;
                }
            }
        }
        if (isset($this->world[$reference], $out['npc'])) {
            unset($out['npc']);
            $out['world'] = [0 => true];
        }
        return $out;
    }

    /**
     * The rows of the tables wanted, with their column names from the dump's own CREATE TABLE.
     *
     * @param iterable<string> $lines
     * @return \Generator<array{0:string, 1:array<string, string>}>
     */
    private function rows(iterable $lines): \Generator
    {
        $creating = null;
        $inserting = null;
        foreach ($lines as $line) {
            if ($creating !== null) {
                if (preg_match('/^\s+`(\w+)`/', $line, $m) === 1) {
                    $this->columns[$creating][] = $m[1];
                } elseif (str_starts_with($line, ')')) {
                    $creating = null;
                }
                continue;
            }
            if (preg_match('/^CREATE TABLE `(\w+)`/', $line, $m) === 1) {
                $creating = $m[1];
                $this->columns[$creating] = [];
                continue;
            }
            if (preg_match('/^INSERT INTO `(\w+)`/', $line, $m) === 1) {
                $inserting = in_array($m[1], self::TABLES, true) ? $m[1] : null;
                $line = substr($line, (int) strpos($line, 'VALUES'));
            }
            if ($inserting === null) {
                continue;
            }
            foreach (self::tuples($line) as $values) {
                if (count($values) !== count($this->columns[$inserting] ?? [])) {
                    throw new BuildError("CMaNGOS dump: a row of $inserting does not fit its columns; the format may have changed.");
                }
                yield [$inserting, array_combine($this->columns[$inserting], $values)];
            }
            if (str_ends_with(rtrim($line), ';')) {
                $inserting = null;
            }
        }
        foreach (self::TABLES as $table) {
            if (!isset($this->columns[$table])) {
                throw new BuildError("CMaNGOS dump: no table $table. Is this a full Classic-DB dump?");
            }
        }
    }

    /**
     * The rows "(1,'a, b',2),(3,'it''s',4)" stands for, as lists of strings.
     *
     * @return list<list<string>>
     */
    public static function tuples(string $line): array
    {
        $rows = [];
        $pos = 0;
        $end = strlen($line);
        while (($pos = strpos($line, '(', $pos)) !== false) {
            $row = [];
            do {
                $pos++;
                if (($line[$pos] ?? '') === "'") {
                    $value = '';
                    $pos++;
                    while ($pos < $end) {
                        $n = strcspn($line, "'\\", $pos);
                        $value .= substr($line, $pos, $n);
                        $pos += $n;
                        if (($line[$pos] ?? '') === '\\') {
                            $value .= $line[$pos + 1] ?? '';
                            $pos += 2;
                        } elseif (($line[$pos + 1] ?? '') === "'") {
                            $value .= "'";
                            $pos += 2;
                        } else {
                            $pos++;
                            break;
                        }
                    }
                } else {
                    $n = strcspn($line, ',)', $pos);
                    $value = substr($line, $pos, $n);
                    $pos += $n;
                }
                $row[] = $value;
            } while (($line[$pos] ?? '') === ',');
            $rows[] = $row;
        }
        return $rows;
    }

    /** @return \Generator<string> */
    public static function lines(string $path): \Generator
    {
        $f = is_file($path) ? gzopen($path, 'rb') : false;
        if ($f === false) {
            throw new BuildError("Cannot open $path");
        }
        try {
            while (($line = gzgets($f)) !== false) {
                yield $line;
            }
        } finally {
            gzclose($f);
        }
    }
}
