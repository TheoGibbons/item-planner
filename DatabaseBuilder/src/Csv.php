<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/** Reads the wago.tools CSV exports. */
final class Csv
{
    /**
     * Yields each row as column name => value.
     *
     * @return \Generator<int, array<string, string>>
     */
    public static function rows(string $path): \Generator
    {
        if (!is_file($path)) {
            throw new BuildError("Missing table: $path");
        }
        $fh = fopen($path, 'rb');
        if ($fh === false) {
            throw new BuildError("Cannot open $path");
        }
        try {
            $header = fgetcsv($fh, null, ',', '"', '');
            if ($header === false || $header === [null]) {
                throw new BuildError("Empty table: $path");
            }
            $header[0] = preg_replace('/^\xEF\xBB\xBF/', '', (string) $header[0]);
            $width = count($header);
            $line = 1;
            while (($row = fgetcsv($fh, null, ',', '"', '')) !== false) {
                $line++;
                if ($row === [null]) {
                    continue;
                }
                if (count($row) !== $width) {
                    throw new BuildError(sprintf('%s line %d has %d columns, expected %d', basename($path), $line, count($row), $width));
                }
                yield array_combine($header, array_map('strval', $row));
            }
        } finally {
            fclose($fh);
        }
    }

    /** The path of one table for one game build. */
    public static function tablePath(string $sourceDir, string $table, string $build): string
    {
        return rtrim($sourceDir, '/\\') . DIRECTORY_SEPARATOR . "$table.$build.csv";
    }
}
