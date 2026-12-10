## Direct-style parsing primitives over UTF-8 bytes.
##
## Every parser is a plain function of the input bytes and a start position.
## Parsers that produce a value return `Ok((end, value))`, and parsers that only
## match return `Ok(end)`, where `end` is the position just past what they
## consumed. A failure is `Err(NoMatch(pos))` with the position of the byte that
## did not match (`pos == input.len()` means the input ran out). Compose them by
## calling them in sequence with `?`, passing each `end` on as the next start.
Parse :: [].{
	Error : [NoMatch(U64)]

	## The input, as UTF-8 bytes.
	Bytes : List(U8)

	## A position in the input.
	Pos : U64

	## A parser that produces a value: `Ok((end, value))`.
	Parser(a) : Bytes, Pos -> Try((Pos, a), Error)

	## A parser that only matches: `Ok(end)`.
	Matcher : Bytes, Pos -> Try(Pos, Error)

	# ==========================================================================#
	# Bytes
	# ==========================================================================#

	## The byte at `pos`, or 0 past the end of the input.
	at : Bytes, Pos -> U8
	at = |input, pos| input.get(pos) ?? 0

	## Skip zero or more bytes matching `predicate`. Never fails.
	take_while : Bytes, Pos, (U8 -> Bool) -> Pos
	take_while = |input, start, predicate| {
		var $pos = start

		while $pos < input.len() {
			if predicate(Parse.at(input, $pos)) {
				$pos = $pos + 1
			} else {
				break
			}
		}

		$pos
	}

	## Skip one or more bytes matching `predicate`.
	take_while1 : Bytes, Pos, (U8 -> Bool) -> Try(Pos, Error)
	take_while1 = |input, start, predicate| {
		end = Parse.take_while(input, start, predicate)

		if (end > start) Ok(end) else Err(NoMatch(start))
	}

	## Match exactly the byte `expected`.
	byte : Bytes, Pos, U8 -> Try(Pos, Error)
	byte = |input, pos, expected| {
		if pos < input.len() and Parse.at(input, pos) == expected {
			Ok(pos + 1)
		} else {
			Err(NoMatch(pos))
		}
	}

	## Match exactly the bytes of `literal`, failing at the first byte that differs.
	lit : Bytes, Pos, Bytes -> Try(Pos, Error)
	lit = |input, start, literal| {
		var $i = 0

		while $i < literal.len() {
			pos = start + $i

			if pos >= input.len() or Parse.at(input, pos) != Parse.at(literal, $i) {
				return Err(NoMatch(pos))
			}

			$i = $i + 1
		}

		Ok(start + literal.len())
	}

	## Skip one or more spaces (`' '` only, not tabs or newlines).
	spaces1 : Matcher
	spaces1 = |input, start| Parse.take_while1(input, start, |char| char == ' ')

	## Succeed only at the end of the input.
	end_of_input : Matcher
	end_of_input = |input, pos| if (pos == input.len()) Ok(pos) else Err(NoMatch(pos))

	# ==========================================================================#
	# Values
	# ==========================================================================#

	## One or more bytes matching `predicate`, as a `Str`.
	str_while1 : Bytes, Pos, (U8 -> Bool) -> Try((Pos, Str), Error)
	str_while1 = |input, start, predicate| {
		end = Parse.take_while1(input, start, predicate)?

		Ok((end, Str.from_utf8_lossy(input.sublist({ start, len: end - start }))))
	}

	## One or more lowercase ASCII letters, as a `Str`.
	lowercase : Parser(Str)
	lowercase = |input, start| Parse.str_while1(input, start, Parse.is_upper)

	## One or more uppercase ASCII letters, as a `Str`.
	uppercase : Parser(Str)
	uppercase = |input, start| Parse.str_while1(input, start, Parse.is_upper)

	## One or more decimal digits, as an `I64`. Crashes on overflow.
	unsigned : Parser(I64)
	unsigned = |input, start| {
		var $pos = start
		var $value = 0

		while $pos < input.len() and Parse.is_digit(Parse.at(input, $pos)) {
			$value = $value * 10 + (Parse.at(input, $pos) - '0').to_i64()
			$pos = $pos + 1
		}

		if ($pos > start) Ok(($pos, $value)) else Err(NoMatch(start))
	}

	## An optionally signed (`+` or `-`) decimal number, as an `I64`.
	signed : Parser(I64)
	signed = |input, start| {
		match Parse.at(input, start) {
			'-' => {
				(end, value) = Parse.unsigned(input, start + 1)?
				Ok((end, -value))
			}

			'+' => Parse.unsigned(input, start + 1)
			_ => Parse.unsigned(input, start)
		}
	}

	is_lower : U8 -> Bool
	is_lower = |char| 'a' <= char and char <= 'z'

	is_upper : U8 -> Bool
	is_upper = |char| 'A' <= char and char <= 'Z'

	is_digit : U8 -> Bool
	is_digit = |char| '0' <= char and char <= '9'

	# ==========================================================================#
	# Combinators
	# ==========================================================================#

	## One or more `item`s separated by `separator`. Stops before a separator
	## that is not followed by an item, so a trailing separator is left unconsumed.
	sep_by1 : Bytes, Pos, Parser(a), Matcher -> Try((Pos, List(a)), Error)
	sep_by1 = |input, start, item, separator| {
		(first_end, first) = item(input, start)?
		var $pos = first_end
		var $items = [first]

		while $pos < input.len() {
			match separator(input, $pos) {
				Ok(after_separator) => {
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
	}

	# ==========================================================================#
	# Running
	# ==========================================================================#

	## Parse each line of `str` (trimmed, split on `\n`) with `line_parser`,
	## which must consume the whole line. Stops at the first line that fails,
	## with a message showing that line and a caret under the failing byte.
	lines : Str, Parser(a) -> Try(List(a), [ParseError(Str)])
	lines = |str, line_parser| {
		var $values = []

		for (index, line) in str.trim().to_utf8().split_on('\n').iter().with_index() {
			result = match line_parser(line, 0) {
				Ok((end, value)) => if (end == line.len()) Ok(value) else Err(NoMatch(end))
				Err(error) => Err(error)
			}

			match result {
				Ok(value) => {
					$values = $values.append(value)
				}

				Err(NoMatch(pos)) => return Err(ParseError(Parse.format_error(line, index, pos)))
			}
		}

		Ok($values)
	}

	## Show `line` with a caret under position `pos`. `index` and `pos` are
	## 0-based, and the message gives them 1-based, as editors count them.
	format_error : Bytes, U64, Pos -> Str
	format_error = |line, index, pos| {
		unexpected = match line.get(pos) {
			Ok(char) => "'${Str.from_utf8_lossy([char])}'"
			Err(OutOfBounds) => "end of line"
		}

		\\Unexpected ${unexpected} at line ${(index + 1).to_str()}, column ${(pos + 1).to_str()}:
		\\${Str.from_utf8_lossy(line)}
		\\${Str.repeat(" ", pos)}^
	}
}
