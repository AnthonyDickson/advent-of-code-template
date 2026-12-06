Aoc :: {}.{
	solve_part_one : Str -> I64
	solve_part_one = |input| {
		input.to_utf8().fold(0, move)
	}

	solve_part_two : Str -> I64
	solve_part_two = |input| {
		var $floor = 0
		var $position = 0

		for byte in input.to_utf8() {
			$floor = move($floor, byte)
			$position = $position + 1

			if $floor == -1 {
				return $position
			}
		}

		0
	}

	move : I64, U8 -> I64
	move = |floor, byte| match byte {
		'(' => floor + 1
		')' => floor - 1
		_ => floor
	}
}
