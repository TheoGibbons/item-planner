<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/** Flag bits on each item in the generated database. The addon uses the same values. */
final class ItemRecord
{
    public const F_ESTIMATED = 1;
    public const F_KNOWN = 2;
    public const F_RANDOM_SUFFIX = 4;
    public const F_UNSCORED = 8;
    public const F_UNIQUE = 16;
    public const F_UNIQUE_EQUIPPED = 32;
    public const F_BOP = 64;
    public const F_BOE = 128;
    public const F_REQ_PVP = 256;
    public const F_REQ_REP = 512;
    public const F_REQ_PROF = 1024;
    public const F_REQ_OTHER = 2048;
    public const F_RAID = 4096;
    public const F_BOU = 8192;

    /**
     * One bit per raid, set only on items that come from raids alone (quests for an item that also drops in a
     * raid count as part of the raid: Naxxramas's tier 3 is a quest reward for a token that drops there), so the
     * addon can hide a raid's loot. An item with any way to get it outside the raids has none of these.
     */
    public const F_RAID_MC = 16384;
    public const F_RAID_ONYXIA = 32768;
    public const F_RAID_ZG = 65536;
    public const F_RAID_BWL = 131072;
    public const F_RAID_AQ20 = 262144;
    public const F_RAID_AQ40 = 524288;
    public const F_RAID_NAXX = 1048576;
    public const F_RAID_WORLD = 2097152;

    /** Field order of an item row in the generated Lua. Keep in step with Addon/ItemPlanner/Core/Constants.lua. */
    public const FIELDS = ['name', 'quality', 'itemLevel', 'reqLevel', 'availableFrom', 'invType', 'classID', 'subclassID',
        'stats', 'pool', 'flags', 'kinds', 'faction', 'classMask', 'label'];

    /** Slot groups, one data file each. */
    public const SLOT_FILES = [
        'head' => [1], 'neck' => [2], 'shoulder' => [3], 'shirt' => [4], 'chest' => [5, 20], 'waist' => [6], 'legs' => [7],
        'feet' => [8], 'wrist' => [9], 'hands' => [10], 'finger' => [11], 'trinket' => [12], 'onehand' => [13], 'shield' => [14],
        'ranged' => [15, 25, 26], 'back' => [16], 'twohand' => [17], 'mainhand' => [21], 'offhand' => [22], 'holdable' => [23], 'relic' => [28],
    ];

    /** Names of unused items. Each rule is counted in the build report. */
    public const JUNK_RULES = [
        'monster weapon' => '/^Monster - /',
        'deprecated' => '/deprecated/i',
        'test item' => '/(?i:\btest\b)|^QA|QATest/',
        'placeholder' => '/\[PH\]|^PH |(?i:placeholder)/',
        'do not use' => '/\((?:DNT|DND)\)|\bDNT\b|\bDND\b/',
        // "OLD" with or without a space: "OLD Ceremonial Club", "OLDWinterhoof Cleansing Totem", "OLDMonster - Chest".
        'old or unused' => '/^OLD(?:\b|(?=[A-Z]))|(?i:\(old\)|\bunused\b)/',
        'developer name' => '/^\d+ (?:Epic|Green|Blue|Purple|Rare|White) |\bD0\d\b/',
    ];

    public static function junkRule(string $name): ?string
    {
        foreach (self::JUNK_RULES as $rule => $re) {
            if (preg_match($re, $name) === 1) {
                return $rule;
            }
        }
        return null;
    }

    /** Item IDs from here on are new to Forever (the same split as the sources report). */
    public const FIRST_NEW_ID = 270000;

    /**
     * Low-level copies of level-60 raid items: a new ID with the same name as an older item that needs
     * level 60, while the copy needs level 1 or none. On build 71346 there are 13 (Quick Strike Ring
     * 288927, Sulfuras 289295, Thunderfury 289294, ...). The server answers for them and QuestieDB has
     * them dropping from starting-zone mobs, but the user ruled out a level 1 Quick Strike Ring being
     * obtainable (2026-12-09), so the build drops them as unused items.
     *
     * @param array<int, array{name: string, reqLevel: int}> $items item ID => name and required level
     * @return array<int, int> copy ID => ID of the level-60 item it copies
     */
    public static function lowLevelCopies(array $items): array
    {
        $originals = [];
        foreach ($items as $id => $item) {
            if ($id < self::FIRST_NEW_ID && $item['reqLevel'] >= 60) {
                $originals[$item['name']] ??= $id;
            }
        }
        $out = [];
        foreach ($items as $id => $item) {
            if ($id >= self::FIRST_NEW_ID && $item['reqLevel'] <= 1 && isset($originals[$item['name']])) {
                $out[$id] = $originals[$item['name']];
            }
        }
        return $out;
    }

    /**
     * Pieces of an item set that take the set's class. On build 71346 the game opens 8 of the 9 pieces of each
     * Naxxramas (tier 3) set to every class, with no "Classes:" line in the tooltip; only the set's ring names
     * the class. Each piece comes from that class's own quest, so without this Bonescythe Breastplate (a
     * rogue's) was offered to druids and Frostfire Robe (a mage's) to shamans: 72 items in the nine sets 521
     * to 530 (522 is not one). The WoWSims Forever simulator's item list limits the same 72 items to the same
     * classes (its tools/database/overrides.go, ItemSetClasses), and agrees with this database on the class
     * of every other item the two share.
     *
     * A set counts when some of its pieces name classes, all of those name the same ones, and the rest name
     * none. A set whose pieces name different classes is left alone.
     *
     * @param array<int, array{itemSet: int, classMask: int}> $items item ID => its set (0 for none) and its own class mask (0 for every class)
     * @return array<int, int> item ID => the class mask it takes from its set
     */
    public static function setClasses(array $items): array
    {
        $masks = [];
        $open = [];
        foreach ($items as $id => $item) {
            if ($item['itemSet'] === 0) {
                continue;
            }
            if ($item['classMask'] === 0) {
                $open[$item['itemSet']][] = $id;
            } else {
                $masks[$item['itemSet']][$item['classMask']] = true;
            }
        }
        $out = [];
        foreach ($open as $set => $ids) {
            if (count($masks[$set] ?? []) === 1) {
                foreach ($ids as $id) {
                    $out[$id] = array_key_first($masks[$set]);
                }
            }
        }
        return $out;
    }

    public static function slotFile(int $invType): ?string
    {
        foreach (self::SLOT_FILES as $file => $types) {
            if (in_array($invType, $types, true)) {
                return $file;
            }
        }
        return null;
    }
}
