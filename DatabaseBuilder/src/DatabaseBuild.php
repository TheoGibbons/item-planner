<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Sources\ItemSources;

/** Turns the harvest, the game tables and the source data into the rows of the item database. */
final class DatabaseBuild
{
    /** @var array<int, array<string, mixed>> item ID => row (ItemRecord::FIELDS) */
    public array $rows = [];

    /** @var array<string, int> */
    public array $dropped = [];

    /** @var array<string, int> unknown GetItemStats key => count */
    public array $unknownStats = [];

    /** @var array<string, int> unparsed effect line => count */
    public array $unparsed = [];

    /** @var array<string, int> */
    public array $counts = [];

    /** @var array<int, int> */
    public array $gaps = [];

    /** @var array<string, int> pool key => pool index */
    public array $pools = [];

    /** @var array<int, true> */
    public array $usedBonuses = [];

    /** @var array<int, true> */
    public array $usedItemLevels = [];

    /** @var array<int, list<string>> item ID => every source as a tooltip line, for items with two or more */
    public array $details = [];

    public function __construct(
        private readonly GameData $g,
        private readonly Suffixes $suffixes,
        private readonly Harvest $harvest,
        private readonly ItemSources $sources,
    ) {
    }

    public function run(): void
    {
        $prepared = [];
        foreach ($this->harvest->items() as $id => $rec) {
            $id = (int) $id;
            $this->count('harvested');
            if (!$this->g->isGear($id)) {
                $this->count('not gear');
                continue;
            }
            $info = is_array($rec['info'] ?? null) ? $rec['info'] : [];
            $name = (string) ($info['name'] ?? '');
            if ($name === '') {
                $this->count('no name');
                continue;
            }
            if (($rule = ItemRecord::junkRule($name)) !== null) {
                $this->dropped[$rule] = ($this->dropped[$rule] ?? 0) + 1;
                continue;
            }
            $prepared[$id] = $this->prepare($id, $rec, $info);
        }

        $copies = ItemRecord::lowLevelCopies(array_map(
            static fn (array $p): array => ['name' => $p['name'], 'reqLevel' => $p['reqLevel']], $prepared));
        if ($copies !== []) {
            $this->dropped['low-level copy of a level 60 item'] = count($copies);
            $prepared = array_diff_key($prepared, $copies);
        }

        $setInfo = [];
        foreach ($prepared as $id => $p) {
            $setInfo[$id] = ['itemSet' => $this->g->sparse[$id]['itemSet'] ?? 0, 'classMask' => $p['classMask']];
        }
        foreach (ItemRecord::setClasses($setInfo) as $id => $mask) {
            $prepared[$id]['classMask'] = $mask;
            $this->count('class taken from the item\'s set');
        }

        $this->gaps = Availability::measureGaps(array_map(static fn (array $p): array => [
            'itemLevel' => $p['itemLevel'], 'reqLevel' => $p['reqLevel'], 'quality' => $p['quality'],
            'known' => $p['sources'] !== [],
        ], $prepared));
        $availability = new Availability($this->gaps);

        foreach ($prepared as $id => $p) {
            $a = $availability->compute($p['reqLevel'], $p['itemLevel'], $p['quality'], $p['classMask'], $p['sources'], $p['random'],
                ($p['flags'] & ItemRecord::F_BOE) !== 0, $p['skillRank']);
            $flags = $p['flags'];
            $flags |= $a['estimated'] ? ItemRecord::F_ESTIMATED : 0;
            $flags |= $a['known'] ? ItemRecord::F_KNOWN : 0;
            $flags |= $a['raid'] ? ItemRecord::F_RAID : 0;
            $flags |= $a['raids'];
            $this->rows[$id] = [
                'name' => $p['name'],
                'quality' => $p['quality'],
                'itemLevel' => $p['itemLevel'],
                'reqLevel' => $p['reqLevel'],
                'availableFrom' => $a['availableFrom'],
                'invType' => $p['invType'],
                'classID' => $p['classID'],
                'subclassID' => $p['subclassID'],
                'stats' => $p['stats'],
                'pool' => $p['pool'],
                'flags' => $flags,
                'kinds' => $a['kinds'],
                'faction' => $a['faction'],
                'classMask' => $a['classMask'],
                'label' => $a['label'],
            ];
            if ($a['details'] !== []) {
                $this->details[$id] = $a['details'];
            }
            $this->count($a['known'] ? 'known obtainable' : 'no known source');
            if ($a['estimated']) {
                $this->count('level estimated');
            }
            if ($a['availableFrom'] > $p['reqLevel'] && !$a['estimated']) {
                $this->count('level raised by a source');
            }
            if ($p['skillRank'] > 0 && $a['availableFrom'] === Availability::skillLevel($p['skillRank']) && $a['availableFrom'] > $p['reqLevel']) {
                $this->count('level from the profession skill needed');
            }
            if ($a['faction'] !== ItemSources::BOTH) {
                $this->count('one faction only');
            }
        }
        ksort($this->rows);
        ksort($this->details);
    }

    /**
     * @param array<string, mixed> $rec
     * @param array<string, mixed> $info
     * @return array<string, mixed>
     */
    private function prepare(int $id, array $rec, array $info): array
    {
        $tip = TooltipParser::parse(Harvest::tooltipLines($rec));
        $unknown = [];
        $stats = Stats::fromGame(is_array($rec['stats'] ?? null) ? $rec['stats'] : [], $unknown);
        foreach ($unknown as $key) {
            $this->unknownStats[$key] = ($this->unknownStats[$key] ?? 0) + 1;
        }
        // A percent line the game also reports as a rating is already in $stats; otherwise it is kept, unscored.
        $unscored = $tip['unscored'];
        foreach ($tip['percent'] as $p) {
            $covered = false;
            foreach (Stats::PERCENT_COVERED_BY[$p['stat']] ?? [] as $rating) {
                $covered = $covered || isset($stats[$rating]);
            }
            if (!$covered) {
                $stats[$p['stat']] = ($stats[$p['stat']] ?? 0) + $p['value'];
                $unscored[] = $p['line'];
            }
        }
        foreach ($tip['effectStats'] + $tip['plainStats'] as $stat => $value) {
            if (!isset($stats[$stat])) {
                $stats[$stat] = $value;
            }
        }
        foreach ($tip['weapon'] as $stat => $value) {
            if (!isset($stats[$stat])) {
                $stats[$stat] = $value;
            }
        }
        // A shield's own block counts as block value, with any "Increases the block value of your shield" on
        // top. shieldblock keeps the shield's own part, which the game's stat list leaves out, so the addon can
        // still compare the rest with the game's number (Stats.GameValue in the addon).
        if ($tip['shieldBlock'] > 0) {
            $stats['blockvalue'] = ($stats['blockvalue'] ?? 0) + $tip['shieldBlock'];
            $stats[Stats::SHIELD_BLOCK] = $tip['shieldBlock'];
            $this->count('shields with their own block');
        }
        ksort($stats);
        foreach ($unscored as $line) {
            $generic = preg_replace('/\d+(?:[.,]\d+)?/', 'N', $line) ?? $line;
            $this->unparsed[$generic] = ($this->unparsed[$generic] ?? 0) + 1;
        }

        $flags = 0;
        $flags |= $unscored !== [] ? ItemRecord::F_UNSCORED : 0;
        $flags |= $tip['unique'] ? ItemRecord::F_UNIQUE : 0;
        $flags |= $tip['uniqueEquipped'] ? ItemRecord::F_UNIQUE_EQUIPPED : 0;
        $bind = (int) ($info['bindType'] ?? 0);
        if ($bind === 0 && $tip['bind'] !== null) {
            $bind = ['pickup' => 1, 'equip' => 2, 'use' => 3, 'quest' => 4][$tip['bind']];
        }
        $flags |= match ($bind) {
            1, 4 => ItemRecord::F_BOP,
            2 => ItemRecord::F_BOE,
            3 => ItemRecord::F_BOU,
            default => 0,
        };
        // "Engineering (150)": the highest skill the item asks for.
        $skillRank = 0;
        foreach ($tip['requirements'] as $req) {
            $flags |= match ($req['kind']) {
                'pvp' => ItemRecord::F_REQ_PVP,
                'rep' => ItemRecord::F_REQ_REP,
                'prof' => ItemRecord::F_REQ_PROF,
                default => ItemRecord::F_REQ_OTHER,
            };
            if ($req['kind'] === 'prof' && preg_match('/\((\d+)\)$/', $req['text'], $m) === 1) {
                $skillRank = max($skillRank, (int) $m[1]);
            }
        }

        $random = $this->suffixes->isRandomSuffix($id);
        $pool = 0;
        $itemLevel = (int) ($info['itemLevel'] ?? 0);
        if ($random) {
            $flags |= ItemRecord::F_RANDOM_SUFFIX;
            $bonuses = $this->suffixes->namedStatBonuses($this->suffixes->poolForItem($id)['bonuses']);
            $key = implode(',', $bonuses);
            $pool = $this->pools[$key] ??= count($this->pools) + 1;
            foreach ($bonuses as $b) {
                $this->usedBonuses[$b] = true;
            }
            $this->usedItemLevels[$itemLevel] = true;
        }

        $reqLevel = (int) ($info['minLevel'] ?? 0);
        if ($reqLevel === 0 && $tip['reqLevel'] !== null) {
            $reqLevel = $tip['reqLevel'];
        }

        return [
            'name' => (string) $info['name'],
            'quality' => (int) ($info['quality'] ?? 0),
            'itemLevel' => $itemLevel,
            'reqLevel' => $reqLevel,
            'invType' => $this->g->items[$id]['invType'],
            'classID' => (int) ($info['classID'] ?? $this->g->items[$id]['class']),
            'subclassID' => (int) ($info['subclassID'] ?? $this->g->items[$id]['subclass']),
            'stats' => $stats,
            'pool' => $pool,
            'flags' => $flags,
            'classMask' => $tip['classMask'],
            'skillRank' => $skillRank,
            'random' => $random,
            'sources' => $this->sources->sources($id),
        ];
    }

    private function count(string $what): void
    {
        $this->counts[$what] = ($this->counts[$what] ?? 0) + 1;
    }
}
