import parse.Combinator exposing [Parser]
import parse.Parse

## JSON documents: recursive, whitespace everywhere, strings with escapes,
## and floating-point numbers. Both styles choose a value by its first byte.
## Strings keep their escapes as written, and anything number-like that `F64`
## cannot read becomes 0, in both styles.
JsonDoc :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| {
		document = |bytes, start| {
			(end, value) = Direct.value(bytes, start)?
			Ok((Parse.eof(bytes, end)?, value))
		}

		finish(Parse.run(input, document))
	}

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| finish(Parser.run(input, Combined.value({}).skip(Parser.eof)))
}

Value := [Null, Bool(Bool), Number(F64), String(Str), Array(List(Value)), Object(List((Str, Value)))]

finish : Try((Parse.Pos, Value), Parse.Error) -> Try(Str, [ParseError(Str)])
finish = |result| {
	match result {
		Ok((_, value)) => {
			(count, letters, sum) = checksum(value)
			Ok("${count.to_str()} ${letters.to_str()} ${sum.to_str()}")
		}

		Err(NoMatch({ pos, .. })) => Err(ParseError("JSON parse failed at byte ${pos.to_str()}"))
	}
}

## How many values, how many bytes in strings and keys, and the sum of the numbers.
checksum : Value -> (U64, U64, F64)
checksum = |value| {
	match value {
		Null | Bool(_) => (1, 0, 0)
		Number(number) => (1, 0, number)
		String(str) => (1, str.count_utf8_bytes(), 0)
		Array(items) => {
			items.fold(
				(1, 0, 0),
				|(count, letters, sum), item| {
					(c, l, s) = checksum(item)
					(count + c, letters + l, sum + s)
				},
			)
		}

		Object(members) => {
			members.fold(
				(1, 0, 0),
				|(count, letters, sum), (key, item)| {
					(c, l, s) = checksum(item)
					(count + c, letters + key.count_utf8_bytes() + l, sum + s)
				},
			)
		}
	}
}

is_number_char : U8 -> Bool
is_number_char = |char| Parse.is_digit(char) or char == '-' or char == '+' or char == '.' or char == 'e' or char == 'E'

to_number : List(U8) -> Value
to_number = |bytes| {
	match F64.from_utf8_prefix(bytes) {
		Ok({ value, rest: [] }) => Number(value)
		_ => Number(0)
	}
}

Direct := {}.{
	lit_true = "true".to_utf8()
	lit_false = "false".to_utf8()
	lit_null = "null".to_utf8()

	ws : Parse.Bytes, Parse.Pos -> Parse.Pos
	ws = |input, pos| Parse.skip_while(input, pos, Parse.is_space)

	## A value and the whitespace around it.
	value : Parse.Parser(Value)
	value = |input, start| {
		pos = Direct.ws(input, start)

		(end, json) = match Parse.at(input, pos) {
			'{' => Direct.object(input, pos)
			'[' => Direct.array(input, pos)
			'"' => Direct.string(input, pos).map_ok(|(e, str)| (e, Value.String(str)))
			't' => Parse.string(input, pos, lit_true).map_ok(|e| (e, Value.Bool(True)))
			'f' => Parse.string(input, pos, lit_false).map_ok(|e| (e, Value.Bool(False)))
			'n' => Parse.string(input, pos, lit_null).map_ok(|e| (e, Value.Null))
			_ => Parse.take_while1(input, pos, is_number_char).map_ok(|(e, bytes)| (e, to_number(bytes)))
		}?

		Ok((Direct.ws(input, end), json))
	}

	array : Parse.Parser(Value)
	array = |input, start| {
		pos = Direct.ws(input, Parse.byte(input, start, '[')?)

		if Parse.at(input, pos) == ']' {
			Ok((pos + 1, Value.Array([])))
		} else {
			(end, items) = Parse.sep_by1(input, pos, Direct.value, |i, p| Parse.byte(i, p, ','))?
			Ok((Parse.byte(input, end, ']')?, Value.Array(items)))
		}
	}

	object : Parse.Parser(Value)
	object = |input, start| {
		pos = Direct.ws(input, Parse.byte(input, start, '{')?)

		if Parse.at(input, pos) == '}' {
			Ok((pos + 1, Value.Object([])))
		} else {
			(end, members) = Parse.sep_by1(input, pos, Direct.member, |i, p| Parse.byte(i, p, ','))?
			Ok((Parse.byte(input, end, '}')?, Value.Object(members)))
		}
	}

	member : Parse.Parser((Str, Value))
	member = |input, start| {
		(after_key, key) = Direct.string(input, Direct.ws(input, start))?
		colon = Parse.byte(input, Direct.ws(input, after_key), ':')?
		(end, item) = Direct.value(input, colon)?
		Ok((end, (key, item)))
	}

	## A string's contents, with escapes as written.
	string : Parse.Parser(Str)
	string = |input, start| {
		content = Parse.byte(input, start, '"')?
		var $pos = content

		while True {
			$pos = Parse.skip_while(input, $pos, |char| char != '"' and char != '\\')

			match Parse.at(input, $pos) {
				'"' => break
				'\\' if $pos + 1 < input.len() => {
					$pos = $pos + 2
				}

				_ => return Parse.fail_expecting($pos, Byte('"'))
			}
		}

		Ok(($pos + 1, Parse.to_str(input, content, $pos)))
	}
}

Combined := {}.{
	ws : Parser({})
	ws = Parser.skip_while(Parse.is_space)

	any_byte : Parser({})
	any_byte = Parser.from_direct(|input, pos| if (pos < input.len()) Ok((pos + 1, {})) else Parse.fail_expecting(pos, Description("any byte")))

	string : Parser(Str)
	string =
		Parser.byte('"')
			.drop(
				Parser.skip_while1(|char| char != '"' and char != '\\')
					.or_else(Parser.byte('\\').skip(any_byte))
					.many()
					.recognize(),
			)
			.skip(Parser.byte('"'))
			.map(Str.from_utf8_lossy)

	literal : Str, Value -> Parser(Value)
	literal = |word, result| Parser.string(word).map(|_| result)

	# Built here rather than in `value`, which `lazy` rebuilds on every call.
	lit_true = literal("true", Value.Bool(True))
	lit_false = literal("false", Value.Bool(False))
	lit_null = literal("null", Value.Null)
	string_value = string.map(|str| Value.String(str))
	number = Parser.take_while1(is_number_char).map(to_number)

	array : Parser(Value)
	array =
		Parser.byte('[')
			.drop(ws)
			.drop(
				Parser.byte(']').map(|_| Value.Array([]))
					.or_else(Parser.lazy(Combined.value).sep_by1(Parser.byte(',')).skip(Parser.byte(']')).map(|items| Value.Array(items))),
			)

	member : Parser((Str, Value))
	member =
		Parser.succeed(|key| |item| (key, item))
			.skip(ws)
			.keep(string)
			.skip(ws)
			.skip(Parser.byte(':'))
			.keep(Parser.lazy(Combined.value))

	object : Parser(Value)
	object =
		Parser.byte('{')
			.drop(ws)
			.drop(
				Parser.byte('}').map(|_| Value.Object([]))
					.or_else(member.sep_by1(Parser.byte(',')).skip(Parser.byte('}')).map(|members| Value.Object(members))),
			)

	## A value and the whitespace around it.
	value : {} -> Parser(Value)
	value = |{}|
		ws
			.drop(
				Parser.dispatch(
					|char| match char {
						'{' => object
						'[' => array
						'"' => string_value
						't' => lit_true
						'f' => lit_false
						'n' => lit_null
						_ => number
					},
				),
			)
			.skip(ws)
}
