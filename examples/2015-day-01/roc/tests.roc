app [] {
	roc: "0.1.0",
}

import src/Aoc

expect Aoc.solve_part_one("(())") == 0
expect Aoc.solve_part_one("())") == -1
expect Aoc.solve_part_two(")") == 1
expect Aoc.solve_part_two("()())") == 5
