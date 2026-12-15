<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Sources;

use ItemPlanner\Builder\BuildError;

/** Decodes the CBOR values QuestieDB stores in its TOC metadata. Definite lengths only. */
final class Cbor
{
    public static function decode(string $bytes): mixed
    {
        $i = 0;
        $v = self::item($bytes, $i);
        if ($i !== strlen($bytes)) {
            throw new BuildError('CBOR: trailing bytes');
        }
        return $v;
    }

    private static function item(string $b, int &$i): mixed
    {
        if ($i >= strlen($b)) {
            throw new BuildError('CBOR: unexpected end');
        }
        $first = ord($b[$i++]);
        $major = $first >> 5;
        $info = $first & 31;

        if ($major === 7) {
            return match (true) {
                $info === 20 => false,
                $info === 21 => true,
                $info === 22, $info === 23 => null,
                $info === 25 => self::half(self::take($b, $i, 2)),
                $info === 26 => unpack('G', self::take($b, $i, 4))[1],
                $info === 27 => unpack('E', self::take($b, $i, 8))[1],
                $info < 24 => $info,
                $info === 24 => ord(self::take($b, $i, 1)),
                default => throw new BuildError("CBOR: unsupported simple value $info"),
            };
        }

        $n = self::length($b, $i, $info);
        switch ($major) {
            case 0:
                return $n;
            case 1:
                return -1 - $n;
            case 2:
            case 3:
                return self::take($b, $i, $n);
            case 4:
                $out = [];
                for ($k = 0; $k < $n; $k++) {
                    $out[] = self::item($b, $i);
                }
                return $out;
            case 5:
                $out = [];
                for ($k = 0; $k < $n; $k++) {
                    $key = self::item($b, $i);
                    $val = self::item($b, $i);
                    if (!is_int($key) && !is_string($key)) {
                        $key = json_encode($key);
                    }
                    $out[$key] = $val;
                }
                return $out;
            case 6:
                return self::item($b, $i);
        }
        throw new BuildError("CBOR: bad major type $major");
    }

    private static function length(string $b, int &$i, int $info): int
    {
        return match (true) {
            $info < 24 => $info,
            $info === 24 => ord(self::take($b, $i, 1)),
            $info === 25 => unpack('n', self::take($b, $i, 2))[1],
            $info === 26 => unpack('N', self::take($b, $i, 4))[1],
            $info === 27 => unpack('J', self::take($b, $i, 8))[1],
            default => throw new BuildError('CBOR: indefinite lengths are not supported'),
        };
    }

    private static function take(string $b, int &$i, int $n): string
    {
        if ($i + $n > strlen($b)) {
            throw new BuildError('CBOR: unexpected end');
        }
        $s = substr($b, $i, $n);
        $i += $n;
        return $s;
    }

    private static function half(string $two): float
    {
        $h = unpack('n', $two)[1];
        $exp = ($h >> 10) & 0x1f;
        $mant = $h & 0x3ff;
        $val = match (true) {
            $exp === 0 => $mant * 2 ** -24,
            $exp === 31 => $mant === 0 ? INF : NAN,
            default => ($mant + 1024) * 2 ** ($exp - 25),
        };
        return ($h & 0x8000) ? -$val : $val;
    }
}
