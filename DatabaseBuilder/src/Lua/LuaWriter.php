<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Lua;

use ItemPlanner\Builder\BuildError;

/** Writes PHP values as Lua 5.1 literals for the generated data files. */
final class LuaWriter
{
    /** A Lua value on one line. Lists (keys 1..n) are written without keys. */
    public static function value(mixed $v): string
    {
        if ($v === null) {
            return 'nil';
        }
        if (is_bool($v)) {
            return $v ? 'true' : 'false';
        }
        if (is_int($v)) {
            return (string) $v;
        }
        if (is_float($v)) {
            return self::float($v);
        }
        if (is_string($v)) {
            return self::str($v);
        }
        if (is_array($v)) {
            if ($v === []) {
                return '{}';
            }
            $parts = [];
            if (self::isList($v)) {
                foreach ($v as $item) {
                    $parts[] = self::value($item);
                }
            } else {
                foreach ($v as $k => $item) {
                    $parts[] = self::key($k) . '=' . self::value($item);
                }
            }
            return '{' . implode(',', $parts) . '}';
        }
        throw new BuildError('Cannot write a ' . get_debug_type($v) . ' as Lua');
    }

    public static function str(string $s): string
    {
        $out = '"';
        $len = strlen($s);
        for ($i = 0; $i < $len; $i++) {
            $c = $s[$i];
            $o = ord($c);
            if ($c === '"' || $c === '\\') {
                $out .= '\\' . $c;
            } elseif ($c === "\n") {
                $out .= '\\n';
            } elseif ($c === "\r") {
                $out .= '\\r';
            } elseif ($o < 32 || $o === 127) {
                // A following digit would join the escape, so always use three digits.
                $out .= sprintf('\\%03d', $o);
            } else {
                $out .= $c;
            }
        }
        return $out . '"';
    }

    public static function float(float $f): string
    {
        if (is_nan($f) || is_infinite($f)) {
            throw new BuildError('Cannot write NaN or infinity');
        }
        if (floor($f) === $f && abs($f) < 1e15) {
            return (string) (int) $f;
        }
        $s = rtrim(rtrim(sprintf('%.6F', $f), '0'), '.');
        return $s === '-0' ? '0' : $s;
    }

    public static function key(int|string $k): string
    {
        if (is_int($k)) {
            return '[' . $k . ']';
        }
        if (preg_match('/^[A-Za-z_][A-Za-z0-9_]*$/', $k) === 1 && !in_array($k, self::RESERVED, true)) {
            return $k;
        }
        return '[' . self::str($k) . ']';
    }

    /** @param array<mixed> $a */
    public static function isList(array $a): bool
    {
        return array_is_list($a);
    }

    private const RESERVED = ['and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while'];
}
