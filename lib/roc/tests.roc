app [] {
	parse: "./package/main.roc",
	roc: "0.1.0",
}

import parse.Combinator exposing [Parser]
import parse.Parse

bytes = |str| str.to_utf8()

# skip_while / skip_while1 / take_while1

expect Parse.skip_while(bytes("ABc"), 0, Parse.is_upper) == 2
expect Parse.skip_while(bytes("abc"), 0, Parse.is_upper) == 0
expect Parse.skip_while(bytes("AB"), 0, Parse.is_upper) == 2
expect Parse.skip_while1(bytes("ABc"), 0, Parse.is_upper) == Ok(2)
expect Parse.skip_while1(bytes("abc"), 1, Parse.is_upper) == Err(NoMatch(1))
expect Parse.take_while1(bytes("12a"), 0, Parse.is_digit) == Ok((2, ['1', '2']))
expect Parse.take_while1(bytes("a"), 0, Parse.is_digit) == Err(NoMatch(0))
expect Parse.str_while1(bytes("ab1"), 0, Parse.is_lower) == Ok((2, "ab"))

# byte / string / spaces1 / eof

expect Parse.byte(bytes(",1"), 0, ',') == Ok(1)
expect Parse.byte(bytes("1,"), 0, ',') == Err(NoMatch(0))
expect Parse.byte(bytes(""), 0, ',') == Err(NoMatch(0))
expect Parse.string(bytes("is at"), 0, bytes("is")) == Ok(2)
expect Parse.string(bytes("is"), 0, bytes("is")) == Ok(2)
expect Parse.string(bytes("it"), 0, bytes("is")) == Err(NoMatch(1))
expect Parse.string(bytes("i"), 0, bytes("is")) == Err(NoMatch(1))
expect Parse.spaces1(bytes("  x"), 0) == Ok(2)
expect Parse.spaces1(bytes("x"), 0) == Err(NoMatch(0))
expect Parse.spaces1(bytes("\tx"), 0) == Err(NoMatch(0))
expect Parse.eof(bytes("ab"), 2) == Ok(2)
expect Parse.eof(bytes("ab"), 1) == Err(NoMatch(1))

# uppercase / unsigned / signed

expect Parse.uppercase(bytes("SHOVEL is"), 0) == Ok((6, "SHOVEL"))
expect Parse.uppercase(bytes("shovel"), 0) == Err(NoMatch(0))
expect Parse.lowercase(bytes("shovel IS"), 0) == Ok((6, "shovel"))
expect Parse.lowercase(bytes("SHOVEL"), 0) == Err(NoMatch(0))
expect Parse.unsigned(bytes("10606,"), 0) == Ok((5, 10606))
expect Parse.unsigned(bytes("0"), 0) == Ok((1, 0))
expect Parse.unsigned(bytes("-1"), 0) == Err(NoMatch(0))
expect Parse.signed(bytes("-161 "), 0) == Ok((4, -161))
expect Parse.signed(bytes("+17"), 0) == Ok((3, 17))
expect Parse.signed(bytes("42"), 0) == Ok((2, 42))
expect Parse.signed(bytes("-x"), 0) == Err(NoMatch(1))

# sep_by1

comma = |input, pos| Parse.byte(input, pos, ',')

expect Parse.sep_by1(bytes("1,-2,3"), 0, Parse.signed, comma) == Ok((6, [1, -2, 3]))
expect Parse.sep_by1(bytes("7"), 0, Parse.signed, comma) == Ok((1, [7]))
expect Parse.sep_by1(bytes("1,2,"), 0, Parse.signed, comma) == Ok((3, [1, 2]))
expect Parse.sep_by1(bytes(",1"), 0, Parse.signed, comma) == Err(NoMatch(0))

# lines: a small grammar of `NAME = n,n,...` composed with `?`

assignment = |line, start| {
	(pos1, name) = Parse.uppercase(line, start)?
	pos2 = Parse.spaces1(line, pos1)?
	pos3 = Parse.byte(line, pos2, '=')?
	pos4 = Parse.spaces1(line, pos3)?
	(pos5, values) = Parse.sep_by1(line, pos4, Parse.signed, comma)?
	Ok((pos5, (name, values)))
}

expect Parse.lines("A = 1,2\nBC = -3\n", assignment) == Ok([("A", [1, 2]), ("BC", [-3])])
expect Parse.lines("A = 1", assignment) == Ok([("A", [1])])
expect Parse.lines("\n  A = 1  \n\n", assignment) == Ok([("A", [1])])
expect Parse.lines("", assignment) == Ok([])
expect Parse.run("A = 1,2!", assignment) == Ok((7, ("A", [1, 2])))

# a bad middle line fails the whole parse, pointing at the failing byte
expect {
	expected = Err(ParseError("Unexpected 'x' at line 2, column 5:\nB = x\n    ^"))
	actual = Parse.lines("A = 1\nB = x\nC = 3", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# trailing input after a valid line is an error, not silently dropped
expect {
	expected = Err(ParseError("Unexpected '!' at line 1, column 6:\nA = 1!\n     ^"))
	actual = Parse.lines("A = 1!", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# running out of input mid-line reports the end of the line
expect {
	expected = Err(ParseError("Unexpected end of line at line 1, column 4:\nA =\n   ^"))
	actual = Parse.lines("A =", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# a failure on a later line reports that line's number
expect {
	expected = Err(ParseError("Unexpected 'y' at line 3, column 1:\ny = 3\n^"))
	actual = Parse.lines("A = 1\nB = 2\ny = 3", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# ============================================================================#
# Combinator
# ============================================================================#

c_comma = Parser.byte(',')

c_spaces = Parser.spaces1

# the same `NAME = 1,-2,3` grammar, as combinators
c_assignment =
	Parser.succeed(|name| |values| (name, values))
		.keep(Parser.uppercase)
		.skip(c_spaces)
		.skip(Parser.byte('='))
		.skip(c_spaces)
		.keep(Parser.signed.sep_by1(c_comma))

expect Parser.run("AB = 1,-2,3", c_assignment) == Ok((11, ("AB", [1, -2, 3])))
expect Parser.run("AB = 1,2,", c_assignment.skip(Parser.eof)) == Err(NoMatch(8))
expect Parse.lines("A = 1,2\nBC = -3", c_assignment.to_direct()) == Ok([("A", [1, 2]), ("BC", [-3])])
expect Parse.lines("A = 1\nB = x", c_assignment.to_direct()) == Err(ParseError("Unexpected 'x' at line 2, column 5:\nB = x\n    ^"))

# primitives
expect Parser.run("12a", Parser.take_while1(Parse.is_digit)) == Ok((2, ['1', '2']))
expect Parser.run("betwixt", Parser.string("between")) == Err(NoMatch(4))
expect Parser.run("42", Parser.unsigned) == Ok((2, 42))
expect Parser.run("", Parser.eof) == Ok((0, {}))
expect Parser.run("  x", Parser.spaces1) == Ok((2, {}))
expect Parser.run("x", Parser.skip_while(Parse.is_digit)) == Ok((0, {}))
expect Parser.run("ab1", Parser.str_while1(Parse.is_lower)) == Ok((2, "ab"))
expect Parser.run("abc D", Parser.lowercase) == Ok((3, "abc"))
expect Parser.run("-12", Parser.signed) == Ok((3, -12))
expect Parser.run("ABC", Parser.from_direct(Parse.uppercase).map(|name| name.count_utf8_bytes())) == Ok((3, 3))

# `or_else` only tries the alternative when the first parser consumed nothing
at_or_and = Parser.string("at").map(|_| At).or_else(Parser.string("and").map(|_| And))
expect Parser.run("and", at_or_and) == Err(NoMatch(1))
expect Parser.run("b", Parser.byte('a').map(|_| A).or_else(Parser.byte('b').map(|_| B))) == Ok((1, B))

# `attempt` makes a partial match backtrackable
expect Parser.run("and", Parser.string("at").attempt().map(|_| At).or_else(Parser.string("and").map(|_| And))) == Ok((3, And))

# `optional` falls back without consuming, but not after a partial match
expect Parser.run("1", Parser.byte('+').map(|_| True).optional(False)) == Ok((0, False))
expect Parser.run("+1", Parser.byte('+').map(|_| True).optional(False)) == Ok((1, True))
expect Parser.run("beta", Parser.string("between").optional({})) == Err(NoMatch(3))

# `Parser.lines` parses in place, with the same checks and messages as `Parse.lines`
expect Parser.lines("A = 1,2\nBC = -3\n", c_assignment) == Ok([("A", [1, 2]), ("BC", [-3])])
expect Parser.lines("\n  A = 1  \n\n", c_assignment) == Ok([("A", [1])])
expect Parser.lines("", c_assignment) == Ok([])
expect Parser.lines("A = 1\nB = x", c_assignment) == Err(ParseError("Unexpected 'x' at line 2, column 5:\nB = x\n    ^"))
expect Parser.lines("A = 1!\nB = 2", c_assignment) == Err(ParseError("Unexpected '!' at line 1, column 6:\nA = 1!\n     ^"))
expect Parser.lines("A = 1\nB =", c_assignment) == Err(ParseError("Unexpected end of line at line 2, column 4:\nB =\n   ^"))
