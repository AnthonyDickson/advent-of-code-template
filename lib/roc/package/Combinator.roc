import Parse

## Parser combinators: parsers as values, built up with `keep`, `skip`,
## `or_else` and friends, then run with `run` or `Parse.lines`.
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
		run : Parser(a), Str -> Try((Parse.Pos, a), Parse.Error)
		run = |Parser(parser), str| parser(str.to_utf8(), 0)

		## Wrap a direct-style parser from `Parse`.
		from_direct : Parse.Parser(a) -> Parser(a)
		from_direct = |parser| Parser(parser)

		## Unwrap to a direct-style parser, for example for `Parse.lines`.
		to_direct : Parser(a) -> Parse.Parser(a)
		to_direct = |Parser(parser)| parser

		# ======================================================================#
		# Primitives
		# ======================================================================#

		## Consume nothing and produce `value`.
		succeed : a -> Parser(a)
		succeed = |value| Parser(|_input, pos| Ok((pos, value)))

		## One or more bytes matching `predicate`.
		satisfies : (U8 -> Bool) -> Parser(List(U8))
		satisfies = |predicate| Parser(
			|input, start| {
				end = Parse.take_while1(input, start, predicate)?
				Ok((end, input.sublist({ start, len: end - start })))
			},
		)

		## Skip one or more bytes matching `predicate`.
		munch : (U8 -> Bool) -> Parser({})
		munch = |predicate| Parser(
			|input, start| {
				end = Parse.take_while1(input, start, predicate)?
				Ok((end, {}))
			},
		)

		## Exactly the byte `char`.
		parse_ch : U8 -> Parser({})
		parse_ch = |char| Parser(
			|input, start| {
				end = Parse.byte(input, start, char)?
				Ok((end, {}))
			},
		)

		## Exactly the bytes of `str`, failing at the first byte that differs.
		parse_str : Str -> Parser({})
		parse_str = |str| {
			literal = str.to_utf8()

			Parser(
				|input, start| {
					end = Parse.lit(input, start, literal)?
					Ok((end, {}))
				},
			)
		}

		## One or more uppercase ASCII letters, as a `Str`.
		uppercase : Parser(Str)
		uppercase = Parser(Parse.uppercase)

		## One or more decimal digits, as an `I64`. Crashes on overflow.
		parse_number : Parser(I64)
		parse_number = Parser(Parse.unsigned)

		## An optionally signed (`+` or `-`) decimal number, as an `I64`.
		parse_signed : Parser(I64)
		parse_signed = Parser(Parse.signed)

		## Succeed only at the end of the input.
		eof : Parser({})
		eof = Parser(
			|input, pos| {
				end = Parse.end_of_input(input, pos)?
				Ok((end, {}))
			},
		)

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

		## Run `parser_fn`, then `parser_arg`, and apply the first's function to
		## the second's result. Start a chain with `succeed` and a curried
		## constructor, and supply one argument per `keep`.
		keep : Parser(a -> b), Parser(a) -> Parser(b)
		keep = |parser_fn, parser_arg| parser_fn.both(parser_arg).map(|(f, arg)| f(arg))

		## Run both parsers in sequence and keep the first result.
		skip : Parser(a), Parser(b) -> Parser(a)
		skip = |parser1, parser2| parser1.both(parser2).map(|(value1, _value2)| value1)

		## Run both parsers in sequence and keep the second result.
		drop : Parser(a), Parser(b) -> Parser(b)
		drop = |parser1, parser2| parser1.both(parser2).map(|(_value1, value2)| value2)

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
		sep_by_1 : Parser(a), Parser(b) -> Parser(List(a))
		sep_by_1 = |Parser(item), Parser(separator)| Parser(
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
