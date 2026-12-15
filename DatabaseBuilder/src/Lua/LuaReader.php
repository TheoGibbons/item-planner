<?php

declare(strict_types=1);

namespace ItemPlanner\Builder\Lua;

use ItemPlanner\Builder\BuildError;

/**
 * Reads Lua data, never code: table constructors, strings, numbers, booleans and nil.
 *
 * Used for the game's SavedVariables files and the last build's data (`Name = { ... }` assignments). Anything that
 * is not data is an error.
 */
final class LuaReader
{
    private int $i = 0;
    private int $n;

    private function __construct(private readonly string $s, private readonly string $label)
    {
        $this->n = strlen($s);
    }

    /**
     * Parses a SavedVariables file: a series of `Name = value` lines.
     *
     * @return array<string, mixed>
     */
    public static function assignments(string $text, string $label = 'input'): array
    {
        $r = new self($text, $label);
        $out = [];
        $r->skip();
        while ($r->i < $r->n) {
            $name = $r->name();
            $r->skip();
            $r->expect('=');
            $out[$name] = $r->value();
            $r->skip();
            if ($r->peek() === ';') {
                $r->i++;
                $r->skip();
            }
        }
        return $out;
    }

    /** Parses one value, such as a table constructor. */
    public static function parse(string $text, string $label = 'input'): mixed
    {
        $r = new self($text, $label);
        $v = $r->value();
        $r->skip();
        if ($r->i < $r->n) {
            $r->fail('unexpected text after the value');
        }
        return $v;
    }

    private function value(): mixed
    {
        $this->skip();
        $c = $this->peek();
        if ($c === '{') {
            return $this->table();
        }
        if ($c === '"' || $c === "'") {
            return $this->quoted();
        }
        if ($c === '[' && ($this->at(1) === '[' || $this->at(1) === '=')) {
            return $this->longString();
        }
        if ($c === '-' || $c === '.' || ($c !== '' && ctype_digit($c))) {
            return $this->number();
        }
        $word = $this->name();
        return match ($word) {
            'true' => true,
            'false' => false,
            'nil' => null,
            'inf' => INF,
            'nan' => NAN,
            default => $this->fail("unexpected word '$word'"),
        };
    }

    /** @return array<int|string, mixed> */
    private function table(): array
    {
        $this->expect('{');
        $out = [];
        $index = 1;
        while (true) {
            $this->skip();
            $c = $this->peek();
            if ($c === '}') {
                $this->i++;
                return $out;
            }
            if ($c === '[' && $this->at(1) !== '[' && $this->at(1) !== '=') {
                $this->i++;
                $key = $this->value();
                $this->skip();
                $this->expect(']');
                $this->skip();
                $this->expect('=');
                $val = $this->value();
                if ($key === null) {
                    $this->fail('nil table key');
                }
                if (is_float($key) && floor($key) === $key && abs($key) < PHP_INT_MAX) {
                    $key = (int) $key;
                }
                if (is_bool($key) || is_float($key)) {
                    $key = var_export($key, true);
                }
                if ($val !== null) {
                    $out[$key] = $val;
                }
            } elseif ($c !== '' && (ctype_alpha($c) || $c === '_') && $this->isFieldName()) {
                $key = $this->name();
                $this->skip();
                $this->expect('=');
                $val = $this->value();
                if ($val !== null) {
                    $out[$key] = $val;
                }
            } else {
                $val = $this->value();
                if ($val !== null) {
                    $out[$index] = $val;
                }
                $index++;
            }
            $this->skip();
            $c = $this->peek();
            if ($c === ',' || $c === ';') {
                $this->i++;
            } elseif ($c !== '}') {
                $this->fail("expected ',' or '}'");
            }
        }
    }

    /** True when the name at the cursor is followed by '=' (a field), not a value like `true`. */
    private function isFieldName(): bool
    {
        $j = $this->i;
        while ($j < $this->n && (ctype_alnum($this->s[$j]) || $this->s[$j] === '_')) {
            $j++;
        }
        while ($j < $this->n && ctype_space($this->s[$j])) {
            $j++;
        }
        return $j < $this->n && $this->s[$j] === '=' && ($this->s[$j + 1] ?? '') !== '=';
    }

    private function quoted(): string
    {
        $q = $this->s[$this->i++];
        $out = '';
        while (true) {
            if ($this->i >= $this->n) {
                $this->fail('unfinished string');
            }
            $c = $this->s[$this->i++];
            if ($c === $q) {
                return $out;
            }
            if ($c === "\n") {
                $this->fail('line break inside a string');
            }
            if ($c !== '\\') {
                $out .= $c;
                continue;
            }
            $e = $this->s[$this->i++] ?? '';
            switch ($e) {
                case 'n': $out .= "\n"; break;
                case 't': $out .= "\t"; break;
                case 'r': $out .= "\r"; break;
                case 'a': $out .= "\x07"; break;
                case 'b': $out .= "\x08"; break;
                case 'f': $out .= "\x0C"; break;
                case 'v': $out .= "\x0B"; break;
                case '\\': $out .= '\\'; break;
                case '"': $out .= '"'; break;
                case "'": $out .= "'"; break;
                case "\n": $out .= "\n"; break;
                case "\r":
                    $out .= "\n";
                    if (($this->s[$this->i] ?? '') === "\n") {
                        $this->i++;
                    }
                    break;
                case 'x':
                    $hex = substr($this->s, $this->i, 2);
                    if (!ctype_xdigit($hex) || strlen($hex) !== 2) {
                        $this->fail('bad \\x escape');
                    }
                    $out .= chr((int) hexdec($hex));
                    $this->i += 2;
                    break;
                case 'z':
                    while ($this->i < $this->n && ctype_space($this->s[$this->i])) {
                        $this->i++;
                    }
                    break;
                default:
                    if ($e !== '' && ctype_digit($e)) {
                        $digits = $e;
                        while (strlen($digits) < 3 && ctype_digit($this->s[$this->i] ?? '')) {
                            $digits .= $this->s[$this->i++];
                        }
                        $code = (int) $digits;
                        if ($code > 255) {
                            $this->fail('bad decimal escape');
                        }
                        $out .= chr($code);
                        break;
                    }
                    $this->fail("unknown escape \\$e");
            }
        }
    }

    private function longString(): string
    {
        $this->i++;
        $level = 0;
        while ($this->peek() === '=') {
            $level++;
            $this->i++;
        }
        $this->expect('[');
        $close = ']' . str_repeat('=', $level) . ']';
        $end = strpos($this->s, $close, $this->i);
        if ($end === false) {
            $this->fail('unfinished long string');
        }
        $text = substr($this->s, $this->i, $end - $this->i);
        $this->i = $end + strlen($close);
        if (str_starts_with($text, "\r\n")) {
            $text = substr($text, 2);
        } elseif (str_starts_with($text, "\n")) {
            $text = substr($text, 1);
        }
        return $text;
    }

    private function number(): int|float
    {
        if (preg_match('/\G-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|inf|nan)/A', $this->s, $m, 0, $this->i) !== 1) {
            $this->fail('bad number');
        }
        $this->i += strlen($m[0]);
        $t = $m[0];
        $neg = str_starts_with($t, '-');
        $body = $neg ? substr($t, 1) : $t;
        if ($body === 'inf') {
            return $neg ? -INF : INF;
        }
        if ($body === 'nan') {
            return NAN;
        }
        if (str_starts_with(strtolower($body), '0x')) {
            $v = hexdec(substr($body, 2));
            return $neg ? -$v : $v;
        }
        if (preg_match('/^\d+$/', $body) === 1 && strlen($body) < 19) {
            return $neg ? -(int) $body : (int) $body;
        }
        return (float) $t;
    }

    private function name(): string
    {
        if (preg_match('/\G[A-Za-z_][A-Za-z0-9_]*/A', $this->s, $m, 0, $this->i) !== 1) {
            $this->fail('expected a name or value');
        }
        $this->i += strlen($m[0]);
        return $m[0];
    }

    /** Skips whitespace and comments. */
    private function skip(): void
    {
        while ($this->i < $this->n) {
            $c = $this->s[$this->i];
            if (ctype_space($c)) {
                $this->i++;
                continue;
            }
            if ($c === '-' && $this->at(1) === '-') {
                $this->i += 2;
                if ($this->peek() === '[' && preg_match('/\G\[(=*)\[/A', $this->s, $m, 0, $this->i) === 1) {
                    $close = ']' . $m[1] . ']';
                    $end = strpos($this->s, $close, $this->i);
                    $this->i = $end === false ? $this->n : $end + strlen($close);
                } else {
                    $end = strpos($this->s, "\n", $this->i);
                    $this->i = $end === false ? $this->n : $end + 1;
                }
                continue;
            }
            return;
        }
    }

    private function peek(): string
    {
        return $this->s[$this->i] ?? '';
    }

    private function at(int $offset): string
    {
        return $this->s[$this->i + $offset] ?? '';
    }

    private function expect(string $c): void
    {
        if ($this->peek() !== $c) {
            $this->fail("expected '$c'");
        }
        $this->i++;
    }

    private function fail(string $what): never
    {
        $line = substr_count($this->s, "\n", 0, min($this->i, $this->n)) + 1;
        $near = substr($this->s, $this->i, 40);
        throw new BuildError(sprintf('%s, line %d: %s near "%s"', $this->label, $line, $what, addcslashes($near, "\0..\37")));
    }
}
