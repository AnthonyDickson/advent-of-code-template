## Parse a corpus with one grammar in one style and print a checksum of the
## result, so `run.sh` can time it and check that both styles agree:
##
##     ./main <grammar> <direct|combinator> <file>
##
## The `read` grammar only reads the file, as the baseline to subtract.
app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	parse: "../package/main.roc",
	roc: "0.1.0",
}

import cli.OsStr
import cli.Path
import cli.Stderr
import cli.Stdout
import src/Grid
import src/Html
import src/JsonDoc
import src/Numbers
import src/Ops
import src/Points

main! = |args| {
	(grammar, style, file) = match args.map(|arg| OsStr.to_str_try(arg) ?? "") {
		[g, s, f] => (g, s, f)
		_ => {
			Stderr.line!("usage: main <grammar> <direct|combinator> <file>")?
			return Err(Exit(2))
		}
	}

	input = Path.from_os_str(OsStr.from_str(file)).read_utf8!()?

	result = match (grammar, style) {
		("read", _) => Ok(input.count_utf8_bytes().to_str())
		("points", "direct") => Points.direct(input)
		("points", "combinator") => Points.combinator(input)
		("numbers", "direct") => Numbers.direct(input)
		("numbers", "combinator") => Numbers.combinator(input)
		("ops", "direct") => Ops.direct(input)
		("ops", "combinator") => Ops.combinator(input)
		("grid", "direct") => Grid.direct(input)
		("grid", "combinator") => Grid.combinator(input)
		("json", "direct") => JsonDoc.direct(input)
		("json", "combinator") => JsonDoc.combinator(input)
		("html", "direct") => Html.direct(input)
		("html", "combinator") => Html.combinator(input)
		_ => Err(ParseError("unknown grammar or style: ${grammar} ${style}"))
	}

	match result {
		Ok(checksum) => Stdout.line!(checksum)?
		Err(ParseError(message)) => {
			Stderr.line!(message)?
			return Err(Exit(1))
		}
	}

	Ok({})
}
