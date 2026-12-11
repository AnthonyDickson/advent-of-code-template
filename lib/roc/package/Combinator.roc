import Parse

## Parser combinators: parsers as values, built up with `keep`, `skip`,
## `or_else` and friends, then run with `run` or `lines`.
##
## Each `Parser(a)` holds two versions of itself. The fast version reports a
## failure as just its position, so `or_else` can try and drop alternatives
## without building error messages. The explain version is a direct-style
## `Parse.Parser(a)` with full errors (`label`, `expected`), and `run` and
## `lines` re-run it only when the fast version fails, to say why.
Combinator := {}.{

	## A parser that reports only where it failed.
	Fast(a) : Parse.Bytes, Parse.Pos -> Try((Parse.Pos, a), Parse.Pos)

	Parser(a) := [Parser(Fast(a), Parse.Parser(a))].{
		# ======================================================================#
		# Running and converting
		# ======================================================================#

		## Run `parser` on `str` from the start. It need not consume all of it:
		## follow it with `skip(eof)` for that.
		run : Str, Parser(a) -> Try((Parse.Pos, a), Parse.Error)
		run = |str, Parser(fast, explain)| {
			input = str.to_utf8()

			match fast(input, 0) {
				Ok(result) => Ok(result)
				Err(_) => explain(input, 0)
			}
		}

		## Wrap a direct-style parser from `Parse`. It builds a full error even when
		## only the position is needed, so where `or_else` tries it and moves on
		## it is slower than a primitive from this module.
		from_direct : Parse.Parser(a) -> Parser(a)
		from_direct = |parser| Parser(
			|input, start| {
				match parser(input, start) {
					Ok(result) => Ok(result)
					Err(NoMatch(failure)) => Err(failure.pos)
				}
			},
			parser,
		)

		## Unwrap to a direct-style parser, for example for `Parse.lines`. It
		## is the explain version, with full errors, so it runs slower than
		## the parser does with `run` or `lines`.
		to_direct : Parser(a) -> Parse.Parser(a)
		to_direct = |Parser(_, explain)| explain

		## Parse each line of `str` (trimmed, lines separated by `\n`) with
		## `line_parser`, which must stop at the end of its line. Stops at the
		## first line that fails, with the same message as `Parse.lines`: the
		## lines run with the fast version, and only the failing line is run
		## again with the explain version to say why.
		##
		## Like `Parse.lines`, it parses the input in place, so `line_parser`
		## sees the rest of the input after its line: a parser that consumes `\n`
		## (for example `skip_while1(|char| char != ',')`) runs on into the next
		## line, and `eof` only matches at the end of the last line.
		lines : Str, Parser(a) -> Try(List(a), [ParseError(Str)])
		lines = |str, line_parser| {
			Parser(fast, explain) = line_parser

			# The same loop as `Parse.lines`, apart from explaining a failure. Sharing
			# one loop between them made the combinators run 10% more instructions
			# on a 2.2 MB input.
			(first, input) = Parse.trimmed(str)
			len = input.len()
			var $values = List.with_capacity(Parse.count_lines(input, first))
			var $start = first
			var $index = 0

			while $start < len {
				match fast(input, $start) {
					Ok((end, value)) if end == len or Parse.at(input, end) == '\n' => {
						$values = $values.append(value)
						$start = end + 1
						$index = $index + 1
					}

					_ => {
						# Only now work out why, by running the line again.
						why = match explain(input, $start) {
							Ok((end, _)) => Parse.end_of_line_failure(end)
							Err(NoMatch(failure)) => failure
						}

						return Err(ParseError(Parse.line_error(input, $start, $index, why)))
					}
				}
			}

			Ok($values)
		}

		# ======================================================================#
		# Primitives
		# ======================================================================#

		## Consume nothing and produce `value`.
		succeed : a -> Parser(a)
		succeed = |value| Parser(|_input, pos| Ok((pos, value)), |_input, pos| Ok((pos, value)))

		## Wrap a direct-style matcher as a parser that produces `{}`.
		matcher : Parse.Matcher -> Parser({})
		matcher = |match_fn| Parser.from_direct(
			|input, start| {
				end = match_fn(input, start)?
				Ok((end, {}))
			},
		)

		## A parser from a fast version that returns the end position or the
		## failing position, and the `Parse` matcher that explains its failures.
		## Both must accept exactly the same input.
		from_scan : (Parse.Bytes, Parse.Pos -> Try(Parse.Pos, Parse.Pos)), Parse.Matcher -> Parser({})
		from_scan = |scan, match_fn| Parser(
			|input, start| {
				end = scan(input, start)?
				Ok((end, {}))
			},
			|input, start| {
				end = match_fn(input, start)?
				Ok((end, {}))
			},
		)

		## Exactly the byte `expected`.
		byte : U8 -> Parser({})
		byte = |expected| Parser.from_scan(
			|input, pos| if (pos < input.len() and Parse.at(input, pos) == expected) Ok(pos + 1) else Err(pos),
			|input, pos| Parse.byte(input, pos, expected),
		)

		## Exactly the bytes of `str`, failing at the first byte that differs.
		string : Str -> Parser({})
		string = |str| {
			literal = str.to_utf8()

			Parser.from_scan(
				|input, start| {
					end = Parse.scan_string(input, start, literal)
					if (end == start + literal.len()) Ok(end) else Err(end)
				},
				|input, start| Parse.string(input, start, literal),
			)
		}

		## One or more spaces (`' '` only, not tabs or newlines).
		spaces1 : Parser({})
		spaces1 = Parser.from_scan(|input, start| Parser.scan_while1(input, start, |char| char == ' '), Parse.spaces1)

		## Succeed only at the end of the input.
		eof : Parser({})
		eof = Parser.from_scan(|input, pos| if (pos == input.len()) Ok(pos) else Err(pos), Parse.eof)

		## Skip zero or more bytes matching `predicate`. Never fails.
		skip_while : (U8 -> Bool) -> Parser({})
		skip_while = |predicate| {
			skipper = |input, start| Ok((Parse.skip_while(input, start, predicate), {}))

			Parser(skipper, skipper)
		}

		## Skip one or more bytes matching `predicate`.
		skip_while1 : (U8 -> Bool) -> Parser({})
		skip_while1 = |predicate| Parser.from_scan(
			|input, start| Parser.scan_while1(input, start, predicate),
			|input, start| Parse.skip_while1(input, start, predicate),
		)

		## One or more bytes matching `predicate`.
		take_while1 : (U8 -> Bool) -> Parser(List(U8))
		take_while1 = |predicate| Parser(
			|input, start| {
				end = Parser.scan_while1(input, start, predicate)?
				Ok((end, input.sublist({ start, len: end - start })))
			},
			|input, start| Parse.take_while1(input, start, predicate),
		)

		## One or more bytes matching `predicate`, as a `Str`.
		str_while1 : (U8 -> Bool) -> Parser(Str)
		str_while1 = |predicate| Parser.str_while(predicate, |input, start| Parse.str_while1(input, start, predicate))

		## One or more lowercase ASCII letters, as a `Str`.
		lowercase : Parser(Str)
		lowercase = Parser.str_while(Parse.is_lower, Parse.lowercase)

		## One or more uppercase ASCII letters, as a `Str`.
		uppercase : Parser(Str)
		uppercase = Parser.str_while(Parse.is_upper, Parse.uppercase)

		## One or more decimal digits, as an `I64`. Crashes on overflow.
		unsigned : Parser(I64)
		unsigned = Parser(Parser.scan_unsigned1, Parse.unsigned)

		## An optionally signed (`+` or `-`) decimal number, as an `I64`.
		signed : Parser(I64)
		signed = Parser(
			|input, start| {
				match Parse.at(input, start) {
					'-' => {
						(end, value) = Parser.scan_unsigned1(input, start + 1)?
						Ok((end, -value))
					}

					'+' => Parser.scan_unsigned1(input, start + 1)
					_ => Parser.scan_unsigned1(input, start)
				}
			},
			Parse.signed,
		)

		# ======================================================================#
		# Combinators
		# ======================================================================#

		# Each combinator is written once, below the type, as a function on
		# steps: a parser function with any error type. It is then built twice,
		# from its parts' fast versions and from their explain versions. Where
		# the two differ, in what a failure carries, it takes the difference as
		# arguments: `fast_pos` and `explain_pos` say where a failure happened.

		## Run `parser`, then apply `f` to its result.
		map : Parser(a), (a -> b) -> Parser(b)
		map = |Parser(fast, explain), f| Parser(map_step(fast, f), map_step(explain, f))

		## Run both parsers in sequence and keep both results.
		both : Parser(a), Parser(b) -> Parser((a, b))
		both = |Parser(fast1, explain1), Parser(fast2, explain2)| Parser(both_step(fast1, fast2), both_step(explain1, explain2))

		## Run `parser_fn`, then `parser_arg`, and apply the first's function to
		## the second's result. Start a chain with `succeed` and a curried
		## constructor, and supply one argument per `keep`.
		keep : Parser(a -> b), Parser(a) -> Parser(b)
		keep = |Parser(fast_fn, explain_fn), Parser(fast_arg, explain_arg)| Parser(keep_step(fast_fn, fast_arg), keep_step(explain_fn, explain_arg))

		## Run both parsers in sequence and keep the first result.
		skip : Parser(a), Parser(b) -> Parser(a)
		skip = |Parser(fast1, explain1), Parser(fast2, explain2)| Parser(skip_step(fast1, fast2), skip_step(explain1, explain2))

		## Run both parsers in sequence and keep the second result.
		drop : Parser(a), Parser(b) -> Parser(b)
		drop = |Parser(fast1, explain1), Parser(fast2, explain2)| Parser(drop_step(fast1, fast2), drop_step(explain1, explain2))

		## Name `parser` in the error if it fails: as where it failed if it had
		## consumed input, or as what was expected if not. See `Parse.label`.
		## It costs nothing until a parse fails.
		label : Parser(a), Str -> Parser(a)
		label = |Parser(fast, explain), name| Parser(fast, |input, start| Parse.label(input, start, explain, name))

		## Try `parser1`, and `parser2` only if `parser1` failed without consuming
		## anything. A failure further in is committed and returned as is. If
		## both fail without consuming anything, the error expects either.
		or_else : Parser(a), Parser(a) -> Parser(a)
		or_else = |Parser(fast1, explain1), Parser(fast2, explain2)| Parser(
			or_else_step(fast1, fast2, fast_pos, |_, pos2, _| pos2),
			or_else_step(
				explain1,
				explain2,
				explain_pos,
				|NoMatch(failure1), NoMatch(failure2), start| if (failure2.pos == start) NoMatch({ ..failure2, expected: failure1.expected.concat(failure2.expected) }) else NoMatch(failure2),
			),
		)

		## Report any failure of `parser` as failing at its start, with no label,
		## so `or_else` and `optional` can backtrack over a partial match.
		attempt : Parser(a) -> Parser(a)
		attempt = |Parser(fast, explain)| Parser(
			attempt_step(fast, |_, start| start),
			attempt_step(explain, |NoMatch(failure), start| NoMatch({ ..failure, pos: start, label: "" })),
		)

		## Run `parser`, or produce `default` without consuming anything if it
		## fails at its start.
		optional : Parser(a), a -> Parser(a)
		optional = |parser, default| parser.or_else(succeed(default))

		## Run `parser` and produce the bytes it consumed instead of its value.
		recognize : Parser(a) -> Parser(List(U8))
		recognize = |Parser(fast, explain)| Parser(recognize_step(fast), recognize_step(explain))

		## Zero or more `item`s, until one fails without consuming anything. If an
		## item fails after consuming input, so does `many`. An item that succeeds
		## without consuming anything ends the list, so it cannot repeat forever.
		many : Parser(a) -> Parser(List(a))
		many = |Parser(fast, explain)| Parser(
			|input, start| Parse.many_loop(input, start, fast, fast_pos),
			|input, start| Parse.many_loop(input, start, explain, explain_pos),
		)

		## Choose the parser to run from the next byte, as a `match` on
		## `Parse.at` does in direct style. Faster than trying alternatives with
		## `or_else` when the next byte decides, and only the chosen parser is
		## built. At the end of the input the byte is 0. A failure reports what
		## the chosen parser expected, where `or_else` would list every
		## alternative, so add a `label` to say what the choice was between.
		##
		##     Parser.dispatch(|char| match char {
		##         '[' => array
		##         '"' => string
		##         _ => number
		##     })
		dispatch : (U8 -> Parser(a)) -> Parser(a)
		dispatch = |choose| Parser(
			|input, start| fast_of(choose(Parse.at(input, start)))(input, start),
			|input, start| Parser.to_direct(choose(Parse.at(input, start)))(input, start),
		)

		## A parser built only when it runs, for recursive grammars: a parser
		## that contains itself, such as a JSON value inside an array, refers
		## to itself through `lazy(value)`, where `value : {} -> Parser(a)`.
		##
		## `thunk` runs every time the parser does, so whatever it builds is
		## rebuilt on every call. Build sub-parsers outside it, as top-level
		## values, and choose between alternatives with `dispatch`, which builds
		## only the alternative it runs, rather than `or_else`.
		lazy : ({} -> Parser(a)) -> Parser(a)
		lazy = |thunk| Parser(
			|input, start| fast_of(thunk({}))(input, start),
			|input, start| Parser.to_direct(thunk({}))(input, start),
		)

		## One or more `item`s separated by `separator`. Stops before a separator
		## that is not followed by an item, so a trailing separator is left
		## unconsumed; follow with `skip(eof)` to reject leftover input. An item
		## or separator that fails after consuming input fails the whole list.
		sep_by1 : Parser(a), Parser(b) -> Parser(List(a))
		sep_by1 = |Parser(fast_item, explain_item), Parser(fast_separator, explain_separator)| Parser(
			|input, start| Parse.sep_loop(input, start, fast_item, end_step(fast_separator), fast_pos),
			|input, start| Parse.sep_loop(input, start, explain_item, end_step(explain_separator), explain_pos),
		)

		# ======================================================================#
		# Helpers for the primitives
		# ======================================================================#

		## Like `Parse.skip_while1`, failing with only the position.
		scan_while1 : Parse.Bytes, Parse.Pos, (U8 -> Bool) -> Try(Parse.Pos, Parse.Pos)
		scan_while1 = |input, start, predicate| {
			end = Parse.skip_while(input, start, predicate)

			if (end > start) Ok(end) else Err(start)
		}

		## Like `Parse.unsigned`, failing with only the position.
		scan_unsigned1 : Fast(I64)
		scan_unsigned1 = |input, start| {
			(end, value) = Parse.scan_unsigned(input, start)

			if (end > start) Ok((end, value)) else Err(start)
		}

		## One or more bytes matching `predicate` as a `Str`, with `explain` as
		## the explain version, which must accept the same input.
		str_while : (U8 -> Bool), Parse.Parser(Str) -> Parser(Str)
		str_while = |predicate, explain| Parser(
			|input, start| {
				end = Parser.scan_while1(input, start, predicate)?
				Ok((end, Parse.to_str(input, start, end)))
			},
			explain,
		)
	}
}

# ==========================================================================#
# Steps: each combinator written once, for either version
# ==========================================================================#

## A parser function that fails with `e`: a fast version (`Fast(a)`, failing
## with its position) or an explain version (`Parse.Parser(a)`).
Step(a, e) : Parse.Bytes, Parse.Pos -> Try((Parse.Pos, a), e)

## Where a fast version failed.
fast_pos : Parse.Pos -> Parse.Pos
fast_pos = |pos| pos

## Where an explain version failed.
explain_pos : Parse.Error -> Parse.Pos
explain_pos = |NoMatch(failure)| failure.pos

## The fast version of `parser`; `Parser.to_direct` gives the explain version.
fast_of : Parser(a) -> Fast(a)
fast_of = |Parser(fast, _)| fast

map_step : Step(a, e), (a -> b) -> Step(b, e)
map_step = |parser, f| |input, start| {
	(end, value) = parser(input, start)?
	Ok((end, f(value)))
}

both_step : Step(a, e), Step(b, e) -> Step((a, b), e)
both_step = |parser1, parser2| |input, start| {
	(middle, value1) = parser1(input, start)?
	(end, value2) = parser2(input, middle)?
	Ok((end, (value1, value2)))
}

keep_step : Step((a -> b), e), Step(a, e) -> Step(b, e)
keep_step = |parser_fn, parser_arg| |input, start| {
	(middle, f) = parser_fn(input, start)?
	(end, arg) = parser_arg(input, middle)?
	Ok((end, f(arg)))
}

skip_step : Step(a, e), Step(b, e) -> Step(a, e)
skip_step = |parser1, parser2| |input, start| {
	(middle, value1) = parser1(input, start)?
	(end, _) = parser2(input, middle)?
	Ok((end, value1))
}

drop_step : Step(a, e), Step(b, e) -> Step(b, e)
drop_step = |parser1, parser2| |input, start| {
	(middle, _) = parser1(input, start)?
	parser2(input, middle)
}

## `pos_of` says where a failure happened, and `merge` combines the first
## failure, which was at `start`, with the second.
or_else_step : Step(a, e), Step(a, e), (e -> Parse.Pos), (e, e, Parse.Pos -> e) -> Step(a, e)
or_else_step = |parser1, parser2, pos_of, merge| |input, start| {
	match parser1(input, start) {
		Ok(result) => Ok(result)
		Err(error1) if pos_of(error1) == start => parser2(input, start).map_err(|error2| merge(error1, error2, start))

		Err(error1) => Err(error1)
	}
}

## `reset` moves a failure to the start.
attempt_step : Step(a, e), (e, Parse.Pos -> e) -> Step(a, e)
attempt_step = |parser, reset| |input, start| {
	match parser(input, start) {
		Ok(result) => Ok(result)
		Err(error) => Err(reset(error, start))
	}
}

recognize_step : Step(a, e) -> Step(List(U8), e)
recognize_step = |parser| |input, start| {
	(end, _) = parser(input, start)?
	Ok((end, input.sublist({ start, len: end - start })))
}

## Only where `parser` ended, for `Parse.sep_loop`.
end_step : Step(a, e) -> (Parse.Bytes, Parse.Pos -> Try(Parse.Pos, e))
end_step = |parser| |input, start| parser(input, start).map_ok(|(end, _)| end)
