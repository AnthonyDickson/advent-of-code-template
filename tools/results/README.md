# Results recorder

Benchmarks an Advent of Code solution with its own `just benchmark` recipe and stores the numbers, and the application
code's line count, in `results.csv` at the repository root. `RESULTS.md` is then regenerated from that file, so the CSV
is the source of truth: edit it rather than the markdown, which is overwritten on every run.

```shell
just record 2026-day-05           # from the repository root
just render-results               # regenerate RESULTS.md from results.csv, without benchmarking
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

`results.csv` holds one record per day and part, with the raw measurements and the solution folder relative to the
repository root:

```csv
day,part,language,folder,baseline_us,total_us,baseline_ram_kib,peak_ram_kib,lines
1,both,rust,2026-day-01,718.2,790.4,2000,2268,32
```

`RESULTS.md` is generated in two tables. The first holds what you compare between days:

| Day (Part)              | Language                              | Solution Time | Solution RAM (KiB) | Lines |
| :---------------------- | :------------------------------------ | ------------: | -----------------: | ----: |
| [1](2026-day-01) (Both) | ![Rust](tools/results/icons/rust.svg) |         72 µs |                268 |    32 |

The second, under a `Measurements` heading, holds the rounded numbers the first is derived from:

| Day (Part)              | Language                              | Baseline Time | Total Time | Baseline RAM (KiB) | Peak RAM (KiB) |
| :---------------------- | :------------------------------------ | ------------: | ---------: | -----------------: | -------------: |
| [1](2026-day-01) (Both) | ![Rust](tools/results/icons/rust.svg) |        718 µs |     790 µs |              2,000 |          2,268 |

The baseline is the untouched template benchmarked on the same input. The solution time and solution RAM are the
measured time and peak RAM minus the baseline's, so they leave out start-up costs such as a runtime or JVM booting. Peak
RAM is a high-water mark rather than a sum, so the solution RAM is an estimate of what the solution adds on top of the
template, not an exact allocation count.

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
| `--render`           | Only regenerate the markdown from the CSV; no folder is needed.      |
| `--data PATH`        | Results to update and render, instead of `<repo>/results.csv`.       |
| `--file PATH`        | Markdown file to generate, instead of `<repo>/RESULTS.md`.           |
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
