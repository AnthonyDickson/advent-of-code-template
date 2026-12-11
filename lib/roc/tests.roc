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
expect Parse.skip_while1(bytes("abc"), 1, Parse.is_upper) == Parse.fail_expecting(1, Description("a matching byte"))
expect Parse.take_while1(bytes("12a"), 0, Parse.is_digit) == Ok((2, ['1', '2']))
expect Parse.take_while1(bytes("a"), 0, Parse.is_digit) == Parse.fail_expecting(0, Description("a matching byte"))
expect Parse.str_while1(bytes("ab1"), 0, Parse.is_lower) == Ok((2, "ab"))

# byte / string / spaces1 / eof

expect Parse.byte(bytes(",1"), 0, ',') == Ok(1)
expect Parse.byte(bytes("1,"), 0, ',') == Parse.fail_expecting(0, Byte(','))
expect Parse.byte(bytes(""), 0, ',') == Parse.fail_expecting(0, Byte(','))
expect Parse.string(bytes("is at"), 0, bytes("is")) == Ok(2)
expect Parse.string(bytes("is"), 0, bytes("is")) == Ok(2)
expect Parse.string(bytes("it"), 0, bytes("is")) == Parse.fail_expecting(1, String(bytes("is")))
expect Parse.string(bytes("i"), 0, bytes("is")) == Parse.fail_expecting(1, String(bytes("is")))
expect Parse.spaces1(bytes("  x"), 0) == Ok(2)
expect Parse.spaces1(bytes("x"), 0) == Parse.fail_expecting(0, Description("a space"))
expect Parse.spaces1(bytes("\tx"), 0) == Parse.fail_expecting(0, Description("a space"))
expect Parse.eof(bytes("ab"), 2) == Ok(2)
expect Parse.eof(bytes("ab"), 1) == Parse.fail_expecting(1, Description("the end of the input"))

# uppercase / unsigned / signed

expect Parse.uppercase(bytes("SHOVEL is"), 0) == Ok((6, "SHOVEL"))
expect Parse.uppercase(bytes("shovel"), 0) == Parse.fail_expecting(0, Description("an uppercase letter"))
expect Parse.lowercase(bytes("shovel IS"), 0) == Ok((6, "shovel"))
expect Parse.lowercase(bytes("SHOVEL"), 0) == Parse.fail_expecting(0, Description("a lowercase letter"))
expect Parse.unsigned(bytes("10606,"), 0) == Ok((5, 10606))
expect Parse.unsigned(bytes("0"), 0) == Ok((1, 0))
expect Parse.unsigned(bytes("-1"), 0) == Parse.fail_expecting(0, Description("a digit"))
expect Parse.signed(bytes("-161 "), 0) == Ok((4, -161))
expect Parse.signed(bytes("+17"), 0) == Ok((3, 17))
expect Parse.signed(bytes("42"), 0) == Ok((2, 42))
expect Parse.signed(bytes("-x"), 0) == Parse.fail_expecting(1, Description("a digit"))

# sep_by1

comma = |input, pos| Parse.byte(input, pos, ',')

expect Parse.sep_by1(bytes("1,-2,3"), 0, Parse.signed, comma) == Ok((6, [1, -2, 3]))
expect Parse.sep_by1(bytes("7"), 0, Parse.signed, comma) == Ok((1, [7]))
expect Parse.sep_by1(bytes("1,2,"), 0, Parse.signed, comma) == Ok((3, [1, 2]))
expect Parse.sep_by1(bytes(",1"), 0, Parse.signed, comma) == Err(NoMatch({ pos: 0, label: "", expected: [Description("a digit"), Byte('+'), Byte('-')] }))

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
	expected = Err(ParseError("Unexpected 'x' at line 2, column 5, expected a digit, '+' or '-':\nB = x\n    ^"))
	actual = Parse.lines("A = 1\nB = x\nC = 3", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# trailing input after a valid line is an error, not silently dropped
expect {
	expected = Err(ParseError("Unexpected '!' at line 1, column 6, expected the end of the line:\nA = 1!\n     ^"))
	actual = Parse.lines("A = 1!", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# running out of input mid-line reports the end of the line
expect {
	expected = Err(ParseError("Unexpected end of line at line 1, column 4, expected a space:\nA =\n   ^"))
	actual = Parse.lines("A =", assignment)

	if (expected != actual) dbg "expected ${Str.inspect(expected)}, got ${Str.inspect(actual)}"

	expected == actual
}

# a failure on a later line reports that line's number
expect {
	expected = Err(ParseError("Unexpected 'y' at line 3, column 1, expected an uppercase letter:\ny = 3\n^"))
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
expect Parser.run("AB = 1,2,", c_assignment.skip(Parser.eof)) == Parse.fail_expecting(8, Description("the end of the input"))
expect Parse.lines("A = 1,2\nBC = -3", c_assignment.to_direct()) == Ok([("A", [1, 2]), ("BC", [-3])])
expect Parse.lines("A = 1\nB = x", c_assignment.to_direct()) == Err(ParseError("Unexpected 'x' at line 2, column 5, expected a digit, '+' or '-':\nB = x\n    ^"))

# primitives
expect Parser.run("12a", Parser.take_while1(Parse.is_digit)) == Ok((2, ['1', '2']))
expect Parser.run("betwixt", Parser.string("between")) == Parse.fail_expecting(4, String(bytes("between")))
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
expect Parser.run("and", at_or_and) == Parse.fail_expecting(1, String(bytes("at")))
expect Parser.run("b", Parser.byte('a').map(|_| A).or_else(Parser.byte('b').map(|_| B))) == Ok((1, B))

# `attempt` makes a partial match backtrackable
expect Parser.run("and", Parser.string("at").attempt().map(|_| At).or_else(Parser.string("and").map(|_| And))) == Ok((3, And))

# `optional` falls back without consuming, but not after a partial match
expect Parser.run("1", Parser.byte('+').map(|_| True).optional(False)) == Ok((0, False))
expect Parser.run("+1", Parser.byte('+').map(|_| True).optional(False)) == Ok((1, True))
expect Parser.run("beta", Parser.string("between").optional({})) == Parse.fail_expecting(3, String(bytes("between")))

# `Parser.lines` parses in place, with the same checks and messages as `Parse.lines`
expect Parser.lines("A = 1,2\nBC = -3\n", c_assignment) == Ok([("A", [1, 2]), ("BC", [-3])])
expect Parser.lines("\n  A = 1  \n\n", c_assignment) == Ok([("A", [1])])
expect Parser.lines("", c_assignment) == Ok([])
expect Parser.lines("A = 1\nB = x", c_assignment) == Err(ParseError("Unexpected 'x' at line 2, column 5, expected a digit, '+' or '-':\nB = x\n    ^"))
expect Parser.lines("A = 1!\nB = 2", c_assignment) == Err(ParseError("Unexpected '!' at line 1, column 6, expected the end of the line:\nA = 1!\n     ^"))
expect Parser.lines("A = 1\nB =", c_assignment) == Err(ParseError("Unexpected end of line at line 2, column 4, expected a space:\nB =\n   ^"))

# Both runners parse in place: a line parser sees the rest of the input, so one
# that consumes `\n` runs on into the next line, and `eof` only matches at the end
expect Parse.lines("ab\ncd", |input, start| Parse.take_while1(input, start, |char| char != ',')) == Ok([bytes("ab\ncd")])
expect Parser.lines("ab\ncd", Parser.take_while1(|char| char != ',')) == Ok([bytes("ab\ncd")])
word_then_eof : Parse.Parser(Str)
word_then_eof = |input, start| {
	(end, word) = Parse.lowercase(input, start)?
	Ok((Parse.eof(input, end)?, word))
}

expect Parse.lines("ab", word_then_eof) == Ok(["ab"])
expect Parse.lines("ab\ncd", word_then_eof) == Err(ParseError("Unexpected end of line at line 1, column 3, expected the end of the input:\nab\n  ^"))
expect Parser.lines("ab\ncd", Parser.lowercase.skip(Parser.eof)) == Err(ParseError("Unexpected end of line at line 1, column 3, expected the end of the input:\nab\n  ^"))

# `label` names the innermost labelled parser that failed after consuming input
c_pair = Parser.succeed(|a| |b| (a, b)).keep(Parser.unsigned).skip(Parser.byte(',')).keep(Parser.unsigned).label("pair")

c_pairs = Parser.succeed(|name| |pair| (name, pair)).keep(Parser.uppercase).skip(Parser.spaces1).keep(c_pair).label("line")

expect Parser.run("1,x", c_pair) == Err(NoMatch({ pos: 2, label: "pair", expected: [Description("a digit")] }))
expect Parser.run("x", c_pair) == Parse.fail_expecting(0, Description("pair"))
expect Parser.run("A 1,x", c_pairs) == Err(NoMatch({ pos: 4, label: "pair", expected: [Description("a digit")] }))
expect Parser.run("A x", c_pairs) == Err(NoMatch({ pos: 2, label: "line", expected: [Description("pair")] }))
expect Parser.lines("A 1,2\nB 3;4", c_pairs) == Err(ParseError("Unexpected ';' in pair at line 2, column 4, expected ',':\nB 3;4\n   ^"))
expect Parse.lines("A 1,2\nB 3;4", c_pairs.to_direct()) == Err(ParseError("Unexpected ';' in pair at line 2, column 4, expected ',':\nB 3;4\n   ^"))
expect Parse.label(bytes("1,x"), 0, c_pair.to_direct(), "outer") == Err(NoMatch({ pos: 2, label: "pair", expected: [Description("a digit")] }))
number_comma = |input, start| {
	(end, value) = Parse.unsigned(input, start)?
	after = Parse.byte(input, end, ',')?
	Ok((after, value))
}

expect Parse.label(bytes("1x"), 0, number_comma, "p") == Err(NoMatch({ pos: 1, label: "p", expected: [Byte(',')] }))

# when every alternative fails without consuming anything, the error expects any of them
expect Parser.run("x", Parser.byte('a').map(|_| 0).or_else(Parser.byte('b').map(|_| 1)).or_else(Parser.unsigned)) == Err(NoMatch({ pos: 0, label: "", expected: [Byte('a'), Byte('b'), Description("a digit")] }))
expect Parse.describe([Byte(','), String(bytes("at")), Description("a digit")]) == "',', \"at\" or a digit"
expect Parse.describe([Byte('a'), Byte('a')]) == "'a'"
expect Parse.describe([]) == ""

# labels name alternatives that never began as what was expected, and the line as where
c_point = Parser.succeed(|x| |y| Point(x, y)).skip(Parser.string("at")).skip(Parser.spaces1).keep(Parser.unsigned).skip(Parser.byte(',')).keep(Parser.unsigned).label("a point")

c_size = Parser.succeed(|w| Size(w)).skip(Parser.string("size")).skip(Parser.spaces1).keep(Parser.unsigned).label("a size")

c_shape = Parser.succeed(|name| |value| (name, value)).keep(Parser.uppercase).skip(Parser.spaces1).keep(c_point.or_else(c_size)).label("shape")

expect Parser.lines("A at 1,2\nB size 3", c_shape) == Ok([("A", Point(1, 2)), ("B", Size(3))])
expect Parser.lines("A at 1,2\nB is 3", c_shape) == Err(ParseError("Unexpected 'i' in shape at line 2, column 3, expected a point or a size:\nB is 3\n  ^"))
expect Parser.lines("A at 1;2", c_shape) == Err(ParseError("Unexpected ';' in a point at line 1, column 7, expected ',':\nA at 1;2\n      ^"))

# many: zero or more, committed once an item has consumed input
expect Parse.many(bytes("1 2 3x"), 0, |input, pos| Parse.unsigned(input, pos)) == Ok((1, [1]))
expect Parser.run("aaab", Parser.byte('a').many()) == Ok((3, [{}, {}, {}]))
expect Parser.run("b", Parser.byte('a').many()) == Ok((0, []))
expect Parser.run("1,2,3", Parser.unsigned.skip(Parser.byte(',')).many()) == Parse.fail_expecting(5, Byte(','))
expect Parser.run("1,x", Parser.byte(',').drop(Parser.unsigned).many()) == Ok((0, []))
expect Parser.run(",1,x", Parser.byte(',').drop(Parser.unsigned).many()) == Parse.fail_expecting(3, Description("a digit"))

# lazy: a recursive grammar, here nested lists of numbers
Tree := [Leaf(I64), Branch(List(Tree))]

leaves : Tree -> I64
leaves = |tree| match tree {
	Leaf(n) => n
	Branch(children) => children.fold(0, |sum, child| sum + leaves(child))
}

c_tree : {} -> Parser(Tree)
c_tree = |{}|
	Parser.unsigned.map(|n| Tree.Leaf(n))
		.or_else(
			Parser.succeed(|children| Tree.Branch(children))
				.skip(Parser.byte('['))
				.keep(Parser.lazy(c_tree).sep_by1(Parser.byte(',')))
				.skip(Parser.byte(']')),
		)

expect Parser.run("[1,[2,3],[[4]]]", c_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Ok((15, 10))
# a failure inside a nested item is reported, not swallowed by `sep_by1`
expect Parser.run("[1,[2,x]]", c_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Parse.fail_expecting(5, Byte(']'))
expect Parser.run("[1,[x]]", c_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Err(NoMatch({ pos: 4, label: "", expected: [Description("a digit"), Byte('[')] }))

# recognize: the bytes a parser consumed
expect Parser.run("12,34;", Parser.unsigned.sep_by1(Parser.byte(',')).recognize()) == Ok((5, bytes("12,34")))
expect Parse.recognize(bytes("ab1"), 0, Parse.lowercase) == Ok((2, bytes("ab")))

# dispatch: choose by the next byte
d_tree : {} -> Parser(Tree)
d_tree = |{}|
	Parser.dispatch(
		|char| match char {
			'[' =>
				Parser.byte('[')
					.drop(Parser.lazy(d_tree).sep_by1(Parser.byte(',')))
					.skip(Parser.byte(']'))
					.map(|children| Tree.Branch(children))

			_ => Parser.unsigned.map(|n| Tree.Leaf(n))
		},
	)

expect Parser.run("[1,[2,3],[[4]]]", d_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Ok((15, 10))
expect Parser.run("[1,[2,x]]", d_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Parse.fail_expecting(5, Byte(']'))
# only the chosen parser's expectation is reported, unless labelled
expect Parser.run("x", d_tree({})).map_ok(|(end, tree)| (end, leaves(tree))) == Parse.fail_expecting(0, Description("a digit"))
expect Parser.run("x", d_tree({}).label("a tree")).map_ok(|(end, tree)| (end, leaves(tree))) == Parse.fail_expecting(0, Description("a tree"))
# the byte past the end is 0
expect Parser.run("", Parser.dispatch(|char| if (char == 0) Parser.succeed(1) else Parser.succeed(2))) == Ok((0, 1))
