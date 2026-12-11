import parse.Combinator exposing [Parser]
import parse.Parse

## Lines with a shared prefix and three alternatives, decided by their first
## byte, producing names and numbers:
##
##     NAME is at X,Y
##     NAME is +DX,-DY from OTHER
##     NAME is between A and B
Points :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| Ok(checksum(Parse.lines(input, Direct.line)?))

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| Ok(checksum(Parser.lines(input, Combined.line)?))
}

Point := [
	At({ name : Str, x : I64, y : I64 }),
	From({ name : Str, dx : I64, dy : I64, from : Str }),
	Between({ name : Str, a : Str, b : Str }),
]

checksum : List(Point) -> Str
checksum = |points| {
	var $numbers = 0
	var $letters = 0

	for point in points {
		match point {
			At({ name, x, y }) => {
				$numbers = $numbers + x + y
				$letters = $letters + name.count_utf8_bytes()
			}

			From({ name, dx, dy, from }) => {
				$numbers = $numbers + dx * 3 + dy * 7
				$letters = $letters + name.count_utf8_bytes() + from.count_utf8_bytes() * 3
			}

			Between({ name, a, b }) => {
				$letters = $letters + name.count_utf8_bytes() + a.count_utf8_bytes() * 5 + b.count_utf8_bytes() * 7
			}
		}
	}

	"${points.len().to_str()} ${$numbers.to_str()} ${$letters.to_str()}"
}

Direct := {}.{
	lit_is = "is".to_utf8()
	lit_at = "at".to_utf8()
	lit_and = "and".to_utf8()
	lit_from = "from".to_utf8()
	lit_between = "between".to_utf8()

	line : Parse.Parser(Point)
	line = |input, start| {
		var $pos = start
		($pos, name) = Parse.uppercase(input, $pos)?
		$pos = Parse.spaces1(input, $pos)?
		$pos = Parse.string(input, $pos, lit_is)?
		$pos = Parse.spaces1(input, $pos)?

		match Parse.at(input, $pos) {
			'a' => at(input, $pos, name)
			'b' => between(input, $pos, name)
			_ => from(input, $pos, name)
		}
	}

	at = |input, start, name| {
		var $pos = start
		$pos = Parse.string(input, $pos, lit_at)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, x) = Parse.unsigned(input, $pos)?
		$pos = Parse.byte(input, $pos, ',')?
		($pos, y) = Parse.unsigned(input, $pos)?

		Ok(($pos, Point.At({ name, x, y })))
	}

	between = |input, start, name| {
		var $pos = start
		$pos = Parse.string(input, $pos, lit_between)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, a) = Parse.uppercase(input, $pos)?
		$pos = Parse.spaces1(input, $pos)?
		$pos = Parse.string(input, $pos, lit_and)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, b) = Parse.uppercase(input, $pos)?

		Ok(($pos, Point.Between({ name, a, b })))
	}

	from = |input, start, name| {
		var $pos = start
		($pos, dx) = Parse.signed(input, $pos)?
		$pos = Parse.byte(input, $pos, ',')?
		($pos, dy) = Parse.signed(input, $pos)?
		$pos = Parse.spaces1(input, $pos)?
		$pos = Parse.string(input, $pos, lit_from)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, from_name) = Parse.uppercase(input, $pos)?

		Ok(($pos, Point.From({ name, dx, dy, from: from_name })))
	}
}

Combined := {}.{
	at : Parser((Str -> Point))
	at =
		Parser.succeed(|x| |y| |name| Point.At({ name, x, y }))
			.skip(Parser.string("at"))
			.skip(Parser.spaces1)
			.keep(Parser.unsigned)
			.skip(Parser.byte(','))
			.keep(Parser.unsigned)

	between : Parser((Str -> Point))
	between =
		Parser.succeed(|a| |b| |name| Point.Between({ name, a, b }))
			.skip(Parser.string("between"))
			.skip(Parser.spaces1)
			.keep(Parser.uppercase)
			.skip(Parser.spaces1)
			.skip(Parser.string("and"))
			.skip(Parser.spaces1)
			.keep(Parser.uppercase)

	from : Parser((Str -> Point))
	from =
		Parser.succeed(|dx| |dy| |from_name| |name| Point.From({ name, dx, dy, from: from_name }))
			.keep(Parser.signed)
			.skip(Parser.byte(','))
			.keep(Parser.signed)
			.skip(Parser.spaces1)
			.skip(Parser.string("from"))
			.skip(Parser.spaces1)
			.keep(Parser.uppercase)

	line : Parser(Point)
	line =
		Parser.succeed(|name| |make| make(name))
			.keep(Parser.uppercase)
			.skip(Parser.spaces1)
			.skip(Parser.string("is"))
			.skip(Parser.spaces1)
			.keep(at.or_else(between).or_else(from))
}
