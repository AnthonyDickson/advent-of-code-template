import parse.Combinator exposing [Parser]
import parse.Parse

## Lines of `.` and `#`: long lines that each produce a list of bytes.
Grid :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| Ok(checksum(Parse.lines(input, |line, start| Parse.take_while1(line, start, is_cell))?))

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| Ok(checksum(Parser.lines(input, Parser.take_while1(is_cell))?))
}

is_cell : U8 -> Bool
is_cell = |char| char == '.' or char == '#'

checksum : List(List(U8)) -> Str
checksum = |rows| {
	var $cells = 0
	var $walls = 0

	for row in rows {
		$cells = $cells + row.len()
		$walls = $walls + row.count_if(|cell| cell == '#')
	}

	"${rows.len().to_str()} ${$cells.to_str()} ${$walls.to_str()}"
}
