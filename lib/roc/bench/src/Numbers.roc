import parse.Combinator exposing [Parser]
import parse.Parse

## Lines of signed numbers separated by commas, `12,-7,+3`: long `sep_by1`
## lists of numbers.
Numbers :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| Ok(checksum(Parse.lines(input, |line, start| Parse.sep_by1(line, start, Parse.signed, comma))?))

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| Ok(checksum(Parser.lines(input, Parser.signed.sep_by1(Parser.byte(',')))?))
}

comma : Parse.Matcher
comma = |input, pos| Parse.byte(input, pos, ',')

checksum : List(List(I64)) -> Str
checksum = |lines| {
	var $count = 0
	var $sum = 0

	for numbers in lines {
		$count = $count + numbers.len()

		for number in numbers {
			$sum = $sum + number
		}
	}

	"${lines.len().to_str()} ${$count.to_str()} ${$sum.to_str()}"
}
