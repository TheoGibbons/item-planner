<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/** The client tables for one game build, as downloaded from wago.tools. */
final class GameData
{
    /** Inventory types that are not gear: none, bag, tabard, ammo, quiver. */
    public const NON_GEAR = [0, 18, 19, 24, 27];

    public const TABLES = ['Item', 'ItemSparse', 'ItemXBonusTree', 'ItemBonusTreeNode', 'ItemBonus', 'ItemNameDescription', 'RandPropPoints'];

    /** @var array<int, array{class:int, subclass:int, invType:int, icon:int}> every item ID */
    public array $items = [];

    /** @var array<int, array<string, mixed>> the subset of ItemSparse the builder uses (incomplete: cross-checks only) */
    public array $sparse = [];

    /** @var array<int, array<string, list<int>>> item level => quality column => 5 budgets */
    public array $budgets = [];

    /** @var array<int, int> item ID => bonus tree ID */
    public array $treeOfItem = [];

    /** @var array<int, list<array{context:int, childTree:int, childList:int}>> parent tree => nodes */
    public array $treeNodes = [];

    /** @var array<int, list<array{type:int, v:list<int>, order:int}>> bonus list ID => rows */
    public array $bonusRows = [];

    /** @var array<int, string> ItemNameDescription ID => text */
    public array $nameDescriptions = [];

    public function __construct(public readonly string $build, public readonly string $sourceDir)
    {
    }

    public static function load(string $sourceRoot, string $build): self
    {
        $dir = rtrim($sourceRoot, '/\\') . DIRECTORY_SEPARATOR . $build;
        foreach (self::TABLES as $table) {
            if (!is_file(Csv::tablePath($dir, $table, $build))) {
                throw new BuildError("Missing table $table for build $build. Download it from https://wago.tools/db2/$table/csv?build=$build into $dir");
            }
        }
        $g = new self($build, $dir);

        foreach (Csv::rows(Csv::tablePath($dir, 'Item', $build)) as $r) {
            $g->items[(int) $r['ID']] = [
                'class' => (int) $r['ClassID'],
                'subclass' => (int) $r['SubclassID'],
                'invType' => (int) $r['InventoryType'],
                'icon' => (int) $r['IconFileDataID'],
            ];
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'ItemSparse', $build)) as $r) {
            $codes = [];
            for ($n = 0; $n < 10; $n++) {
                $code = (int) $r["StatModifier_bonusStat_$n"];
                $share = (int) $r["StatPercentEditor_$n"];
                if ($code >= 0 && $share !== 0) {
                    $codes[$code] = ($codes[$code] ?? 0) + $share;
                }
            }
            $g->sparse[(int) $r['ID']] = [
                'name' => $r['Display_lang'],
                'itemLevel' => (int) $r['ItemLevel'],
                'reqLevel' => (int) $r['RequiredLevel'],
                'quality' => (int) $r['OverallQualityID'],
                'invType' => (int) $r['InventoryType'],
                'allowableClass' => (int) $r['AllowableClass'],
                'bonding' => (int) $r['Bonding'],
                'maxCount' => (int) $r['MaxCount'],
                'flags0' => (int) $r['Flags_0'],
                'minFactionID' => (int) $r['MinFactionID'],
                'requiredPVPRank' => (int) $r['RequiredPVPRank'],
                'requiredSkill' => (int) $r['RequiredSkill'],
                'requiredSkillRank' => (int) $r['RequiredSkillRank'],
                'itemSet' => (int) $r['ItemSet'],
                'statShares' => $codes,
            ];
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'RandPropPoints', $build)) as $r) {
            $row = [];
            foreach (['Good', 'Superior', 'Epic'] as $q) {
                $row[$q] = [];
                for ($n = 0; $n < 5; $n++) {
                    $row[$q][] = (int) $r["{$q}_$n"];
                }
            }
            $g->budgets[(int) $r['ID']] = $row;
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'ItemXBonusTree', $build)) as $r) {
            $g->treeOfItem[(int) $r['ItemID']] = (int) $r['ItemBonusTreeID'];
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'ItemBonusTreeNode', $build)) as $r) {
            $g->treeNodes[(int) $r['ParentItemBonusTreeID']][] = [
                'context' => (int) $r['ItemContext'],
                'childTree' => (int) $r['ChildItemBonusTreeID'],
                'childList' => (int) $r['ChildItemBonusListID'],
            ];
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'ItemBonus', $build)) as $r) {
            $g->bonusRows[(int) $r['ParentItemBonusListID']][] = [
                'type' => (int) $r['Type'],
                'v' => [(int) $r['Value_0'], (int) $r['Value_1'], (int) $r['Value_2'], (int) $r['Value_3']],
                'order' => (int) $r['OrderIndex'],
            ];
        }

        foreach (Csv::rows(Csv::tablePath($dir, 'ItemNameDescription', $build)) as $r) {
            $g->nameDescriptions[(int) $r['ID']] = $r['Description_lang'];
        }

        return $g;
    }

    /** @return list<int> every gear item ID, ascending */
    public function gearIds(): array
    {
        $out = [];
        foreach ($this->items as $id => $item) {
            if (!in_array($item['invType'], self::NON_GEAR, true)) {
                $out[] = $id;
            }
        }
        sort($out);
        return $out;
    }

    public function isGear(int $id): bool
    {
        return isset($this->items[$id]) && !in_array($this->items[$id]['invType'], self::NON_GEAR, true);
    }

    /** Finds the newest build folder under Source/. */
    public static function newestBuild(string $sourceRoot): string
    {
        $builds = [];
        foreach (glob(rtrim($sourceRoot, '/\\') . '/*', GLOB_ONLYDIR) ?: [] as $dir) {
            $name = basename($dir);
            if (preg_match('/^\d+\.\d+\.\d+\.\d+$/', $name)) {
                $builds[] = $name;
            }
        }
        if ($builds === []) {
            throw new BuildError("No build folders in $sourceRoot. See README.md, step 2.");
        }
        usort($builds, 'version_compare');
        return end($builds);
    }
}
