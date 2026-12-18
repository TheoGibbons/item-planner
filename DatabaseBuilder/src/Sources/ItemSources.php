<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Sources;

use ItemPlanner\Builder\ItemRecord;

/**
 * Merges QuestieDB, CMaNGOS's loot tables and the game's own recipes into one list of sources per item,
 * each with the level it opens at, the factions that can use it and a label.
 */
final class ItemSources
{
    /** Source kinds, as bits. The addon uses the same values (Addon/ItemPlanner/Core/Constants.lua). */
    public const QUEST = 1, DROP = 2, OBJECT = 4, CONTAINER = 8, VENDOR = 16, CRAFTED = 32, WORLDDROP = 64, PVP = 128, OTHER = 256;

    public const KIND_NAMES = [
        self::QUEST => 'quest', self::DROP => 'drop', self::OBJECT => 'chest', self::CONTAINER => 'container',
        self::VENDOR => 'vendor', self::CRAFTED => 'crafted', self::WORLDDROP => 'world drop', self::PVP => 'pvp', self::OTHER => 'other',
    ];

    /** Factions, as bits. */
    public const ALLIANCE = 1, HORDE = 2, BOTH = 3;

    private const PALADIN = 2, SHAMAN = 64;

    private const ALLIANCE_RACES = 1 | 4 | 8 | 64 | 1024 | 2097152 | 4294967296;
    private const HORDE_RACES = 2 | 16 | 32 | 128 | 256 | 512 | 8589934592;

    /** Classic raid zone IDs, each with its raid's flag bit. */
    public const RAID_ZONES = [
        2717 => ItemRecord::F_RAID_MC, 2159 => ItemRecord::F_RAID_ONYXIA, 1977 => ItemRecord::F_RAID_ZG,
        2677 => ItemRecord::F_RAID_BWL, 3429 => ItemRecord::F_RAID_AQ20, 3428 => ItemRecord::F_RAID_AQ40,
        3456 => ItemRecord::F_RAID_NAXX,
    ];

    /**
     * Raid zones as a quest's zone. QuestieDB 1.1.15 puts Confront Yeh'kinya (8181) in area 19, the Zul'Gurub
     * outside the raid in Stranglethorn Vale. Only for quests: mobs in area 19 are not in the raid.
     */
    private const QUEST_RAID_ZONES = self::RAID_ZONES + [19 => ItemRecord::F_RAID_ZG];

    /** What to call each raid. QuestieDB's zone constants give "Ahn Qiraj" for the temple. */
    public const RAID_NAMES = [
        ItemRecord::F_RAID_MC => 'Molten Core', ItemRecord::F_RAID_ONYXIA => "Onyxia's Lair", ItemRecord::F_RAID_ZG => "Zul'Gurub",
        ItemRecord::F_RAID_BWL => 'Blackwing Lair', ItemRecord::F_RAID_AQ20 => "Ruins of Ahn'Qiraj", ItemRecord::F_RAID_AQ40 => "Temple of Ahn'Qiraj",
        ItemRecord::F_RAID_NAXX => 'Naxxramas', ItemRecord::F_RAID_WORLD => 'world bosses',
    ];

    /** Bosses and their helpers QuestieDB has no zone for, as they only appear during the fight: NPC => zone. */
    private const UNPLACED_NPCS = [
        15989 => 3456, 15114 => 1977, // Sapphiron, Gahz'ranka
        3671 => 718, 4627 => 209, 4978 => 719, // Lady Anacondra, Arugal's Voidwalker, Aku'mai Servant
        7228 => 1337, 7349 => 722, 7351 => 722, 7355 => 722, // Ironaya; Tomb Fiend, Tomb Reaver, Tuten'kash
        14693 => 796, 5720 => 1477, 5721 => 1477, 8580 => 1477, // Scorn; Weaver, Dreamscythe, Atal'alarion
        9437 => 1584, 10268 => 1583, 10339 => 1583, 16042 => 1583, 16080 => 1583, // Vorfalk; Gizrul, Gyth, Lord Valthalak, Mor Grayhoof
        16097 => 2557, 16101 => 2017, 16102 => 2017, 16118 => 2057, // Isalien, Jarien, Sothos, Kormok
    ];

    /** Names QuestieDB's zone constants do not give right. */
    private const ZONE_NAMES = [1477 => "Temple of Atal'Hakkar", 1585 => 'Blackrock Depths', 490 => "Un'Goro Crater"];

    /** The world bosses, which stand in open zones: Azuregos, Lord Kazzak and the four dragons of Nightmare. */
    public const WORLD_BOSS_NPCS = [6109, 12397, 14887, 14888, 14889, 14890];

    /** A drop from this many creatures or fewer counts as a specific drop, not a world drop. */
    private const SPECIFIC_DROP_MAX_NPCS = 3;

    /** @var array<int, bool> item ID => true when the game's recipes were its only source, for items asked about */
    public array $fromRecipes = [];

    /** @var array<int, list<int>> item ID => the creatures QuestieDB gave for it that drop its pattern instead */
    public array $patternDrops = [];

    /** @var array<int, int> quest ID => required level including its prerequisite chain */
    private array $questLevelCache = [];

    public function __construct(
        private readonly QuestieDb $questie,
        private readonly ?Cmangos $cmangos,
        private readonly ?Recipes $recipes = null,
    ) {
    }

    /**
     * @return list<array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool}>
     */
    public function sources(int $itemId): array
    {
        $out = [];
        $q = $this->questie;

        foreach ($q->intList('Item', $itemId, QuestieDb::ITEM_QUEST_REWARDS) as $quest) {
            if ($s = $this->questSource($quest)) {
                $out[] = $s;
            }
        }

        $npcs = $q->intList('Item', $itemId, QuestieDb::ITEM_NPC_DROPS);
        if ($npcs !== [] && $this->dropPattern($itemId, $npcs)) {
            $this->patternDrops[$itemId] = $npcs;
            $npcs = [];
        }
        if ($npcs !== []) {
            [$raids, $outside] = $this->raidsOf('Npc', $npcs, QuestieDb::NPC_ZONE);
            $out[] = $this->source(self::DROP, 0, self::BOTH, 0, $this->dropLabel($npcs), $raids, count($npcs) <= self::SPECIFIC_DROP_MAX_NPCS, $outside);
        }

        $objects = $q->intList('Item', $itemId, QuestieDb::ITEM_OBJECT_DROPS);
        if ($objects !== []) {
            $name = count($objects) === 1 ? $this->name('Object', $objects[0], QuestieDb::OBJECT_NAME) : null;
            [$raids, $outside] = $this->raidsOf('Object', $objects, QuestieDb::OBJECT_ZONE);
            $out[] = $this->source(self::OBJECT, 0, self::BOTH, 0, $name ? "Chest: $name" . $this->dungeonOf($objects[0]) : 'Chests', $raids, false, $outside);
        }

        $containers = $q->intList('Item', $itemId, QuestieDb::ITEM_ITEM_DROPS);
        if ($containers !== []) {
            $name = count($containers) === 1 ? $this->name('Item', $containers[0], QuestieDb::ITEM_NAME) : null;
            $out[] = $this->source(self::CONTAINER, 0, self::BOTH, 0, $name ? "Contained in $name" : 'Containers', 0, false);
        }

        $vendors = $q->intList('Item', $itemId, QuestieDb::ITEM_VENDORS);
        if ($vendors !== []) {
            $faction = 0;
            foreach ($vendors as $npc) {
                $faction |= self::npcFaction($q->field('Npc', $npc, QuestieDb::NPC_FRIENDLY));
            }
            $out[] = $this->source(self::VENDOR, 0, $faction ?: self::BOTH, 0, $this->vendorLabel($vendors), 0, false);
        }

        foreach ($this->classicSources($itemId, $out) as $s) {
            $out[] = $s;
        }

        // The game's recipes, which also know Forever's own crafted gear.
        $professions = $this->recipes?->professions($itemId) ?? [];
        if ($professions !== []) {
            $this->fromRecipes[$itemId] = $out === [];
        }
        foreach ($professions as $profession) {
            $out[] = $this->source(self::CRAFTED, 0, self::BOTH, 0, "Crafted: $profession", 0, true);
        }

        return $this->dedupe($out);
    }

    /**
     * What CMaNGOS's Classic loot tables add to the sources found so far. QuestieDB is made for Forever, so where it
     * has a kind of source for an item, its own list stands. World drops are the exception: it does not know them.
     *
     * Some creatures, chests and bags hold a long list of ordinary world drops besides their own (Ironeye the
     * Invincible, Azuregos, A Crazy Grab Bag), so a world drop is only called that. Chests and containers count
     * only for an item nothing else gives.
     *
     * @param list<array<string, mixed>> $found
     * @return list<array<string, mixed>>
     */
    private function classicSources(int $itemId, array $found): array
    {
        $c = $this->cmangos;
        if ($c === null) {
            return [];
        }
        $q = $this->questie;
        $out = [];

        $world = $c->has($itemId, 'world');
        if ($world) {
            $out[] = $this->source(self::WORLDDROP, 0, self::BOTH, 0, 'World drop', 0, false);
        }
        $npcs = $world ? [] : $c->ids($itemId, 'npc');
        if ($npcs !== [] && $q->intList('Item', $itemId, QuestieDb::ITEM_NPC_DROPS) === []) {
            [$raids, $outside] = $this->raidsOf('Npc', $npcs, QuestieDb::NPC_ZONE);
            $out[] = $this->source(self::DROP, 0, self::BOTH, 0, $this->dropLabel($npcs), $raids, count($npcs) <= self::SPECIFIC_DROP_MAX_NPCS, $outside);
        }
        // A vendor counts only when QuestieDB marks the NPC as one: some sold things only in Classic.
        $vendors = array_values(array_filter($c->ids($itemId, 'vendor'), $this->isVendor(...)));
        if ($vendors !== [] && !$this->hasKind($found, self::VENDOR)) {
            $faction = 0;
            foreach ($vendors as $npc) {
                $faction |= self::npcFaction($q->field('Npc', $npc, QuestieDb::NPC_FRIENDLY));
            }
            $out[] = $this->source(self::VENDOR, 0, $faction ?: self::BOTH, 0, $this->vendorLabel($vendors), 0, false);
        }
        if ($q->intList('Item', $itemId, QuestieDb::ITEM_QUEST_REWARDS) === []) {
            foreach ($c->ids($itemId, 'quest') as $quest) {
                if ($s = $this->questSource($quest)) {
                    $out[] = $s;
                }
            }
        }
        if ($c->has($itemId, 'fishing')) {
            $out[] = $this->source(self::OTHER, 0, self::BOTH, 0, 'Fishing', 0, false);
        }
        if ($c->has($itemId, 'pickpocket')) {
            $out[] = $this->source(self::OTHER, 0, self::BOTH, 0, 'Pickpocketing', 0, false);
        }
        if ($found !== [] || $out !== []) {
            return $out;
        }

        // An object QuestieDB has no name for is not in the game (the Burning Crusade chests, unused ones).
        $objects = array_values(array_filter($c->ids($itemId, 'object'), fn (int $id): bool => $this->name('Object', $id, QuestieDb::OBJECT_NAME) !== null));
        if ($objects !== []) {
            [$raids, $outside] = $this->raidsOf('Object', $objects, QuestieDb::OBJECT_ZONE);
            $label = count($objects) === 1 ? 'Chest: ' . $this->name('Object', $objects[0], QuestieDb::OBJECT_NAME) . $this->dungeonOf($objects[0]) : 'Chests';
            $out[] = $this->source(self::OBJECT, 0, self::BOTH, 0, $label, $raids, false, $outside);
        }
        $containers = $c->ids($itemId, 'container');
        if ($containers !== []) {
            $name = count($containers) === 1 ? $this->name('Item', $containers[0], QuestieDb::ITEM_NAME) : null;
            $out[] = $this->source(self::CONTAINER, 0, self::BOTH, 0, $name ? "Contained in $name" : 'Containers', 0, false);
        }
        return $out;
    }

    /**
     * Whether every creature QuestieDB lists as dropping a crafted item drops the item's pattern. QuestieDB 1.1.15
     * lists Forever's leather helms (Defender's, Totemic and three more), which only Leatherworking makes, under
     * some of the 31 dungeon bosses that drop their patterns; Wowhead lists the patterns there and the helms nowhere.
     *
     * @param list<int> $npcs
     */
    private function dropPattern(int $itemId, array $npcs): bool
    {
        $patterns = $this->recipes?->patterns($itemId) ?? [];
        if ($patterns === []) {
            return false;
        }
        $patternNpcs = [];
        foreach ($patterns as $pattern) {
            foreach ($this->questie->intList('Item', $pattern, QuestieDb::ITEM_NPC_DROPS) as $npc) {
                $patternNpcs[$npc] = true;
            }
        }
        return array_diff_key(array_flip($npcs), $patternNpcs) === [];
    }

    /** @return array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool}|null */
    private function questSource(int $quest): ?array
    {
        $q = $this->questie;
        if (isset($q->removedQuests[$quest]) || !$q->has('Quest', $quest)) {
            return null;
        }
        // Questie hides the raids' turn-ins from its map. Any other quest it hides is not in the game.
        if (isset($q->hiddenQuests[$quest]) && !isset(self::QUEST_RAID_ZONES[$q->field('Quest', $quest, QuestieDb::QUEST_ZONE)])) {
            return null;
        }
        $raids = $this->questRaids($quest, []);
        $races = $q->field('Quest', $quest, QuestieDb::QUEST_RACES);
        $classes = $q->field('Quest', $quest, QuestieDb::QUEST_CLASSES);
        $name = $this->name('Quest', $quest, QuestieDb::QUEST_NAME) ?? "#$quest";
        return $this->source(
            self::QUEST,
            $this->questLevel($quest, []),
            $this->questFaction($quest, is_int($races) ? $races : 0, is_int($classes) ? $classes : 0),
            is_int($classes) ? $classes : 0,
            isset(self::RAID_NAMES[$raids]) ? "Quest: $name (" . self::RAID_NAMES[$raids] . ')' : "Quest: $name",
            $raids,
            true,
        );
    }

    /**
     * In Classic only the Alliance had paladins and only the Horde shamans, so a quest for either class carries
     * that side's races. Forever has both on both sides. When the quest giver serves both too (the Ahn'Qiraj
     * sets), the races say nothing more than the class did, and the quest is open to both.
     */
    private function questFaction(int $quest, int $races, int $classes): int
    {
        $faction = self::raceFaction($races);
        if ($faction === self::BOTH || !in_array($classes, [self::PALADIN, self::SHAMAN], true)) {
            return $faction;
        }
        $startedBy = $this->questie->field('Quest', $quest, QuestieDb::QUEST_STARTED_BY);
        $npcs = is_array($startedBy) ? (array) ($startedBy[array_is_list($startedBy) ? 0 : 1] ?? []) : [];
        $givers = 0;
        foreach ($npcs as $npc) {
            $givers |= is_int($npc) ? self::npcFaction($this->questie->field('Npc', $npc, QuestieDb::NPC_FRIENDLY)) : 0;
        }
        return $givers === self::BOTH ? self::BOTH : $faction;
    }

    /**
     * The raid bits of a quest that cannot be done without a raid, or 0. It asks for something that drops only
     * there (a Naxxramas token), starts from it (the Head of Onyxia), or follows a quest that does. A quest that
     * belongs to a raid but asks for none of its drops wants its reputation (the Zul'Gurub necklaces).
     *
     * @param array<int, true> $visiting
     */
    public function questRaids(int $quest, array $visiting): int
    {
        if (isset($visiting[$quest])) {
            return 0;
        }
        $visiting[$quest] = true;
        $q = $this->questie;
        $every = 0;
        $any = 0;
        foreach ($q->questItems($quest) as $item) {
            $raids = $this->itemRaids($item);
            if ($raids !== 0) {
                // The idols drop in both Ahn'Qiraj raids, the drape asked for with them in one: that one it is.
                $every = $any === 0 ? $raids : $every & $raids;
                $any |= $raids;
            }
        }
        if ($any !== 0) {
            return $every ?: self::lastRaid($any);
        }
        foreach ($q->intList('Quest', $quest, QuestieDb::QUEST_PRE_GROUP) as $pre) {
            $any |= $pre > 0 ? $this->questRaids($pre, $visiting) : 0;
        }
        $single = array_filter($q->intList('Quest', $quest, QuestieDb::QUEST_PRE_SINGLE), static fn (int $pre): bool => $pre > 0);
        $raids = array_map(fn (int $pre): int => $this->questRaids($pre, $visiting), $single);
        // Any one of these quests will do, so a raid counts only when there is no way round it.
        if ($raids !== [] && !in_array(0, $raids, true)) {
            $any |= array_reduce($raids, static fn (int $all, int $r): int => $all | $r, 0);
        }
        return $any !== 0 ? self::lastRaid($any) : self::QUEST_RAID_ZONES[$q->field('Quest', $quest, QuestieDb::QUEST_ZONE)] ?? 0;
    }

    /**
     * Of several raids a quest needs, the one that opened last: without it the rest do not help (Atiesh needs both
     * Ahn'Qiraj and Naxxramas). The addon reads several raid bits as "any of these will do".
     */
    private static function lastRaid(int $raids): int
    {
        foreach ([ItemRecord::F_RAID_NAXX, ItemRecord::F_RAID_AQ40, ItemRecord::F_RAID_AQ20, ItemRecord::F_RAID_ZG, ItemRecord::F_RAID_BWL] as $raid) {
            if (($raids & $raid) !== 0) {
                return $raid;
            }
        }
        return $raids;
    }

    /** The raid bits of an item that drops only in raids, or 0. */
    private function itemRaids(int $itemId): int
    {
        $q = $this->questie;
        $c = $this->cmangos;
        foreach (['world', 'container', 'vendor', 'fishing', 'pickpocket'] as $kind) {
            if ($c?->has($itemId, $kind)) {
                return 0;
            }
        }
        $npcs = $q->intList('Item', $itemId, QuestieDb::ITEM_NPC_DROPS) ?: ($c?->ids($itemId, 'npc') ?? []);
        $objects = $q->intList('Item', $itemId, QuestieDb::ITEM_OBJECT_DROPS) ?: ($c?->ids($itemId, 'object') ?? []);
        [$raids, $outside] = $this->raidsOf('Npc', $npcs, QuestieDb::NPC_ZONE);
        [$more, $elsewhere] = $this->raidsOf('Object', $objects, QuestieDb::OBJECT_ZONE);
        return $outside || $elsewhere ? 0 : $raids | $more;
    }

    /**
     * The quest's required level, raised by its prerequisites: all of preQuestGroup, any one of preQuestSingle.
     *
     * @param array<int, true> $visiting
     */
    public function questLevel(int $quest, array $visiting): int
    {
        if (isset($this->questLevelCache[$quest])) {
            return $this->questLevelCache[$quest];
        }
        $q = $this->questie;
        $own = $q->field('Quest', $quest, QuestieDb::QUEST_REQ_LEVEL);
        $level = is_int($own) ? $own : 0;
        if (isset($visiting[$quest])) {
            return $level;
        }
        $visiting[$quest] = true;
        foreach ($q->intList('Quest', $quest, QuestieDb::QUEST_PRE_GROUP) as $pre) {
            if ($pre > 0 && $q->has('Quest', $pre)) {
                $level = max($level, $this->questLevel($pre, $visiting));
            }
        }
        $single = [];
        foreach ($q->intList('Quest', $quest, QuestieDb::QUEST_PRE_SINGLE) as $pre) {
            if ($pre > 0 && $q->has('Quest', $pre)) {
                $single[] = $this->questLevel($pre, $visiting);
            }
        }
        if ($single !== []) {
            $level = max($level, min($single));
        }
        return $this->questLevelCache[$quest] = $level;
    }

    public static function raceFaction(int $mask): int
    {
        if ($mask === 0) {
            return self::BOTH;
        }
        $f = (($mask & self::ALLIANCE_RACES) ? self::ALLIANCE : 0) | (($mask & self::HORDE_RACES) ? self::HORDE : 0);
        return $f ?: self::BOTH;
    }

    public static function npcFaction(mixed $friendly): int
    {
        return match ($friendly) {
            'A' => self::ALLIANCE,
            'H' => self::HORDE,
            default => self::BOTH,
        };
    }

    private function isVendor(int $npc): bool
    {
        $flags = $npc > 0 ? $this->questie->field('Npc', $npc, QuestieDb::NPC_FLAGS) : null;
        return is_int($flags) && ($flags & QuestieDb::NPC_FLAG_VENDOR) !== 0;
    }

    /**
     * Names the first mob. When more than half of them are in one dungeon, that is the first of those: some of
     * Uldaman's mobs also stand outside its door.
     *
     * @param list<int> $npcs
     */
    private function dropLabel(array $npcs): string
    {
        if (count($npcs) === 1) {
            return 'Drop: ' . $this->npcWhere($npcs[0]);
        }
        $first = $npcs[0];
        $zones = array_filter(array_map($this->npcZone(...), $npcs), fn (?int $zone): bool => isset($this->questie->instanceZones[$zone ?? 0]));
        foreach (array_count_values($zones) as $zone => $count) {
            if ($count * 2 > count($npcs)) {
                $first = $npcs[array_search($zone, $zones, true)];
            }
        }
        return sprintf('Drop: %s and %d more', $this->npcWhere($first), count($npcs) - 1);
    }

    /** @param list<int> $npcs */
    private function vendorLabel(array $npcs): string
    {
        if (count($npcs) === 1) {
            return 'Vendor: ' . $this->npcWhere($npcs[0]);
        }
        return sprintf('Vendors: %s and %d more', $this->npcWhere($npcs[0]), count($npcs) - 1);
    }

    /** "Name (Zone)", or the name alone when QuestieDB has no zone for the NPC. */
    private function npcWhere(int $npc): string
    {
        $name = $this->name('Npc', $npc, QuestieDb::NPC_NAME) ?? "#$npc";
        $place = $this->zoneName($this->npcZone($npc));
        return $place !== null ? "$name ($place)" : $name;
    }

    private function npcZone(int $npc): ?int
    {
        $zone = self::UNPLACED_NPCS[$npc] ?? $this->questie->field('Npc', $npc, QuestieDb::NPC_ZONE);
        return is_int($zone) && $zone > 0 ? $zone : null;
    }

    private function zoneName(?int $zone): ?string
    {
        return $zone === null ? null : self::RAID_NAMES[self::RAID_ZONES[$zone] ?? 0] ?? self::ZONE_NAMES[$zone] ?? $this->questie->zoneNames[$zone] ?? null;
    }

    /** " (Dire Maul)" for a chest in a dungeon or raid. Elsewhere one kind of chest stands in many zones. */
    private function dungeonOf(int $object): string
    {
        $zone = $this->questie->field('Object', $object, QuestieDb::OBJECT_ZONE);
        return is_int($zone) && isset($this->questie->instanceZones[$zone]) ? ' (' . $this->zoneName($zone) . ')' : '';
    }

    private function name(string $kind, int $id, int $field): ?string
    {
        $v = $this->questie->field($kind, $id, $field);
        return is_string($v) && $v !== '' ? $v : null;
    }

    /**
     * A source. raids: the raid bits of the raids it is in (ItemRecord::F_RAID_*); outside: it can be had outside
     * the raids (a drop from a raid boss and from a mob in the open world has both). A source whose place is not
     * known has neither.
     *
     * @return array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool, raids:int, outside:bool}
     */
    private function source(int $kind, int $level, int $faction, int $classMask, string $label, int $raids, bool $specific, bool $outside = true): array
    {
        $raid = $raids !== 0;
        return compact('kind', 'level', 'faction', 'classMask', 'label', 'raid', 'specific', 'raids', 'outside');
    }

    /**
     * The raids a set of NPCs or objects stand in, and whether any stands outside them. World bosses count as a
     * raid of their own. One with no known zone says nothing either way.
     *
     * @param list<int> $ids
     * @return array{0:int, 1:bool}
     */
    private function raidsOf(string $kind, array $ids, int $zoneField): array
    {
        $raids = 0;
        $outside = false;
        foreach ($ids as $id) {
            if ($kind === 'Npc' && in_array($id, self::WORLD_BOSS_NPCS, true)) {
                $raids |= ItemRecord::F_RAID_WORLD;
                continue;
            }
            $zone = $kind === 'Npc' ? $this->npcZone($id) : $this->questie->field($kind, $id, $zoneField);
            if (!is_int($zone) || $zone <= 0) {
                continue;
            }
            $bit = self::RAID_ZONES[$zone] ?? 0;
            $raids |= $bit;
            $outside = $outside || $bit === 0;
        }
        return [$raids, $outside];
    }

    /** @param list<array<string, mixed>> $list */
    private function hasKind(array $list, int $kind): bool
    {
        foreach ($list as $s) {
            if ($s['kind'] === $kind) {
                return true;
            }
        }
        return false;
    }

    /**
     * @param list<array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool}> $list
     * @return list<array{kind:int, level:int, faction:int, classMask:int, label:string, raid:bool, specific:bool}>
     */
    private function dedupe(array $list): array
    {
        $seen = [];
        $out = [];
        foreach ($list as $s) {
            $key = $s['kind'] . '|' . $s['label'] . '|' . $s['level'] . '|' . $s['faction'];
            if (!isset($seen[$key])) {
                $seen[$key] = true;
                $out[] = $s;
            }
        }
        return $out;
    }
}
