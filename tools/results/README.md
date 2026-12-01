# Results recorder

Benchmarks an Advent of Code solution with its own `just benchmark` recipe and records the numbers, and the application
code's line count, in a `RESULTS.md` table.

```shell
just record 2026-day-05           # from the repository root
uv run aoc-results 2026-day-05    # from this directory
uv run aoc-results --help
```

Run it inside the language's dev shell: `just benchmark` needs that language's toolchain, `hyperfine`, and GNU `time`,
and the line count needs `tokei`.

```shell
nix develop .#rust -c just record 2026-day-05
```

The recorder runs `just benchmark --export-json <file>`: every template's `benchmark` recipe passes its arguments on to
`hyperfine`, and the mean time and the peak resident set size (the largest across the timed runs) are read from that
JSON rather than from the terminal output.

One row is written per day and part:

| Day (Part)              | Language                              | Baseline Time | Total Time | Solution Time | Baseline RAM (KiB) | Peak RAM (KiB) | Solution RAM (KiB) | Lines |
| :---------------------- | :------------------------------------ | ------------: | ---------: | ------------: | -----------------: | -------------: | -----------------: | ----: |
| [1](2026-day-01) (Both) | ![Rust](tools/results/icons/rust.svg) |        718 µs |     790 µs |         72 µs |              2,000 |          2,268 |                268 |    32 |

The baseline is the untouched template benchmarked on the same input. The solution time and solution RAM are the
measured time and peak RAM minus the baseline's, so they leave out start-up costs such as a runtime or JVM booting. Peak
RAM is a high-water mark rather than a sum, so the solution RAM is an estimate of what the solution adds on top of the
template, not an exact allocation count. Rows recorded before the RAM baseline existed leave its columns blank.

The day links to the solution folder, relative to the results file.

`Lines` is the code `tokei` counts in the solution folder with test files, build recipes, and project metadata left out.
Files in a language `tokei` cannot read, such as Shakespeare's `.spl` plays, contribute nothing.

Language cells use a vendored monochrome SVG from [`icons/`](./icons/README.md) where available; Prolog, roc, and
shakespeare show the plain name.

## Flags

The template is benchmarked unless both `--baseline` and `--baseline-ram` are given; either one alone replaces only its
own number.

| Flag                 | Meaning                                                              |
| -------------------- | -------------------------------------------------------------------- |
| `--repo PATH`        | Repository root, instead of searching upwards from the folder.       |
| `--file PATH`        | Markdown file to update, instead of `<repo>/RESULTS.md`.             |
| `--language NAME`    | Template the folder was copied from, instead of detecting it.        |
| `--day N`            | Puzzle day, instead of reading it from the folder name.              |
| `--part {1,2,both}`  | Which part the row covers. Defaults to `both`.                       |
| `--baseline US`      | Baseline time in microseconds, instead of benchmarking the template. |
| `--baseline-ram KIB` | Baseline peak RAM in KiB, instead of benchmarking the template.      |
| `--input PATH`       | Puzzle input, instead of `<folder>/input.txt`.                       |

## Development

```shell
uv run pytest
uv run ruff check
uv run ruff format
```
