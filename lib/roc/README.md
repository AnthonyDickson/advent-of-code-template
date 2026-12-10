# Advent of Code - Roc parsing

Parsing helpers for puzzle input, as a Roc package with two styles that share one convention:

- `Parse`, direct-style parsers: plain functions of the input bytes and a start position, composed by calling them in
  sequence with `?`. There is no parser type and nothing is built per step.
- `Combinator`, parser combinators: a `Parser(a)` value built up with `keep`, `skip`, `or_else` and friends. Each
  `Parser(a)` wraps a `Parse`-style function, so the two styles mix freely, and run with `Parser.lines` a combinator
  grammar is about as fast as the same grammar written directly (see [Performance](#performance)).

## Getting Started

The dev shell is the shared `.#roc` shell:

```shell
nix develop .#roc
```

## Layout

- `package/main.roc` - the package header, exposing the `Parse` and `Combinator` modules.
- `package/Parse.roc` - the direct-style parsers, `run` and `lines`, and the byte predicates (`is_lower`, `is_upper`,
  `is_digit`, `is_space`).
- `package/Combinator.roc` - the `Parser(a)` type with the same parsers and runners, the combinators, and `from_direct`,
  `to_direct` and `matcher` to convert between the styles.
- `tests.roc` - the `expect` tests, including the same small grammar written in both styles.

## Naming

The two styles share their names, so switching between them only changes how a parser is called. A direct-style parser
takes the combinator's arguments after `(input, pos)`: `Parser.byte(',')` is `Parse.byte(input, pos, ',')`. The names
follow Parsec and nom (`sep_by1`, `take_while1`, `eof`), with Elm's `keep` and `skip` for sequencing.

| Combinator               | Direct style                     | Matches                                            |
| ------------------------ | -------------------------------- | -------------------------------------------------- |
| `byte(b)`                | `byte(input, pos, b)`            | exactly the byte `b`                               |
| `string("is")`           | `string(input, pos, lit_is)`     | exactly those bytes                                |
| `spaces1`                | `spaces1(input, pos)`            | one or more `' '`                                  |
| `eof`                    | `eof(input, pos)`                | the end of the input                               |
| `skip_while(p)`          | `skip_while(input, pos, p)`      | zero or more bytes matching `p`, never fails       |
| `skip_while1(p)`         | `skip_while1(input, pos, p)`     | one or more bytes matching `p`                     |
| `take_while1(p)`         | `take_while1(input, pos, p)`     | the same, producing the bytes                      |
| `str_while1(p)`          | `str_while1(input, pos, p)`      | the same, producing a `Str`                        |
| `lowercase`, `uppercase` | `lowercase(input, pos)`, ...     | one or more ASCII letters of that case, as a `Str` |
| `unsigned`, `signed`     | `unsigned(input, pos)`, ...      | a decimal `I64`, `signed` with an optional sign    |
| `item.sep_by1(sep)`      | `sep_by1(input, pos, item, sep)` | one or more `item`s separated by `sep`             |
| `run(str, parser)`       | `run(str, parser)`               | runs `parser` from the start of `str`              |
| `lines(str, parser)`     | `lines(str, parser)`             | runs `parser` on each line of `str`                |

The `skip_` parsers only match, and the `take_` parsers produce what they matched. Two differences remain, both for
speed:

- The direct-style `string` takes bytes rather than a `Str`. Convert the literal once, outside the parser, as in
  `lit_is = "is".to_utf8()`: Roc stores a short `Str` inline, so converting it on every call allocates, and doing so
  made a whole parse about 25% slower. The combinator `string` converts its `Str` once, when the parser is built.
- `Parser.lines` parses the input in place, and `Parse.lines` gives each line to the parser on its own (see
  [Combinators](#combinators)).

Only the combinators have `succeed`, `map`, `both`, `keep`, `skip`, `drop` (keep the second result), `or_else`,
`attempt` (Parsec's `try`) and `optional`. In direct style these are `?` and `match`. Only direct style has `at`, to
look at the next byte.

## Conventions

These describe `Parse`, and a `Combinator` `Parser(a)` wraps a function that follows them.

`Parse` names the shapes as type aliases: `Bytes` (`List(U8)`), `Pos` (`U64`), `Parser(a)` for a parser that produces a
value, and `Matcher` for one that only matches. Use them in your own signatures too, for example `p_line :
Parse.Parser(Node)`.

- A parser takes `(input : List(U8), start : U64)`.
- A parser that produces a value returns `Ok((end, value))`, and one that only matches returns `Ok(end)`. `end` is the
  position just past what it consumed.
- A failure is `Err(NoMatch(pos))` with the position of the byte that did not match. `pos == input.len()` means the
  input ran out.
- `Parse` has no backtracking: a failure is returned as is. Choose between alternatives by looking at the next byte, for
  example with `match Parse.at(line, pos) { ... }`.
- `unsigned` and `signed` build the number as they read the digits and crash if it overflows an `I64`.

## Usage

Import the package with a path relative to the app, for example from a `<year>-day-<dd>/` folder:

```roc
app [main!] {
	cli: platform "...",
	parse: "../lib/roc/package/main.roc",
	roc: "0.1.0",
}
```

Then compose the primitives with `?` and run a line parser over the input with `Parse.lines`:

```roc
import parse.Parse

comma = |input, pos| Parse.byte(input, pos, ',')

# `NAME = 1,-2,3`
assignment = |line, start| {
	(pos1, name) = Parse.uppercase(line, start)?
	pos2 = Parse.spaces1(line, pos1)?
	pos3 = Parse.byte(line, pos2, '=')?
	pos4 = Parse.spaces1(line, pos3)?
	(pos5, values) = Parse.sep_by1(line, pos4, Parse.signed, comma)?
	Ok((pos5, (name, values)))
}

parsed = Parse.lines(input, assignment)
```

`Parse.lines` trims the input, splits it on `\n`, and requires each line to be consumed completely. It stops at the
first line that fails, with `Err(ParseError(message))` where the message shows that line and a caret under the failing
byte:

```text
Unexpected 'x' at line 2, column 5:
B = x
    ^
```

The line and column count from 1, as editors do.

### Combinators

The same grammar with `Combinator`. Start a chain with `succeed` and a curried constructor, supply one argument per
`keep`, and drop the parts you only match with `skip`:

```roc
import parse.Combinator exposing [Parser]

assignment =
	Parser.succeed(|name| |values| (name, values))
		.keep(Parser.uppercase)
		.skip(Parser.spaces1)
		.skip(Parser.byte('='))
		.skip(Parser.spaces1)
		.keep(Parser.signed.sep_by1(Parser.byte(',')))

parsed = Parser.lines(input, assignment)
```

`or_else` tries its second parser only when the first failed without consuming anything, so a mid-line syntax error is
reported where it happened instead of being hidden by a later alternative. Wrap a parser in `attempt` to make a partial
match backtrackable. `optional` falls back to its default under the same rule. `sep_by1` stops before a separator that
is not followed by an item, so follow a parser with `skip(eof)` when it must consume everything; `Parse.lines` already
checks that each line is consumed.

`Parser.lines` checks the same things and reports errors the same way as `Parse.lines`, but parses the input in place,
so the line parser sees the rest of the input after its line. A parser that can consume `\n` (such as
`skip_while1(|char| char != ',')`) runs on into the next line, and `eof` only matches at the end of the last line. Use
`Parse.lines(input, parser.to_direct())` to give each line to the parser on its own instead.

## Performance

Measured on a 2.2 MB puzzle input (one input repeated 100 times), in CPU cycles over a baseline that only reads the
input, at 4.7 GHz:

| Version                                           | Cycles per byte | Throughput |
| ------------------------------------------------- | --------------: | ---------: |
| `Parse.lines`, before                             |              21 |   220 MB/s |
| `Combinator` with `Parse.lines`, before           |              27 |   175 MB/s |
| `Parse.lines`                                     |            10.7 |   440 MB/s |
| `Combinator` with `Parser.lines`                  |            10.1 |   467 MB/s |
| Direct style parsed in place (not in the package) |             9.0 |   520 MB/s |

Wall-clock times are lower, at about 240 MB/s for both styles (median of 200 runs), because they include the page faults
for the result list.

What made the difference, largest first:

- The runners never split the input. `split_on('\n')` builds a list of every line before parsing any, and cost more than
  the parsing itself. `Parse.lines` slices out one line at a time, and `Parser.lines` does not slice at all.
- The runners size the result list from a count of the lines. Growing it as it goes touches about twice the memory.
- `keep`, `skip` and `drop` are written out rather than built from `both` and `map`. The extra tuple made a parse take
  about a third longer.

What did not help: compiling a grammar into bytecode for a small VM was about 25% slower than the closures. Roc
specialises each closure at build time, so the combinators already compile to straight-line code, and a runtime
"compile" step can only turn them back into data to interpret. `map2`/`map3` instead of curried `keep` made no
measurable difference, and building names with `Str.from_utf8` or by slicing the input `Str` instead of
`Str.from_utf8_lossy` was slower.

## Useful Commands

- Run the tests:

  ```shell
  just test
  ```

- Type-check the package:

  ```shell
  just check
  ```

- Format with `roc fmt`:

  ```shell
  just fmt
  ```
