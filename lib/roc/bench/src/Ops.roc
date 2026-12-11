import parse.Combinator exposing [Parser]
import parse.Parse

## Short lines of one of eight instructions, so the combinators try and drop
## several alternatives per line, and `jmp` and `jnz` share their first byte:
##
##     nop | inc r | dec r | add r N | mul r N | jmp N | jnz r N | cpy N r
Ops :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| Ok(checksum(Parse.lines(input, Direct.op)?))

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| Ok(checksum(Parser.lines(input, Combined.op)?))
}

Op := [Nop, Inc(U8), Dec(U8), Add(U8, I64), Mul(U8, I64), Jmp(I64), Jnz(U8, I64), Cpy(I64, U8)]

checksum : List(Op) -> Str
checksum = |ops| {
	var $sum = 0

	for op in ops {
		$sum = $sum + match op {
			Nop => 1
			Inc(r) => 2 + r.to_i64()
			Dec(r) => 3 + r.to_i64()
			Add(r, n) => 5 * r.to_i64() + n
			Mul(r, n) => 7 * r.to_i64() - n
			Jmp(n) => 11 * n
			Jnz(r, n) => r.to_i64() + 13 * n
			Cpy(n, r) => 17 * n - r.to_i64()
		}
	}

	"${ops.len().to_str()} ${$sum.to_str()}"
}

is_register : U8 -> Bool
is_register = |char| 'a' <= char and char <= 'd'

## One register name, `a` to `d`.
register : Parse.Parser(U8)
register = |input, pos| {
	char = Parse.at(input, pos)

	if (is_register(char)) Ok((pos + 1, char)) else Parse.fail_expecting(pos, Description("a register"))
}

Direct := {}.{
	lit_nop = "nop".to_utf8()
	lit_inc = "inc".to_utf8()
	lit_dec = "dec".to_utf8()
	lit_add = "add".to_utf8()
	lit_mul = "mul".to_utf8()
	lit_jmp = "jmp".to_utf8()
	lit_jnz = "jnz".to_utf8()
	lit_cpy = "cpy".to_utf8()

	op : Parse.Parser(Op)
	op = |input, start| {
		match Parse.at(input, start) {
			'n' => {
				end = Parse.string(input, start, lit_nop)?
				Ok((end, Op.Nop))
			}

			'i' => Direct.with_register(input, start, lit_inc, |r| Op.Inc(r))
			'd' => Direct.with_register(input, start, lit_dec, |r| Op.Dec(r))
			'a' => Direct.with_register_number(input, start, lit_add, |r, n| Op.Add(r, n))
			'm' => Direct.with_register_number(input, start, lit_mul, |r, n| Op.Mul(r, n))
			'c' => {
				var $pos = Parse.string(input, start, lit_cpy)?
				$pos = Parse.spaces1(input, $pos)?
				($pos, n) = Parse.signed(input, $pos)?
				$pos = Parse.spaces1(input, $pos)?
				($pos, r) = register(input, $pos)?
				Ok(($pos, Op.Cpy(n, r)))
			}

			'j' if Parse.at(input, start + 1) == 'm' => {
				var $pos = Parse.string(input, start, lit_jmp)?
				$pos = Parse.spaces1(input, $pos)?
				($pos, n) = Parse.signed(input, $pos)?
				Ok(($pos, Op.Jmp(n)))
			}

			'j' => Direct.with_register_number(input, start, lit_jnz, |r, n| Op.Jnz(r, n))
			_ => Parse.fail_expecting(start, Description("an instruction"))
		}
	}

	with_register = |input, start, keyword, make| {
		var $pos = Parse.string(input, start, keyword)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, r) = register(input, $pos)?
		Ok(($pos, make(r)))
	}

	with_register_number = |input, start, keyword, make| {
		var $pos = Parse.string(input, start, keyword)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, r) = register(input, $pos)?
		$pos = Parse.spaces1(input, $pos)?
		($pos, n) = Parse.signed(input, $pos)?
		Ok(($pos, make(r, n)))
	}
}

Combined := {}.{
	reg : Parser(U8)
	reg = Parser.from_direct(register)

	keyword : Str -> Parser({})
	keyword = |word| Parser.string(word).skip(Parser.spaces1)

	op : Parser(Op)
	op =
		Parser.string("nop").map(|_| Op.Nop)
			.or_else(keyword("inc").drop(reg).map(|r| Op.Inc(r)))
			.or_else(keyword("dec").drop(reg).map(|r| Op.Dec(r)))
			.or_else(Parser.succeed(|r| |n| Op.Add(r, n)).skip(keyword("add")).keep(reg).skip(Parser.spaces1).keep(Parser.signed))
			.or_else(Parser.succeed(|r| |n| Op.Mul(r, n)).skip(keyword("mul")).keep(reg).skip(Parser.spaces1).keep(Parser.signed))
			# `jmp` and `jnz` share the `j`, so `attempt` lets a failed `jmp` fall through.
			.or_else(Parser.string("jmp").attempt().skip(Parser.spaces1).drop(Parser.signed).map(|n| Op.Jmp(n)))
			.or_else(Parser.succeed(|r| |n| Op.Jnz(r, n)).skip(keyword("jnz")).keep(reg).skip(Parser.spaces1).keep(Parser.signed))
			.or_else(Parser.succeed(|n| |r| Op.Cpy(n, r)).skip(keyword("cpy")).keep(Parser.signed).skip(Parser.spaces1).keep(reg))
}
