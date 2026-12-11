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
- `bench/` - the benchmark: an app with each benchmark grammar in both styles, `corpora.sh` to fetch and generate its
  inputs, and `run.sh` to time them (see [Benchmarks](#benchmarks)).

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
| `item.many()`            | `many(input, pos, item)`         | zero or more `item`s                               |
| `item.sep_by1(sep)`      | `sep_by1(input, pos, item, sep)` | one or more `item`s separated by `sep`             |
| `p.recognize()`          | `recognize(input, pos, p)`       | `p`, producing the bytes it consumed               |
| `p.label(name)`          | `label(input, pos, p, name)`     | `p`, naming it in errors (see [Errors](#errors))   |
| `run(str, parser)`       | `run(str, parser)`               | runs `parser` from the start of `str`              |
| `lines(str, parser)`     | `lines(str, parser)`             | runs `parser` on each line of `str`                |

The `skip_` parsers only match, and the `take_` parsers produce what they matched. One difference remains, for speed:
the direct-style `string` takes bytes rather than a `Str`. Convert the literal once, outside the parser, as in `lit_is =
"is".to_utf8()`: Roc stores a short `Str` inline, so converting it on every call allocates, and doing so made a whole
parse about 25% slower. The combinator `string` converts its `Str` once, when the parser is built.

Only the combinators have `succeed`, `map`, `both`, `keep`, `skip`, `drop` (keep the second result), `or_else`,
`attempt` (Parsec's `try`), `optional`, `dispatch` (winnow's `dispatch!`), which chooses a parser from the next byte,
and `lazy`, which builds a parser only when it runs so that a recursive grammar can refer to itself
(`Parser.lazy(value)`, where `value : {} -> Parser(Value)`). In direct style these are `?` and `match`.

`lazy` builds its parser again every time it runs, and building a large `or_else` chain on every call made the `ops`
benchmark four times slower. In a recursive grammar, build sub-parsers as top-level values and choose between them with
`dispatch`, which builds only the one it runs; that made the JSON benchmark two to three times faster. A failure under
`dispatch` reports only what the chosen parser expected, so `label` it to name the alternatives. Only direct style has
`at`, to look at the next byte, and `fail` and `fail_expecting`, to fail by hand.

## Conventions

These describe `Parse`, and a `Combinator` `Parser(a)` wraps a function that follows them.

`Parse` names the shapes as type aliases: `Bytes` (`List(U8)`), `Pos` (`U64`), `Parser(a)` for a parser that produces a
value, and `Matcher` for one that only matches. Use them in your own signatures too, for example `p_line :
Parse.Parser(Node)`.

- A parser takes `(input : List(U8), start : U64)`.
- A parser that produces a value returns `Ok((end, value))`, and one that only matches returns `Ok(end)`. `end` is the
  position just past what it consumed.
- A failure is `Err(NoMatch({ pos, label, expected }))`. `pos` is the byte that did not match, and `pos == input.len()`
  means the input ran out. Make one with `Parse.fail(pos)` or, to say what would have matched,
  `Parse.fail_expecting(pos, Description("a coordinate"))`. See [Errors](#errors) for `label` and `expected`.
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

`Parse.lines` trims the input, runs the line parser from the start of each line, and requires it to stop at the end of
the line. It parses the input in place rather than slicing out each line, so the line parser sees the rest of the input
after its line: a parser that can consume `\n` (such as `skip_while1(|char| char != ',')`) runs on into the next line,
and `eof` only matches at the end of the last line. It stops at the first line that fails, with
`Err(ParseError(message))` where the message shows that line and a caret under the failing byte:

```text
Unexpected 'x' at line 2, column 5, expected a digit, '+' or '-':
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
match backtrackable. `optional` falls back to its default under the same rule, and `many` and `sep_by1` stop under it:
they end the list at an item (or separator) that fails without consuming anything, and fail if it fails part-way.
`sep_by1` therefore stops before a separator that is not followed by an item, so follow a parser with `skip(eof)` when
it must consume everything; the `lines` runners already check that each line parser stops at the end of its line.

`Parser.lines` works the same way as `Parse.lines`: it parses in place, checks the same things, and reports errors with
the same messages.

### Errors

A failure carries three things, and `lines` puts all of them in its message:

- `pos`, where it failed.
- `expected`, what would have matched there: a `Byte`, a `String`, or a `Description` such as `"a digit"`. Every
  primitive fills this in. When all the alternatives of an `or_else` fail without consuming anything, the error expects
  any of them.
- `label`, the name of the innermost labelled parser that had consumed input before failing.

Name a parser with `label`, in either style. If it fails after consuming input, the error says it failed in that parser.
If it fails at its start, the error says the parser was expected instead, so an `or_else` alternative that never began
does not claim the error:

```roc
point = Parser.succeed(Point).keep(...).label("a point")
size = Parser.succeed(Size).keep(...).label("a size")
shape = Parser.succeed(...).keep(Parser.uppercase).skip(Parser.spaces1).keep(point.or_else(size)).label("shape")
```

```text
Unexpected 'i' in shape at line 2, column 3, expected a point or a size:
B is 3
  ^
```

```text
Unexpected ';' in a point at line 1, column 7, expected ',':
A at 1;2
      ^
```

Building these errors costs time, and `or_else` builds and discards a failure on most lines of a typical grammar. So
each combinator `Parser` holds two versions of itself: a fast one that reports only the position where it failed, where
`label` does nothing, and an explain one with full errors. `run` and `lines` use the fast one, and re-run the explain
one only on the line that failed. `to_direct` returns the explain one, so a combinator parser run through `Parse.lines`
is slower. Direct-style parsers always build full errors, but they rarely fail and recover, so it costs them nothing
measurable.

Each combinator is still written once: a private function that works with either version, which the combinator calls
twice. Where the versions differ, as in how `or_else` merges two failures, the difference is passed in as a function.

## Performance

Measured on a 2.2 MB puzzle input (one input repeated 100 times), in CPU cycles over a baseline that only reads the
input, at 4.7 GHz:

| Version                                       | Cycles per byte | Throughput |
| --------------------------------------------- | --------------: | ---------: |
| `Parse.lines`, before                         |              21 |   220 MB/s |
| `Combinator` with `Parse.lines`, before       |              27 |   175 MB/s |
| `Parse.lines`, slicing out each line          |            10.7 |   440 MB/s |
| `Combinator` with `Parser.lines`              |            10.1 |   467 MB/s |
| Direct style parsed in place, written by hand |             9.0 |   520 MB/s |

Wall-clock times are lower, at about 240 MB/s for both styles (median of 200 runs), because they include the page faults
for the result list.

`Parse.lines` has since moved to parsing in place too. Measured back to back on the same input, that ran 17% fewer
instructions and about 5% fewer cycles than slicing out each line, which scans every line twice.

What made the difference, largest first:

- The runners never split the input. `split_on('\n')` builds a list of every line before parsing any, and cost more than
  the parsing itself. Neither runner slices out its lines either: both parse the input in place.
- The runners size the result list from a count of the lines. Growing it as it goes touches about twice the memory.
- `keep`, `skip` and `drop` are written out rather than built from `both` and `map`. The extra tuple made a parse take
  about a third longer.

Writing each combinator once for both versions, rather than twice, costs `points`, which leans on `or_else`, 3.5% more
instructions and about 5% more cycles. HTML runs 2% fewer, and the other corpora are within 0.3% of before.

Errors with labels and expectations cost combinators about 4% with no labels and 7% with four, measured against the same
grammar before errors had them. Building the full errors on every failure instead, as the first version did, cost 11%
with no labels and 37% with four: each discarded failure had a `Str` to free, and each label added about 50 cycles a
line while running only a few more instructions.

What did not help: compiling a grammar into bytecode for a small VM was about 25% slower than the closures. Roc
specialises each closure at build time, so the combinators already compile to straight-line code, and a runtime
"compile" step can only turn them back into data to interpret. `map2`/`map3` instead of curried `keep` made no
measurable difference, and building names with `Str.from_utf8` or by slicing the input `Str` instead of
`Str.from_utf8_lossy` was slower.

## Benchmarks

`just benchmark` times both styles of each benchmark grammar with hyperfine, after checking that the two produce the
same checksum, and prints throughput over a baseline that only reads the file. It first downloads and generates its
inputs into the git-ignored `bench/corpora/`:

- Real-world: `canada.json` (mostly floating-point numbers), `citm_catalog.json` and `twitter.json` from
  [nativejson-benchmark](https://github.com/miloyip/nativejson-benchmark), and `servo.org.html` from
  [html5ever](https://github.com/servo/html5ever)'s benchmarks, repeated 100 times. Each download is pinned to a commit
  and checked by SHA-256.
- Synthetic, generated by awk from a fixed seed: `points` (prefixed lines with three alternatives), `numbers` (long
  comma-separated lists), `ops` (eight short instructions, two sharing a first byte), and `grid` (140-byte lines of `.`
  and `#`). They are shaped like puzzle inputs but are not real ones, which must stay private.

The JSON grammar is recursive and builds a tree; the HTML one is a tokenizer, not an HTML parser. In direct style both
choose a JSON value by its first byte, the combinators with `dispatch`. The HTML combinators try their alternatives in
turn with `or_else`.

Wall-clock throughput moves with the CPU's clock speed and whatever else the machine is running, so the table below
counts CPU cycles per byte instead (`perf stat`, mean of 20 runs, over the read-only baseline), with the throughput they
would give at 4.7 GHz. The ratio is the combinators' throughput as a share of direct style's.

| Grammar | Corpus            | Direct | Combinator |   Direct | Combinator | Ratio |
| ------- | ----------------- | -----: | ---------: | -------: | ---------: | ----: |
| points  | points.txt        |   12.2 |       15.1 | 386 MB/s |   311 MB/s |   81% |
| numbers | numbers.txt       |   13.2 |       11.9 | 356 MB/s |   394 MB/s |  111% |
| ops     | ops.txt           |   16.9 |       17.8 | 278 MB/s |   264 MB/s |   95% |
| grid    | grid.txt          |   22.7 |       18.0 | 207 MB/s |   262 MB/s |  126% |
| json    | canada.json       |   39.0 |       38.3 | 121 MB/s |   123 MB/s |  102% |
| json    | citm_catalog.json |   10.3 |       12.2 | 456 MB/s |   384 MB/s |   84% |
| json    | twitter.json      |    8.6 |       13.7 | 545 MB/s |   342 MB/s |   63% |
| html    | servo.html        |   10.4 |       23.6 | 451 MB/s |   199 MB/s |   44% |

The combinators come out ahead in two places, neither because they parse better:

- `numbers`: direct style runs 15% more instructions and 43% more memory loads. Every direct-style result carries a full
  `Parse.Error`, where the combinators' fast version fails with only a position.
- `grid`: both styles run the same instructions per byte, but direct style mispredicts 30% more branches in them, which
  comes down to how the compiled code is laid out rather than the work it does.

On JSON the combinators run at two thirds of direct style's speed or better, and on the HTML tokens at under half: there
the cost is spread across the attribute and tag parsers rather than in one place. Peak memory is the same in both
styles. `just benchmark --only json` runs one grammar, and other arguments go to hyperfine, as in `just benchmark --runs
50`.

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

- Benchmark both styles (downloads the corpora on first run):

  ```shell
  just benchmark
  ```
