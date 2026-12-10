import Parse

## Parser combinators: parsers as values, built up with `keep`, `skip`,
## `or_else` and friends, then run with `run` or `lines`.
##
## A `Parser(a)` wraps a direct-style `Parse.Parser(a)`, so `from_direct` and
## `to_direct` convert between the two styles and the primitives here reuse
## `Parse`.
Combinator := {}.{
	Parser(a) := [Parser(Parse.Parser(a))].{
		# ======================================================================#
		# Running and converting
		# ======================================================================#

		## Run `parser` on `str` from the start. It need not consume all of it:
		## follow it with `skip(eof)` for that.
		run : Str, Parser(a) -> Try((Parse.Pos, a), Parse.Error)
		run = |str, Parser(parser)| Parse.run(str, parser)

		## Wrap a direct-style parser from `Parse`.
		from_direct : Parse.Parser(a) -> Parser(a)
		from_direct = |parser| Parser(parser)

		## Unwrap to a direct-style parser, for example for `Parse.lines`.
		to_direct : Parser(a) -> Parse.Parser(a)
		to_direct = |Parser(parser)| parser

		## Parse each line of `str` (trimmed, lines separated by `\n`) with
		## `line_parser`, which must stop at the end of its line. Stops at the
		## first line that fails, with the same message as `Parse.lines`.
		##
		## Unlike `Parse.lines`, this parses the input in place instead of
		## slicing out each line first, which is faster, but `line_parser` sees
		## the rest of the input: a parser that consumes `\n` (for example
		## `skip_while1(|char| char != ',')`) runs on into the next line, and `eof`
		## only matches at the end of the last line.
		lines : Str, Parser(a) -> Try(List(a), [ParseError(Str)])
		lines = |str, Parser(line_parser)| {
			(first, input) = Parse.trimmed(str)
			len = input.len()
			var $values = List.with_capacity(Parse.count_lines(input, first))
			var $start = first
			var $index = 0

			while $start < len {
				match line_parser(input, $start) {
					Ok((end, value)) if end == len or Parse.at(input, end) == '\n' => {
						$values = $values.append(value)
						$start = end + 1
						$index = $index + 1
					}

					Ok((end, _)) => return Err(ParseError(Parse.line_error(input, $start, $index, end)))
					Err(NoMatch(pos)) => return Err(ParseError(Parse.line_error(input, $start, $index, pos)))
				}
			}

			Ok($values)
		}

		# ======================================================================#
		# Primitives
		# ======================================================================#

		## Consume nothing and produce `value`.
		succeed : a -> Parser(a)
		succeed = |value| Parser(|_input, pos| Ok((pos, value)))

		## Wrap a direct-style matcher as a parser that produces `{}`.
		matcher : Parse.Matcher -> Parser({})
		matcher = |match_fn| Parser(
			|input, start| {
				end = match_fn(input, start)?
				Ok((end, {}))
			},
		)

		## Exactly the byte `expected`.
		byte : U8 -> Parser({})
		byte = |expected| Parser.matcher(|input, start| Parse.byte(input, start, expected))

		## Exactly the bytes of `str`, failing at the first byte that differs.
		string : Str -> Parser({})
		string = |str| {
			literal = str.to_utf8()

			Parser.matcher(|input, start| Parse.string(input, start, literal))
		}

		## One or more spaces (`' '` only, not tabs or newlines).
		spaces1 : Parser({})
		spaces1 = Parser.matcher(Parse.spaces1)

		## Succeed only at the end of the input.
		eof : Parser({})
		eof = Parser.matcher(Parse.eof)

		## Skip zero or more bytes matching `predicate`. Never fails.
		skip_while : (U8 -> Bool) -> Parser({})
		skip_while = |predicate| Parser(|input, start| Ok((Parse.skip_while(input, start, predicate), {})))

		## Skip one or more bytes matching `predicate`.
		skip_while1 : (U8 -> Bool) -> Parser({})
		skip_while1 = |predicate| Parser.matcher(|input, start| Parse.skip_while1(input, start, predicate))

		## One or more bytes matching `predicate`.
		take_while1 : (U8 -> Bool) -> Parser(List(U8))
		take_while1 = |predicate| Parser(|input, start| Parse.take_while1(input, start, predicate))

		## One or more bytes matching `predicate`, as a `Str`.
		str_while1 : (U8 -> Bool) -> Parser(Str)
		str_while1 = |predicate| Parser(|input, start| Parse.str_while1(input, start, predicate))

		## One or more lowercase ASCII letters, as a `Str`.
		lowercase : Parser(Str)
		lowercase = Parser(Parse.lowercase)

		## One or more uppercase ASCII letters, as a `Str`.
		uppercase : Parser(Str)
		uppercase = Parser(Parse.uppercase)

		## One or more decimal digits, as an `I64`. Crashes on overflow.
		unsigned : Parser(I64)
		unsigned = Parser(Parse.unsigned)

		## An optionally signed (`+` or `-`) decimal number, as an `I64`.
		signed : Parser(I64)
		signed = Parser(Parse.signed)

		# ======================================================================#
		# Combinators
		# ======================================================================#

		## Run `parser`, then apply `f` to its result.
		map : Parser(a), (a -> b) -> Parser(b)
		map = |Parser(parser), f| Parser(
			|input, start| {
				(end, value) = parser(input, start)?
				Ok((end, f(value)))
			},
		)

		## Run both parsers in sequence and keep both results.
		both : Parser(a), Parser(b) -> Parser((a, b))
		both = |Parser(parser1), Parser(parser2)| Parser(
			|input, start| {
				(middle, value1) = parser1(input, start)?
				(end, value2) = parser2(input, middle)?
				Ok((end, (value1, value2)))
			},
		)

		# `keep`, `skip` and `drop` are written out rather than as `both` and
		# `map`: going through the intermediate tuple made a whole parse take
		# about a third longer.

		## Run `parser_fn`, then `parser_arg`, and apply the first's function to
		## the second's result. Start a chain with `succeed` and a curried
		## constructor, and supply one argument per `keep`.
		keep : Parser(a -> b), Parser(a) -> Parser(b)
		keep = |Parser(parser_fn), Parser(parser_arg)| Parser(
			|input, start| {
				(middle, f) = parser_fn(input, start)?
				(end, arg) = parser_arg(input, middle)?
				Ok((end, f(arg)))
			},
		)

		## Run both parsers in sequence and keep the first result.
		skip : Parser(a), Parser(b) -> Parser(a)
		skip = |Parser(parser1), Parser(parser2)| Parser(
			|input, start| {
				(middle, value1) = parser1(input, start)?
				(end, _) = parser2(input, middle)?
				Ok((end, value1))
			},
		)

		## Run both parsers in sequence and keep the second result.
		drop : Parser(a), Parser(b) -> Parser(b)
		drop = |Parser(parser1), Parser(parser2)| Parser(
			|input, start| {
				(middle, _) = parser1(input, start)?
				parser2(input, middle)
			},
		)

		## Try `parser1`, and `parser2` only if `parser1` failed without consuming
		## anything. A failure further in is committed and returned as is.
		or_else : Parser(a), Parser(a) -> Parser(a)
		or_else = |Parser(parser1), Parser(parser2)| Parser(
			|input, start| {
				match parser1(input, start) {
					Ok(result) => Ok(result)
					Err(NoMatch(at)) if at == start => parser2(input, start)
					Err(error) => Err(error)
				}
			},
		)

		## Report any failure of `parser` as failing at its start, so `or_else`
		## and `optional` can backtrack over a partial match.
		attempt : Parser(a) -> Parser(a)
		attempt = |Parser(parser)| Parser(
			|input, start| {
				match parser(input, start) {
					Ok(result) => Ok(result)
					Err(NoMatch(_)) => Err(NoMatch(start))
				}
			},
		)

		## Run `parser`, or produce `default` without consuming anything if it
		## fails at its start.
		optional : Parser(a), a -> Parser(a)
		optional = |parser, default| parser.or_else(succeed(default))

		## One or more `item`s separated by `separator`. Stops before a separator
		## that is not followed by an item, so a trailing separator is left
		## unconsumed; follow with `skip(eof)` to reject leftover input.
		sep_by1 : Parser(a), Parser(b) -> Parser(List(a))
		sep_by1 = |Parser(item), Parser(separator)| Parser(
			|input, start| {
				(first_end, first) = item(input, start)?
				var $pos = first_end
				var $items = [first]

				while $pos < input.len() {
					match separator(input, $pos) {
						Ok((after_separator, _)) => {
							match item(input, after_separator) {
								Ok((next_end, next)) => {
									$items = $items.append(next)
									$pos = next_end
								}

								Err(_) => break
							}
						}

						Err(_) => break
					}
				}

				Ok(($pos, $items))
			},
		)
	}
}
