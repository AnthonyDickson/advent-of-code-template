## Direct-style parsing primitives over UTF-8 bytes.
##
## Every parser is a plain function of the input bytes and a start position.
## Parsers that produce a value return `Ok((end, value))`, and parsers that only
## match return `Ok(end)`, where `end` is the position just past what they
## consumed. A failure is `Err(NoMatch({ pos, label, expected }))`, made with
## `fail` or `fail_expecting`, where `pos` is the byte that did not match
## (`pos == input.len()` means the input ran out). Compose them by calling them
## in sequence with `?`, passing each `end` on as the next start.
Parse :: [].{

	## Something a parser expected to find, for error messages.
	Expected : [Byte(U8), String(Bytes), Description(Str)]

	## Where and why a parser failed: `pos` is the byte that did not match,
	## `label` names the innermost `label`led parser that had consumed input
	## before failing (or is empty), and `expected` lists what would have
	## matched at `pos`.
	Failure : { pos : Pos, label : Str, expected : List(Expected) }

	Error : [NoMatch(Failure)]

	## The input, as UTF-8 bytes.
	Bytes : List(U8)

	## A position in the input.
	Pos : U64

	## A parser that produces a value: `Ok((end, value))`.
	Parser(a) : Bytes, Pos -> Try((Pos, a), Error)

	## A parser that only matches: `Ok(end)`.
	Matcher : Bytes, Pos -> Try(Pos, Error)

	# ==========================================================================#
	# Failing
	# ==========================================================================#

	## Fail at `pos`, without saying what was expected.
	fail : Pos -> Try(a, Error)
	fail = |pos| Err(NoMatch({ pos, label: "", expected: [] }))

	## Fail at `pos`, expecting `expected`, as in
	## `Parse.fail_expecting(pos, Description("a coordinate"))`.
	fail_expecting : Pos, Expected -> Try(a, Error)
	fail_expecting = |pos, expected| Err(NoMatch({ pos, label: "", expected: [expected] }))

	# ==========================================================================#
	# Scanners: never fail, and return where they stopped
	# ==========================================================================#

	## The byte at `pos`, or 0 past the end of the input.
	at : Bytes, Pos -> U8
	at = |input, pos| input.get(pos) ?? 0

	## Skip zero or more bytes matching `predicate`. Never fails.
	skip_while : Bytes, Pos, (U8 -> Bool) -> Pos
	skip_while = |input, start, predicate| {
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

	## How far `literal` matches from `start`: `start + literal.len()` if it all
	## does, or else the position of the first byte that differs.
	scan_string : Bytes, Pos, Bytes -> Pos
	scan_string = |input, start, literal| {
		var $i = 0

		while $i < literal.len() {
			pos = start + $i

			if pos >= input.len() or Parse.at(input, pos) != Parse.at(literal, $i) {
				return pos
			}

			$i = $i + 1
		}

		start + literal.len()
	}

	## Read decimal digits from `start`, as many as there are (perhaps none).
	## Crashes if the number overflows an `I64`.
	scan_unsigned : Bytes, Pos -> (Pos, I64)
	scan_unsigned = |input, start| {
		var $pos = start
		var $value = 0

		while $pos < input.len() and Parse.is_digit(Parse.at(input, $pos)) {
			$value = $value * 10 + (Parse.at(input, $pos) - '0').to_i64()
			$pos = $pos + 1
		}

		($pos, $value)
	}

	is_lower : U8 -> Bool
	is_lower = |char| 'a' <= char and char <= 'z'

	is_upper : U8 -> Bool
	is_upper = |char| 'A' <= char and char <= 'Z'

	is_digit : U8 -> Bool
	is_digit = |char| '0' <= char and char <= '9'

	is_space : U8 -> Bool
	is_space = |char| char == ' ' or char == '\n' or char == '\r' or char == '\t'

	# ==========================================================================#
	# Matchers
	# ==========================================================================#

	## Skip one or more bytes matching `predicate`.
	skip_while1 : Bytes, Pos, (U8 -> Bool) -> Try(Pos, Error)
	skip_while1 = |input, start, predicate| Parse.while1(input, start, predicate, Description("a matching byte"))

	## Skip one or more bytes matching `predicate`, expecting `expected`.
	while1 : Bytes, Pos, (U8 -> Bool), Expected -> Try(Pos, Error)
	while1 = |input, start, predicate, expected| {
		end = Parse.skip_while(input, start, predicate)

		if (end > start) Ok(end) else Parse.fail_expecting(start, expected)
	}

	## Match exactly the byte `expected`.
	byte : Bytes, Pos, U8 -> Try(Pos, Error)
	byte = |input, pos, expected| {
		if pos < input.len() and Parse.at(input, pos) == expected {
			Ok(pos + 1)
		} else {
			Parse.fail_expecting(pos, Byte(expected))
		}
	}

	## Match exactly the bytes of `literal`, failing at the first byte that
	## differs. Convert the literal once, outside the parser, as in
	## `lit_is = "is".to_utf8()`: Roc stores a short `Str` inline, so converting
	## it on every call allocates.
	string : Bytes, Pos, Bytes -> Try(Pos, Error)
	string = |input, start, literal| {
		end = Parse.scan_string(input, start, literal)

		if (end == start + literal.len()) Ok(end) else Parse.fail_expecting(end, String(literal))
	}

	## Skip one or more spaces (`' '` only, not tabs or newlines).
	spaces1 : Matcher
	spaces1 = |input, start| Parse.while1(input, start, |char| char == ' ', Description("a space"))

	## Succeed only at the end of the input.
	eof : Matcher
	eof = |input, pos| if (pos == input.len()) Ok(pos) else Parse.fail_expecting(pos, Description("the end of the input"))

	# ==========================================================================#
	# Values
	# ==========================================================================#

	## One or more bytes matching `predicate`.
	take_while1 : Bytes, Pos, (U8 -> Bool) -> Try((Pos, Bytes), Error)
	take_while1 = |input, start, predicate| {
		end = Parse.skip_while1(input, start, predicate)?

		Ok((end, input.sublist({ start, len: end - start })))
	}

	## One or more bytes matching `predicate`, as a `Str`.
	str_while1 : Bytes, Pos, (U8 -> Bool) -> Try((Pos, Str), Error)
	str_while1 = |input, start, predicate| Parse.str_while(input, start, predicate, Description("a matching byte"))

	## One or more bytes matching `predicate` as a `Str`, expecting `expected`.
	str_while : Bytes, Pos, (U8 -> Bool), Expected -> Try((Pos, Str), Error)
	str_while = |input, start, predicate, expected| {
		end = Parse.while1(input, start, predicate, expected)?

		Ok((end, Parse.to_str(input, start, end)))
	}

	## The bytes from `start` up to `end`, as a `Str`.
	to_str : Bytes, Pos, Pos -> Str
	to_str = |input, start, end| Str.from_utf8_lossy(input.sublist({ start, len: end - start }))

	## One or more lowercase ASCII letters, as a `Str`.
	lowercase : Parser(Str)
	lowercase = |input, start| Parse.str_while(input, start, Parse.is_lower, Description("a lowercase letter"))

	## One or more uppercase ASCII letters, as a `Str`.
	uppercase : Parser(Str)
	uppercase = |input, start| Parse.str_while(input, start, Parse.is_upper, Description("an uppercase letter"))

	## One or more decimal digits, as an `I64`. Crashes on overflow.
	unsigned : Parser(I64)
	unsigned = |input, start| {
		(end, value) = Parse.scan_unsigned(input, start)

		if (end > start) Ok((end, value)) else Parse.fail_expecting(start, Description("a digit"))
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
			_ => {
				(end, value) = Parse.scan_unsigned(input, start)

				if end > start {
					Ok((end, value))
				} else {
					Err(NoMatch({ pos: start, label: "", expected: [Description("a digit"), Byte('+'), Byte('-')] }))
				}
			}
		}
	}

	# ==========================================================================#
	# Combinators
	# ==========================================================================#

	## Run `parser`, naming it `name` in the error if it fails.
	##
	## If it fails after consuming input, the error says it failed in `name`,
	## and the innermost such name is the one reported. If it fails at its
	## start, the error says `name` was expected instead, so an alternative
	## that never began does not claim the error.
	label : Bytes, Pos, Parser(a), Str -> Try((Pos, a), Error)
	label = |input, start, parser, name| {
		result = parser(input, start)

		match result {
			Err(NoMatch(failure)) if failure.pos == start => Err(NoMatch({ ..failure, expected: [Description(name)] }))
			Err(NoMatch(failure)) if failure.label.is_empty() => Err(NoMatch({ ..failure, label: name }))
			_ => result
		}
	}

	## Run `parser` and produce the bytes it consumed instead of its value.
	recognize : Bytes, Pos, Parser(a) -> Try((Pos, Bytes), Error)
	recognize = |input, start, parser| {
		(end, _) = parser(input, start)?

		Ok((end, input.sublist({ start, len: end - start })))
	}

	## Zero or more `item`s, until one fails without consuming anything. If an
	## item fails after consuming input, so does `many`. An item that succeeds
	## without consuming anything ends the list, so it cannot repeat forever.
	many : Bytes, Pos, Parser(a) -> Try((Pos, List(a)), Error)
	many = |input, start, item| Parse.many_loop(input, start, item, |NoMatch(failure)| failure.pos)

	## The loop behind `many`, for any error type: `pos_of` says where an error
	## happened, to tell a clean stop from a failure part-way through an item.
	many_loop : Bytes, Pos, (Bytes, Pos -> Try((Pos, a), e)), (e -> Pos) -> Try((Pos, List(a)), e)
	many_loop = |input, start, item, pos_of| {
		var $pos = start
		var $items = []

		while True {
			match item(input, $pos) {
				Ok((end, value)) => {
					$items = $items.append(value)

					# An item that consumes nothing would match forever.
					if end == $pos {
						break
					}

					$pos = end
				}

				Err(error) => {
					if pos_of(error) == $pos {
						break
					}

					return Err(error)
				}
			}
		}

		Ok(($pos, $items))
	}

	## One or more `item`s separated by `separator`. Stops before a separator
	## that is not followed by an item, so a trailing separator is left
	## unconsumed. An item or separator that fails after consuming input fails
	## the whole list, as in `many`.
	sep_by1 : Bytes, Pos, Parser(a), Matcher -> Try((Pos, List(a)), Error)
	sep_by1 = |input, start, item, separator| Parse.sep_loop(input, start, item, separator, |NoMatch(failure)| failure.pos)

	## The loop behind `sep_by1`, for any error type, as `many_loop` is for `many`.
	sep_loop : Bytes, Pos, (Bytes, Pos -> Try((Pos, a), e)), (Bytes, Pos -> Try(Pos, e)), (e -> Pos) -> Try((Pos, List(a)), e)
	sep_loop = |input, start, item, separator, pos_of| {
		(first_end, first) = item(input, start)?
		var $pos = first_end
		var $items = [first]

		while True {
			after_separator = match separator(input, $pos) {
				Ok(end) => end
				Err(error) if pos_of(error) == $pos => break
				Err(error) => return Err(error)
			}

			match item(input, after_separator) {
				Ok((next_end, next)) => {
					$items = $items.append(next)
					$pos = next_end
				}

				Err(error) if pos_of(error) == after_separator => break
				Err(error) => return Err(error)
			}
		}

		Ok(($pos, $items))
	}

	# ==========================================================================#
	# Running
	# ==========================================================================#

	## Run `parser` on `str` from the start. It need not consume all of it:
	## follow it with `eof` for that.
	run : Str, Parser(a) -> Try((Pos, a), Error)
	run = |str, parser| parser(str.to_utf8(), 0)

	## Parse each line of `str` (trimmed, lines separated by `\n`) with
	## `line_parser`, which must stop at the end of its line. Stops at the first
	## line that fails, with a message showing that line and a caret under the
	## failing byte.
	##
	## The input is parsed in place rather than slicing out each line first,
	## which would scan every line twice, so `line_parser` sees the rest of the
	## input after its line: a parser that consumes `\n` (for example
	## `skip_while1(|char| char != ',')`) runs on into the next line, and `eof`
	## only matches at the end of the last line.
	lines : Str, Parser(a) -> Try(List(a), [ParseError(Str)])
	lines = |str, line_parser| {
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

				Ok((end, _)) => return Err(ParseError(Parse.line_error(input, $start, $index, Parse.end_of_line_failure(end))))
				Err(NoMatch(failure)) => return Err(ParseError(Parse.line_error(input, $start, $index, failure)))
			}
		}

		Ok($values)
	}

	## The failure when a line parser stopped at `pos`, before the end of the line.
	end_of_line_failure : Pos -> Failure
	end_of_line_failure = |pos| { pos, label: "", expected: [Description("the end of the line")] }

	## The bytes of `str` with trailing whitespace dropped, and the position of
	## the first byte that is not leading whitespace: `str.trim()` without
	## copying the input.
	trimmed : Str -> (Pos, Bytes)
	trimmed = |str| {
		bytes = str.to_utf8()
		first = Parse.skip_while(bytes, 0, Parse.is_space)
		var $len = bytes.len()

		while $len > first and Parse.is_space(Parse.at(bytes, $len - 1)) {
			$len = $len - 1
		}

		(first, bytes.sublist({ start: 0, len: $len }))
	}

	## How many lines `lines` will parse from `first` on, so it can size its
	## result list once: growing the list as it goes touches about twice the
	## memory, and on a large input the page faults cost as much as parsing.
	count_lines : Bytes, Pos -> U64
	count_lines = |input, first| {
		var $count = if (first < input.len()) 1 else 0
		var $pos = first

		while $pos < input.len() {
			if Parse.at(input, $pos) == '\n' {
				$count = $count + 1
			}

			$pos = $pos + 1
		}

		$count
	}

	## The error for a failure in the line starting at `line_start`, when
	## `input` is the whole input rather than one line.
	line_error : Bytes, Pos, U64, Failure -> Str
	line_error = |input, line_start, index, failure| {
		line_end = Parse.skip_while(input, line_start, |char| char != '\n')
		line = input.sublist({ start: line_start, len: line_end - line_start })

		Parse.format_error(line, index, { ..failure, pos: failure.pos - line_start })
	}

	## Show `line` with a caret under the failing position, naming the label
	## and what was expected if known. `index` and the position are 0-based,
	## and the message gives them 1-based, as editors count them.
	format_error : Bytes, U64, Failure -> Str
	format_error = |line, index, failure| {
		pos = failure.pos
		labelled = if (failure.label.is_empty()) "" else " in ${failure.label}"
		expecting = if (failure.expected.is_empty()) "" else ", expected ${Parse.describe(failure.expected)}"

		unexpected = match line.get(pos) {
			Ok(char) => "'${Str.from_utf8_lossy([char])}'"
			Err(OutOfBounds) => "end of line"
		}

		\\Unexpected ${unexpected}${labelled} at line ${(index + 1).to_str()}, column ${(pos + 1).to_str()}${expecting}:
		\\${Str.from_utf8_lossy(line)}
		\\${Str.repeat(" ", pos)}^
	}

	## `expected` as English: `',', "at" or a digit`, without repeats.
	describe : List(Expected) -> Str
	describe = |expected| {
		var $names = []

		for item in expected {
			name = match item {
				Byte(char) => "'${Str.from_utf8_lossy([char])}'"
				String(literal) => "\"${Str.from_utf8_lossy(literal)}\""
				Description(description) => description
			}

			if !$names.contains(name) {
				$names = $names.append(name)
			}
		}

		match $names.last() {
			Ok(last) if $names.len() > 1 => "${Str.join_with($names.drop_last(1), ", ")} or ${last}"
			Ok(last) => last
			Err(_) => ""
		}
	}
}
