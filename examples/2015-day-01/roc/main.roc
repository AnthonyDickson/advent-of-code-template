app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	roc: "0.1.0",
}

import cli.Path
import cli.Stdout
import src/Aoc

main! = |_args| {
	input_path : Path
	input_path = "input.txt"

	input = input_path.read_utf8!()?

	Stdout.line!(Aoc.solve_part_one(input).to_str())?
	Stdout.line!(Aoc.solve_part_two(input).to_str())?

	Ok({})
}
