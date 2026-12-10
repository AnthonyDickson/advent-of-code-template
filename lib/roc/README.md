# Advent of Code - Roc parsing

Parsing helpers for puzzle input, as a Roc package with two styles that share one convention:

- `Parse`, direct-style parsers: plain functions of the input bytes and a start position, composed by calling them in
  sequence with `?`. There is no parser type and nothing is built per step. On one puzzle input, a parser in this style
  was about 4x faster than a combinator version of the same grammar.
- `Combinator`, parser combinators: a `Parser(a)` value built up with `keep`, `skip`, `or_else` and friends, for when
  readability matters more than speed. Each `Parser(a)` wraps a `Parse`-style function, so the two styles mix freely.

## Getting Started

The dev shell is the shared `.#roc` shell:

```shell
nix develop .#roc
```

## Layout

- `package/main.roc` - the package header, exposing the `Parse` and `Combinator` modules.
- `package/Parse.roc` - the primitives (`at`, `take_while`, `take_while1`, `byte`, `lit`, `spaces1`, `end_of_input`),
  the value parsers (`str_while1`, `uppercase`, `unsigned`, `signed`), the `sep_by1` combinator, and the `lines` runner
  with `format_error`.
- `package/Combinator.roc` - the `Parser(a)` type: `run`, `from_direct` and `to_direct`; the primitives `succeed`,
  `satisfies`, `munch`, `parse_ch`, `parse_str`, `uppercase`, `parse_number`, `parse_signed`, and `eof`; and the
  combinators `map`, `both`, `keep`, `skip`, `drop`, `or_else`, `attempt`, `optional`, and `sep_by_1`.
- `tests.roc` - the `expect` tests, including the same small grammar written in both styles.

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

spaces = Parser.munch(|char| char == ' ')

assignment =
	Parser.succeed(|name| |values| (name, values))
		.keep(Parser.uppercase)
		.skip(spaces)
		.skip(Parser.parse_ch('='))
		.skip(spaces)
		.keep(Parser.parse_signed.sep_by_1(Parser.parse_ch(',')))

parsed = Parse.lines(input, assignment.to_direct())
```

`or_else` tries its second parser only when the first failed without consuming anything, so a mid-line syntax error is
reported where it happened instead of being hidden by a later alternative. Wrap a parser in `attempt` to make a partial
match backtrackable. `optional` falls back to its default under the same rule. `sep_by_1` stops before a separator that
is not followed by an item, so follow a parser with `skip(eof)` when it must consume everything; `Parse.lines` already
checks that each line is consumed.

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
