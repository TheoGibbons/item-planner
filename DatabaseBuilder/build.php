<?php

declare(strict_types=1);

/*
 * ItemPlanner database builder. Run from this folder:
 *
 *   php build.php harvest-list      write the item list the in-game harvest asks for
 *   php build.php import-harvest    copy the harvest's saved file from the game folder
 *   php build.php import-cmangos    read the old items' loot from a CMaNGOS dump (--from=<.sql.gz>)
 *   php build.php check-formula     compare the suffix formula with the harvested variants
 *   php build.php sources-report    offline report on item sources (no harvest needed)
 *   php build.php build             write Addon/ItemPlanner_Data from everything above
 *   php build.php test              run the builder's tests
 *
 * Options: --build=<game build> (default: newest folder in Source/), --addons=<AddOns folder>,
 * --wtf=<WTF\Account folder>, --from=<harvest file or CMaNGOS dump>, --out=<folder>, --allow-unknown-stats.
 * See README.md for the full rebuild steps.
 */

namespace ItemPlanner\Builder;

// Show every problem: this PHP install hides errors by default, which made failures silent.
error_reporting(E_ALL);
ini_set('display_errors', 'stderr');
set_error_handler(static function (int $level, string $message, string $file, int $line): bool {
    throw new \ErrorException($message, 0, $level, $file, $line);
});

use ItemPlanner\Builder\Sources\Cmangos;
use ItemPlanner\Builder\Sources\ItemSources;
use ItemPlanner\Builder\Sources\QuestieDb;
use ItemPlanner\Builder\Sources\Recipes;

spl_autoload_register(static function (string $class): void {
    $prefix = 'ItemPlanner\\Builder\\';
    if (str_starts_with($class, $prefix)) {
        $file = __DIR__ . '/src/' . str_replace('\\', '/', substr($class, strlen($prefix))) . '.php';
        if (is_file($file)) {
            require $file;
        }
    }
});

const ROOT = __DIR__;
const CMANGOS_FILE = ROOT . '/Cmangos/sources.csv';
const CMANGOS_MORE = ROOT . '/Cmangos/more.csv';
const DEFAULT_GAME = 'C:/World of Warcraft/_forever_';

final class Cli
{
    private const QUALITY_NAMES = [0 => 'poor', 1 => 'common', 2 => 'uncommon', 3 => 'rare', 4 => 'epic', 5 => 'legendary', 6 => 'artifact'];

    /** @var array<string, string|true> */
    private array $opt = [];

    /** @param list<string> $argv */
    public function __construct(private readonly array $argv)
    {
        foreach (array_slice($argv, 2) as $arg) {
            if (preg_match('/^--([a-z-]+)(?:=(.*))?$/', $arg, $m) === 1) {
                $this->opt[$m[1]] = $m[2] ?? true;
            } else {
                throw new BuildError("Unknown argument: $arg");
            }
        }
    }

    public function run(): int
    {
        $command = $this->argv[1] ?? 'help';
        return match ($command) {
            'harvest-list' => $this->harvestList(),
            'import-harvest' => $this->importHarvest(),
            'import-cmangos' => $this->importCmangos(),
            'check-formula' => $this->checkFormula(),
            'sources-report' => $this->sourcesReport(),
            'build' => $this->build(),
            'test' => $this->test(),
            default => $this->help(),
        };
    }

    private function help(): int
    {
        $lines = file(__FILE__) ?: [];
        echo implode('', array_slice($lines, 4, 14));
        return 0;
    }

    private function buildId(): string
    {
        $b = $this->opt['build'] ?? null;
        return is_string($b) ? $b : GameData::newestBuild(ROOT . '/Source');
    }

    private function addonsDir(): string
    {
        $a = $this->opt['addons'] ?? null;
        return is_string($a) ? $a : DEFAULT_GAME . '/Interface/AddOns';
    }

    private function game(): GameData
    {
        $build = $this->buildId();
        $this->say("Reading game tables for $build");
        return GameData::load(ROOT . '/Source', $build);
    }

    private function harvestPath(string $build): string
    {
        $from = $this->opt['from'] ?? null;
        if (is_string($from)) {
            return $from;
        }
        $path = ROOT . "/Harvest/$build/ItemPlannerHarvest.lua";
        if (!is_file($path)) {
            $others = array_map(fn($p) => basename(dirname($p)), glob(ROOT . '/Harvest/*/ItemPlannerHarvest.lua') ?: []);
            if ($others !== []) {
                throw new BuildError("The game tables are for build $build, but the harvest was made on build "
                    . implode(', ', $others) . ": the game has been patched since the tables were downloaded.\n"
                    . 'Download the tables for the new build (README.md, step 2) and build again. For a quick test with '
                    . "the old tables, pass --from=Harvest/{$others[0]}/ItemPlannerHarvest.lua.");
            }
        }
        return $path;
    }

    private function harvestList(): int
    {
        $g = $this->game();
        // Item qualities from the newest earlier harvest, if there is one, so the suffix checks cover every
        // quality column. Without one the list still works; it just leans on ItemSparse.
        $qualities = [];
        $earlier = glob(ROOT . '/Harvest/*/ItemPlannerHarvest.lua') ?: [];
        usort($earlier, static fn (string $a, string $b): int => version_compare(basename(dirname($a)), basename(dirname($b))));
        if ($earlier !== []) {
            $newest = end($earlier);
            $this->say('Reading item qualities from ' . $this->rel($newest));
            foreach (Harvest::load($newest)->items() as $id => $rec) {
                if (is_int($rec['info']['quality'] ?? null)) {
                    $qualities[(int) $id] = $rec['info']['quality'];
                }
            }
        }
        $list = new HarvestList($g, new Suffixes($g), $qualities);
        $path = ROOT . '/HarvestAddon/ItemPlannerHarvest/HarvestList.lua';
        $n = $list->write($path);
        $this->say(sprintf('Wrote %s: slice %d items, full %d items, %d suffix variants on %d items.',
            $this->rel($path), $n['slice'], $n['full'], $n['variants'], $n['variantItems']));
        $this->say('Next: in game, /iph start slice (or full). See README.md, step 5.');
        return 0;
    }

    private function importHarvest(): int
    {
        $from = $this->opt['from'] ?? null;
        if (is_string($from)) {
            $source = $from;
        } else {
            $wtf = is_string($this->opt['wtf'] ?? null) ? $this->opt['wtf'] : DEFAULT_GAME . '/WTF/Account';
            $found = glob(rtrim($wtf, '/\\') . '/*/SavedVariables/ItemPlannerHarvest.lua') ?: [];
            if ($found === []) {
                throw new BuildError("No ItemPlannerHarvest.lua under $wtf. Run the harvest and /reload first, or pass --from=<file>.");
            }
            if (count($found) > 1) {
                throw new BuildError("Several accounts have a harvest file; pass --from=<file>:\n  " . implode("\n  ", $found));
            }
            $source = $found[0];
        }
        $harvest = Harvest::load($source);
        $build = $harvest->build() !== '' ? $harvest->build() : $this->buildId();
        $target = ROOT . "/Harvest/$build/ItemPlannerHarvest.lua";
        if (!is_dir(dirname($target))) {
            mkdir(dirname($target), 0777, true);
        }
        if (!copy($source, $target)) {
            throw new BuildError("Cannot copy $source to $target");
        }
        $this->say('Copied the harvest to ' . $this->rel($target));
        foreach ($harvest->chars as $key => $char) {
            $timing = is_array($char['timing'] ?? null) ? $char['timing'] : [];
            $this->say(sprintf('  %s (level %s): %d items, %d variants, %d never answered, list "%s"%s',
                $key, (string) ($char['level'] ?? '?'), count($harvest->items($key)), count($harvest->variants($key)),
                count($harvest->missing($key)), (string) ($char['list'] ?? '?'),
                isset($timing['seconds']) && $timing['seconds'] > 0
                    ? sprintf(', %.1f items a second', count($harvest->items($key)) / max(1, (float) $timing['seconds'])) : ''));
        }
        return 0;
    }

    private function checkFormula(): int
    {
        $g = $this->game();
        $harvest = Harvest::load($this->harvestPath($g->build));
        $r = (new FormulaCheck($g, new Suffixes($g), $harvest))->run();
        foreach ($this->formulaLines($r) as $line) {
            $this->say($line);
        }
        return $r['failures'] === [] ? 0 : 1;
    }

    /** @param array<string, mixed> $r */
    private function formulaLines(array $r): array
    {
        $out = [sprintf('Formula check: %d variants checked, %d passed, %d failed, %d skipped (no base item or no stats).',
            $r['checked'], $r['passed'], count($r['failures']), $r['skipped'])];
        foreach ($r['byIndexQuality'] as $cell => [$pass, $total]) {
            [$index, $quality] = explode('|', $cell);
            $out[] = sprintf('  slot index %s, %s: %d of %d passed', $index, $quality, $pass, $total);
        }
        foreach ($r['mapping'] as $hint => $n) {
            $out[] = "  hint: $hint ($n times)";
        }
        foreach (array_slice($r['failures'], 0, 25) as $f) {
            $out[] = "  FAIL $f";
        }
        if (count($r['failures']) > 25) {
            $out[] = sprintf('  ... and %d more', count($r['failures']) - 25);
        }
        return $out;
    }

    private function sources(GameData $g): array
    {
        $this->say('Reading QuestieDB, CMaNGOS\'s loot and the game\'s recipes');
        $questie = QuestieDb::load($this->addonsDir());
        $cmangos = Cmangos::load(CMANGOS_FILE, CMANGOS_MORE);
        if ($cmangos === null) {
            $this->say('  (' . $this->rel(CMANGOS_FILE) . ' not found; continuing without it: most raid loot and world drops lose their source)');
        }
        $recipes = Recipes::load($g);
        if ($recipes === null) {
            $this->say('  (SkillLineAbility or SpellEffect not downloaded; crafted items get no source)');
        }
        return [$questie, $cmangos, new ItemSources($questie, $cmangos, $recipes), $recipes];
    }

    private function importCmangos(): int
    {
        $from = $this->opt['from'] ?? null;
        if (!is_string($from)) {
            throw new BuildError("Download ClassicDB_*.sql.gz from https://github.com/cmangos/classic-db/tree/master/Full_DB,\n"
                . 'then: php build.php import-cmangos --from=<the file>');
        }
        $items = (new CmangosImport())->run(CmangosImport::lines($from));
        $version = preg_match('/_(z\d+)\.sql/', basename($from), $m) === 1 ? $m[1] : basename($from);
        Cmangos::write(CMANGOS_FILE, $items, $version);
        $this->say(sprintf('%d pieces of gear with a source, from %s. Saved to %s', count($items), $version, $this->rel(CMANGOS_FILE)));
        return 0;
    }

    private function sourcesReport(): int
    {
        $g = $this->game();
        [$questie, , $sources] = $this->sources($g);
        $lines = (new SourcesReport($g, new Suffixes($g), $sources, $questie))->run();
        $path = ROOT . "/Reports/sources-{$g->build}.txt";
        $this->writeReport($path, $lines);
        foreach ($lines as $line) {
            echo $line, "\n";
        }
        $this->say('Saved to ' . $this->rel($path));
        return 0;
    }

    private function build(): int
    {
        $started = microtime(true);
        $g = $this->game();
        $suffixes = new Suffixes($g);
        $harvestPath = $this->harvestPath($g->build);
        $this->say('Reading the harvest ' . $this->rel($harvestPath));
        $harvest = Harvest::load($harvestPath);
        if ($harvest->build() !== '' && $harvest->build() !== $g->build) {
            $this->say("WARNING: the harvest was made on game build {$harvest->build()}, the tables are for {$g->build}.");
        }
        [$questie, $cmangos, $sources, $recipes] = $this->sources($g);

        $formula = (new FormulaCheck($g, $suffixes, $harvest))->run();
        $db = new DatabaseBuild($g, $suffixes, $harvest, $sources);
        $this->say('Building items');
        $db->run();
        $this->say('Reading the enchants');
        $enchants = Enchants::load($g);

        if ($db->unknownStats !== [] && !isset($this->opt['allow-unknown-stats'])) {
            $list = [];
            foreach ($db->unknownStats as $k => $n) {
                $list[] = "$k ($n items)";
            }
            throw new BuildError("The game reported stat names the builder does not know:\n  " . implode("\n  ", $list)
                . "\nAdd them to src/Stats.php (GAME_KEYS), then build again. --allow-unknown-stats skips them.");
        }

        $char = $harvest->char();
        $meta = [
            'build' => $g->build,
            'generated' => gmdate('Y-m-d H:i') . ' UTC',
            'harvestList' => (string) ($char['list'] ?? ''),
            'questieDB' => $questie->version,
            'cmangos' => $cmangos?->version ?? 'none',
            'itemCount' => count($db->rows),
        ];
        // --out=<dir> writes the data and the report there instead (used by the addon's tests).
        $out = is_string($this->opt['out'] ?? null) ? rtrim($this->opt['out'], '/\\') : null;
        $dataAddon = $out !== null ? "$out/ItemPlanner_Data" : dirname(ROOT) . '/Addon/ItemPlanner_Data';
        // Read before the writer replaces it, for the report's changes since the last build.
        $changes = BuildComparison::lines(BuildComparison::readPrevious("$dataAddon/Data"), $db->rows, $g->build);
        $files = (new DataWriter($dataAddon))->write($g, $suffixes, $db, $meta, $enchants);

        $lines = $this->buildReport($g, $harvest, $db, $formula, $files, $meta, microtime(true) - $started, $enchants, $sources, $recipes, $changes);
        $path = $out !== null ? "$out/build-report.txt" : ROOT . "/Reports/build-{$g->build}.txt";
        $this->writeReport($path, $lines);
        foreach ($lines as $line) {
            echo $line, "\n";
        }
        $this->say('Saved the report to ' . $this->rel($path));
        return 0;
    }

    /**
     * @param array<string, mixed> $formula
     * @param array<string, int> $files
     * @param array<string, mixed> $meta
     * @return list<string>
     */
    private function buildReport(GameData $g, Harvest $harvest, DatabaseBuild $db, array $formula, array $files, array $meta, float $seconds, Enchants $enchants,
        ItemSources $sources, ?Recipes $recipes, array $changes): array
    {
        $out = ["Build report for game build {$g->build}, {$meta['generated']}", ''];
        $out[] = sprintf('Harvest: character %s, list "%s", %d items, %d variants, %d never answered.',
            $harvest->primary, $meta['harvestList'], count($harvest->items()), count($harvest->variants()), count($harvest->missing()));
        $out[] = "Sources: QuestieDB {$meta['questieDB']}, CMaNGOS {$meta['cmangos']}.";
        $out[] = '';
        $out[] = 'Counts:';
        ksort($db->counts);
        foreach ($db->counts as $k => $n) {
            $out[] = sprintf('  %-26s %6d', $k, $n);
        }
        $out[] = 'Dropped as unused items:';
        foreach ($db->dropped as $rule => $n) {
            $out[] = sprintf('  %-26s %6d', $rule, $n);
        }
        $out[] = '';
        $out[] = 'Per slot (items / known obtainable / estimated level):';
        $per = [];
        foreach ($db->rows as $row) {
            $slot = ItemRecord::slotFile($row['invType']) ?? '?';
            $per[$slot] ??= [0, 0, 0];
            $per[$slot][0]++;
            $per[$slot][1] += ($row['flags'] & ItemRecord::F_KNOWN) ? 1 : 0;
            $per[$slot][2] += ($row['flags'] & ItemRecord::F_ESTIMATED) ? 1 : 0;
        }
        foreach (array_keys(ItemRecord::SLOT_FILES) as $slot) {
            if (isset($per[$slot])) {
                $out[] = sprintf('  %-10s %6d %6d %6d', $slot, ...$per[$slot]);
            }
        }
        $out[] = '';
        $out[] = 'Per quality (items / known obtainable):';
        $byQuality = [];
        foreach ($db->rows as $row) {
            $byQuality[$row['quality']] ??= [0, 0];
            $byQuality[$row['quality']][0]++;
            $byQuality[$row['quality']][1] += ($row['flags'] & ItemRecord::F_KNOWN) ? 1 : 0;
        }
        ksort($byQuality);
        foreach ($byQuality as $quality => [$n, $known]) {
            $out[] = sprintf('  %-10s %6d %6d', self::QUALITY_NAMES[$quality] ?? "quality $quality", $n, $known);
        }
        $out[] = 'Per source kind (items with it / items with it alone):';
        foreach (ItemSources::KIND_NAMES as $bit => $name) {
            $with = $alone = 0;
            foreach ($db->rows as $row) {
                if ($row['kinds'] & $bit) {
                    $with++;
                    $alone += $row['kinds'] === $bit ? 1 : 0;
                }
            }
            $out[] = sprintf('  %-10s %6d %6d', $name, $with, $alone);
        }
        $out[] = '';
        if ($recipes === null) {
            $out[] = 'Crafted items from the game\'s recipes: left out, SkillLineAbility or SpellEffect is missing.';
        } else {
            $made = array_intersect_key($sources->fromRecipes, $db->rows);
            $out[] = sprintf('Crafted items from the game\'s recipes: %d shipped items, %d of them with no other source.', count($made), count(array_filter($made)));
            $season = array_intersect_key($recipes->seasonOnly, $db->rows);
            $out[] = sprintf('  Made only by Season of Discovery recipes, so not counted as crafted (%d shipped):', count($season));
            foreach (array_keys($season) as $id) {
                $out[] = sprintf('    %d %s%s', $id, $db->rows[$id]['name'], ($db->rows[$id]['flags'] & ItemRecord::F_KNOWN) ? '' : ' (no other source)');
            }
            $patternDrops = array_intersect_key($sources->patternDrops, $db->rows);
            $out[] = sprintf('  QuestieDB\'s drops left out as its pattern\'s, which every one of those creatures drops (%d shipped):', count($patternDrops));
            foreach ($patternDrops as $id => $npcs) {
                $out[] = sprintf('    %d %s (%d %s)', $id, $db->rows[$id]['name'], count($npcs), count($npcs) === 1 ? 'creature' : 'creatures');
            }
        }
        $out[] = '';
        $out[] = 'Level gap (item level minus required level) per quality, used for estimates: ' . json_encode($db->gaps);
        $out[] = '';
        $out = array_merge($out, $this->formulaLines($formula));
        $out[] = '';
        if ($db->unknownStats !== []) {
            $out[] = 'Unknown stat names (skipped): ' . json_encode($db->unknownStats);
        }
        arsort($db->unparsed);
        $out[] = sprintf('Effect lines not turned into stats (%d kinds; top 30):', count($db->unparsed));
        foreach (array_slice($db->unparsed, 0, 30, true) as $line => $n) {
            $out[] = sprintf('  %5d  %s', $n, $line);
        }
        $out[] = '';
        $out[] = 'Enchants:';
        ksort($enchants->counts);
        foreach ($enchants->counts as $k => $n) {
            $out[] = sprintf('  %-40s %6d', $k, $n);
        }
        if (!$enchants->itemsRead) {
            $out[] = '  Enchants from items (Arcanums, armour kits, scopes, Zul\'Gurub and Argent Dawn enchants) are left out:';
            $out[] = '  the ItemXItemEffect table is missing. Download it as in step 2 of the README.';
        }
        arsort($enchants->unscored);
        $out[] = '  Effects the power does not count (enchants with each): ' . json_encode($enchants->unscored);
        if ($enchants->textDiffers !== []) {
            $out[] = '  Enchants whose text and spell disagree (the stats are the spell\'s; check one in game):';
            foreach ($enchants->textDiffers as $id => $what) {
                $out[] = "    $id: $what";
            }
        }
        $out[] = '';
        $out = array_merge($out, $changes);
        $out[] = '';
        $out[] = 'Files written to Addon/ItemPlanner_Data:';
        foreach ($files as $f => $bytes) {
            $out[] = sprintf('  %-24s %9s bytes', $f, number_format($bytes));
        }
        $out[] = sprintf('Total %s bytes. Build took %.1f seconds.', number_format(array_sum($files)), $seconds);
        return $out;
    }

    private function test(): int
    {
        return require ROOT . '/tests/run.php';
    }

    /** @param list<string> $lines */
    private function writeReport(string $path, array $lines): void
    {
        if (!is_dir(dirname($path))) {
            mkdir(dirname($path), 0777, true);
        }
        file_put_contents($path, implode("\n", $lines) . "\n");
    }

    private function rel(string $path): string
    {
        $root = str_replace('\\', '/', dirname(ROOT)) . '/';
        $p = str_replace('\\', '/', $path);
        return str_starts_with($p, $root) ? substr($p, strlen($root)) : $p;
    }

    private function say(string $line): void
    {
        echo $line, "\n";
    }
}

if (PHP_SAPI !== 'cli') {
    exit(1);
}
try {
    exit((new Cli($argv))->run());
} catch (BuildError $e) {
    fwrite(STDERR, 'STOPPED: ' . $e->getMessage() . "\n");
    exit(2);
}
