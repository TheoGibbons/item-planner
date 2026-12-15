<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

use ItemPlanner\Builder\Lua\LuaReader;

/**
 * The data the in-game harvest addon saved (ItemPlannerHarvest.lua in SavedVariables).
 *
 * Layout written by HarvestAddon/ItemPlannerHarvest:
 *   ItemPlannerHarvestDB.chars["<name>-<CLASS>"] = { build, class, level, faction, list,
 *     items = { [id] = { info = {...}, stats = {...}, tip = { {l=, r=}, ... } } },
 *     variants = { ["<id>:<bonus>"] = { stats = {...}, tip = {...}, ilvl = n } },
 *     missing = { [id] = reason }, ratings = {...}, timing = {...} }
 */
final class Harvest
{
    /** @var array<string, array<string, mixed>> */
    public array $chars = [];

    public string $primary = '';

    public function __construct(public readonly string $path)
    {
    }

    public static function load(string $path): self
    {
        if (!is_file($path)) {
            throw new BuildError("No harvest file at $path. Run the harvest in game (README.md, step 5), then `php build.php import-harvest`.");
        }
        $h = new self($path);
        $vars = LuaReader::assignments((string) file_get_contents($path), basename($path));
        $db = $vars['ItemPlannerHarvestDB'] ?? null;
        if (!is_array($db) || !is_array($db['chars'] ?? null) || $db['chars'] === []) {
            throw new BuildError("$path holds no harvest data.");
        }
        $h->chars = $db['chars'];
        $best = -1;
        foreach ($h->chars as $key => $char) {
            $count = is_array($char['items'] ?? null) ? count($char['items']) : 0;
            if ($count > $best) {
                $best = $count;
                $h->primary = (string) $key;
            }
        }
        return $h;
    }

    /** @return array<string, mixed> */
    public function char(?string $key = null): array
    {
        return $this->chars[$key ?? $this->primary];
    }

    /** @return array<int, array<string, mixed>> item ID => record */
    public function items(?string $key = null): array
    {
        $items = $this->char($key)['items'] ?? [];
        return is_array($items) ? $items : [];
    }

    /** @return array<string, array<string, mixed>> "<id>:<bonus>" => record */
    public function variants(?string $key = null): array
    {
        $v = $this->char($key)['variants'] ?? [];
        return is_array($v) ? $v : [];
    }

    /** @return array<int, string> */
    public function missing(?string $key = null): array
    {
        $m = $this->char($key)['missing'] ?? [];
        return is_array($m) ? $m : [];
    }

    public function build(): string
    {
        return (string) ($this->char()['build'] ?? '');
    }

    /** @return list<array{l:string, r:string}> */
    public static function tooltipLines(array $record): array
    {
        $out = [];
        foreach ($record['tip'] ?? [] as $line) {
            if (is_array($line)) {
                $out[] = ['l' => self::clean((string) ($line['l'] ?? '')), 'r' => self::clean((string) ($line['r'] ?? ''))];
            }
        }
        return $out;
    }

    /** Removes colour and texture codes from tooltip text. */
    public static function clean(string $s): string
    {
        $s = preg_replace('/\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t|\|A[^|]*\|a/', '', $s) ?? $s;
        return trim($s);
    }
}
