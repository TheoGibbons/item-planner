<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Sources;

use ItemPlanner\Builder\BuildError;

/**
 * Reads QuestieDB's data offline, straight from its TOC file.
 *
 * Each entity is stored as metadata lines: `## X-Item-<id>-S: <base64 CBOR map of small fields>`
 * and `## X-Item-<id>-<field>: <base64 CBOR value>` for list fields. A value `~N~` means the real
 * value is split across `<key>-1` to `<key>-N`. QuestieDB's shared corrections are already folded
 * into these lines; what it adds in game is per faction and per class, so this offline read is the
 * one to use for a database meant for every character.
 */
final class QuestieDb
{
    public const ITEM_NAME = 1, ITEM_NPC_DROPS = 2, ITEM_OBJECT_DROPS = 3, ITEM_ITEM_DROPS = 4,
        ITEM_QUEST_REWARDS = 6, ITEM_LEVEL = 9, ITEM_REQ_LEVEL = 10, ITEM_VENDORS = 14;
    public const QUEST_NAME = 1, QUEST_STARTED_BY = 2, QUEST_REQ_LEVEL = 4, QUEST_LEVEL = 5, QUEST_RACES = 6, QUEST_CLASSES = 7,
        QUEST_OBJECTIVES = 10, QUEST_PRE_GROUP = 12, QUEST_PRE_SINGLE = 13, QUEST_ZONE = 17;
    public const NPC_NAME = 1, NPC_MIN_LEVEL = 4, NPC_MAX_LEVEL = 5, NPC_RANK = 6, NPC_ZONE = 9, NPC_FRIENDLY = 13, NPC_FLAGS = 15;

    /**
     * The vendor bit of NPC_FLAGS. QuestieDB has two flag tables (vendor 4 or 128); the Forever data uses
     * the one with 4: every quartermaster and armour merchant checked has it, and they sell items there.
     */
    public const NPC_FLAG_VENDOR = 4;
    public const OBJECT_NAME = 1, OBJECT_ZONE = 5;

    /** @var array<string, array<int, array<string, string>>> kind => id => key suffix => stored text */
    private array $raw = [];

    /** @var array<string, array<int, array<int|string, mixed>>> */
    private array $decoded = [];

    public string $version = 'unknown';

    /** @var array<int, string> zone ID => display name */
    public array $zoneNames = [];

    /** @var array<int, true> zone IDs listed as dungeons, raids or instances */
    public array $instanceZones = [];

    /** @var array<int, true> quests Questie says are not in Forever */
    public array $removedQuests = [];

    /**
     * Quests Questie never shows. Some are not in the game; others only clutter its map, and those are the raids'
     * turn-ins (the Ahn'Qiraj and Zul'Gurub sets).
     *
     * @var array<int, true>
     */
    public array $hiddenQuests = [];

    public static function load(string $addonsDir): self
    {
        $dir = rtrim($addonsDir, '/\\') . '/QuestieDB';
        $toc = "$dir/QuestieDB_Forever.toc";
        if (!is_file($toc)) {
            throw new BuildError("QuestieDB not found at $toc. Install QuestieDB, or pass --addons=<AddOns folder>.");
        }
        $db = new self();
        $fh = fopen($toc, 'rb');
        if ($fh === false) {
            throw new BuildError("Cannot open $toc");
        }
        while (($line = fgets($fh)) !== false) {
            if (!str_starts_with($line, '## ')) {
                continue;
            }
            if (preg_match('/^## X-(Quest|Item|Npc|Object)-(\d+)(-[^:]*)?: (.*)$/', rtrim($line, "\r\n"), $m) === 1) {
                $db->raw[$m[1]][(int) $m[2]][$m[3]] = $m[4];
            } elseif (preg_match('/^## Version: (.+)$/', rtrim($line, "\r\n"), $m) === 1) {
                $db->version = trim($m[1]);
            }
        }
        fclose($fh);
        if (($db->raw['Item'] ?? []) === []) {
            throw new BuildError("No item records found in $toc. QuestieDB's storage format may have changed.");
        }
        $db->loadZones("$dir/src/corrections/enum/zones.lua");
        $db->loadBlacklist(rtrim($addonsDir, '/\\') . '/Questie/Database/Corrections/QuestieQuestBlacklist.lua');
        return $db;
    }

    /** @return array<int|string, mixed>|null field number => value */
    public function record(string $kind, int $id): ?array
    {
        if (isset($this->decoded[$kind][$id])) {
            return $this->decoded[$kind][$id];
        }
        $parts = $this->raw[$kind][$id] ?? null;
        if ($parts === null) {
            return null;
        }
        $rec = [];
        foreach ($parts as $suffix => $text) {
            $suffix = (string) $suffix; // PHP stores the key "-2" as the integer -2
            if ($suffix !== '-S' && preg_match('/^-\d+$/', $suffix) !== 1) {
                continue; // a chunk part, read through its header below
            }
            if (preg_match('/^~(\d+)~$/', $text, $m) === 1) {
                $joined = '';
                for ($k = 1; $k <= (int) $m[1]; $k++) {
                    if (!isset($parts["$suffix-$k"])) {
                        continue 2;
                    }
                    $joined .= $parts["$suffix-$k"];
                }
                $text = $joined;
            }
            $bytes = base64_decode($text, true);
            if ($bytes === false) {
                continue;
            }
            try {
                $value = Cbor::decode($bytes);
            } catch (BuildError) {
                continue;
            }
            if ($suffix === '-S') {
                if (is_array($value)) {
                    foreach ($value as $k => $v) {
                        if ($k !== 'p') {
                            $rec[$k] = $v;
                        }
                    }
                }
            } else {
                $rec[(int) substr($suffix, 1)] = $value;
            }
        }
        return $this->decoded[$kind][$id] = $rec;
    }

    public function field(string $kind, int $id, int $field): mixed
    {
        return $this->record($kind, $id)[$field] ?? null;
    }

    /** @return list<int> */
    public function intList(string $kind, int $id, int $field): array
    {
        $v = $this->field($kind, $id, $field);
        if (!is_array($v)) {
            return [];
        }
        return array_values(array_filter($v, 'is_int'));
    }

    public function has(string $kind, int $id): bool
    {
        return isset($this->raw[$kind][$id]);
    }

    private function loadZones(string $path): void
    {
        if (!is_file($path)) {
            return;
        }
        $inInstances = false;
        foreach (file($path, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
            if (preg_match('/^\s*--\s*(.*)$/', $line, $m) === 1) {
                $inInstances = preg_match('/dungeon|raid|instance areas/i', $m[1]) === 1;
                continue;
            }
            if (preg_match('/^\s*([A-Z0-9_]+)\s*=\s*(\d+),/', $line, $m) === 1) {
                $id = (int) $m[2];
                $this->zoneNames[$id] ??= self::prettyConstant($m[1]);
                if ($inInstances) {
                    $this->instanceZones[$id] = true;
                }
            }
        }
    }

    /**
     * The items a quest asks for, and those it can be started from (the Head of Onyxia).
     *
     * @return list<int>
     */
    public function questItems(int $quest): array
    {
        $items = [];
        foreach ([self::QUEST_OBJECTIVES, self::QUEST_STARTED_BY] as $field) {
            $v = $this->field('Quest', $quest, $field);
            if (!is_array($v)) {
                continue;
            }
            // Lists of creatures, objects and items, in that order. One with gaps is stored with its numbers.
            foreach ((array) ($v[array_is_list($v) ? 2 : 3] ?? []) as $item) {
                $id = is_array($item) ? ($item[0] ?? $item[1] ?? null) : $item;
                if (is_int($id) && $id > 0) {
                    $items[] = $id;
                }
            }
        }
        return $items;
    }

    private function loadBlacklist(string $path): void
    {
        if (!is_file($path)) {
            return;
        }
        foreach (file($path, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
            if (preg_match('/^\s*\[(\d+)\]\s*=\s*(.*?),?\s*(--.*)?$/', $line, $m) !== 1) {
                continue;
            }
            $value = trim($m[2]);
            if (preg_match('/(?<!not )Questie\.IsForever\b/', $value) === 1) {
                $this->removedQuests[(int) $m[1]] = true;
            } elseif ($value === 'true') {
                $this->hiddenQuests[(int) $m[1]] = true;
            }
        }
    }

    private static function prettyConstant(string $c): string
    {
        $name = ucwords(strtolower(str_replace('_', ' ', $c)));
        return strtr($name, [' Of ' => ' of ', ' The ' => ' the ', 'Onyxias' => "Onyxia's", 'Zul Gurub' => "Zul'Gurub", 'Zul Farrak' => "Zul'Farrak"]);
    }
}
