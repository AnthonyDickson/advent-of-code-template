"""Command line entry point for recording a solution's benchmark times and code size."""

from __future__ import annotations

import argparse
import os
import shutil
import sys
from pathlib import Path

from aoc_results import benchmark, lines, repository, store, table


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="aoc-results",
        description=(
            f"Benchmark a solution, add its times and lines to {store.DATA_FILENAME}, "
            f"and regenerate {table.RESULTS_FILENAME} from it."
        ),
    )
    parser.add_argument(
        "folder",
        type=Path,
        nargs="?",
        help="solution folder with input.txt and the template's justfile",
    )
    parser.add_argument(
        "--render",
        action="store_true",
        help=f"only regenerate {table.RESULTS_FILENAME} from {store.DATA_FILENAME}",
    )
    parser.add_argument(
        "--repo", type=Path, default=None, help="repository root, instead of searching upwards"
    )
    parser.add_argument(
        "--file",
        type=Path,
        default=None,
        help=f"markdown file to generate (defaults to <repo>/{table.RESULTS_FILENAME})",
    )
    parser.add_argument(
        "--data",
        type=Path,
        default=None,
        help=f"results to update and render (defaults to <repo>/{store.DATA_FILENAME})",
    )
    parser.add_argument(
        "--language",
        default=None,
        help="template the folder was copied from (defaults to detecting it)",
    )
    parser.add_argument(
        "--day", type=int, default=None, help="puzzle day (defaults to the folder name)"
    )
    parser.add_argument(
        "--part",
        choices=store.PARTS,
        default="both",
        help="which part the row covers (defaults to both)",
    )
    parser.add_argument(
        "--baseline",
        type=float,
        default=None,
        metavar="US",
        help="baseline time in microseconds, instead of benchmarking the template",
    )
    parser.add_argument(
        "--baseline-ram",
        type=int,
        default=None,
        metavar="KIB",
        help="baseline peak RAM in KiB, instead of benchmarking the template",
    )
    parser.add_argument(
        "--input",
        type=Path,
        default=None,
        help="puzzle input (defaults to <folder>/input.txt)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    arguments = parser.parse_args(argv)
    if arguments.folder is None and not arguments.render:
        parser.error("a solution folder is required unless --render is given")
    try:
        if arguments.render:
            render(arguments)
        else:
            record(arguments)
    except (
        benchmark.BenchmarkError,
        lines.LinesError,
        repository.RepositoryError,
        store.StoreError,
        OSError,
    ) as problem:
        print(f"error: {problem}", file=sys.stderr)
        return 1
    return 0


def render(arguments: argparse.Namespace) -> None:
    repo = (arguments.repo or repository.discover()).expanduser().resolve()
    data, destination = _paths(arguments, repo)
    table.write(destination, store.load(data), repo)
    print(f"rendered {data} to {destination}")


def _paths(arguments: argparse.Namespace, repo: Path) -> tuple[Path, Path]:
    data = (arguments.data or repo / store.DATA_FILENAME).expanduser().resolve()
    destination = (arguments.file or repo / table.RESULTS_FILENAME).expanduser().resolve()
    return data, destination


def record(arguments: argparse.Namespace) -> None:
    solution = arguments.folder.expanduser().resolve()
    if not solution.is_dir():
        raise repository.RepositoryError(f"{solution} is not a folder")

    repo = (arguments.repo or repository.discover(solution)).expanduser().resolve()
    if solution == repo or repo / repository.TEMPLATE_DIRNAME in solution.parents:
        raise repository.RepositoryError(f"{solution} is not a solution folder")

    language = arguments.language or repository.detect_language(repo, solution)
    day = arguments.day if arguments.day is not None else repository.detect_day(solution)
    input_path = (arguments.input or solution / "input.txt").expanduser().resolve()

    measured = benchmark.run(solution)
    baseline_us, baseline_ram_kib = arguments.baseline, arguments.baseline_ram
    if baseline_us is None or baseline_ram_kib is None:
        # Each flag overrides only its own number; the template still supplies the other one.
        template = measure_baseline(repo, language, input_path)
        baseline_us = template.total_us if baseline_us is None else baseline_us
        baseline_ram_kib = template.peak_ram_kib if baseline_ram_kib is None else baseline_ram_kib

    row = store.Record(
        day=day,
        part=arguments.part,
        language=language,
        folder=Path(os.path.relpath(solution, repo)).as_posix(),
        baseline_us=baseline_us,
        total_us=measured.total_us,
        baseline_ram_kib=baseline_ram_kib,
        peak_ram_kib=measured.peak_ram_kib,
        lines=lines.count(solution),
    )
    data, destination = _paths(arguments, repo)
    table.write(destination, store.upsert(data, row), repo)

    print(
        f"{table.day_label(row.day, row.part)} {row.language}: "
        f"{table.format_microseconds(row.total_us)} total, "
        f"{table.format_microseconds(row.solution_us)} solution, "
        f"{row.lines:,} lines, "
        f"{row.peak_ram_kib:,} KiB peak, "
        f"{row.solution_ram_kib:,} KiB solution"
    )
    print(f"recorded in {data} and {destination}")


def measure_baseline(repo: Path, language: str, input_path: Path) -> benchmark.Benchmark:
    """Benchmark the untouched template on the same input, to subtract start-up and parsing."""
    template = repo / repository.TEMPLATE_DIRNAME / language
    if not template.is_dir():
        raise repository.RepositoryError(
            f"no template for {language!r} in {repo / repository.TEMPLATE_DIRNAME}"
        )
    if not input_path.is_file():
        raise repository.RepositoryError(
            f"{input_path} does not exist; "
            "save the puzzle input or pass --baseline and --baseline-ram"
        )

    # The template is a runnable dev project and its own `.gitignore` covers the input and any
    # build output, so it can be benchmarked in place instead of in a throwaway copy.
    saved_input = template / "input.txt"
    shutil.copyfile(input_path, saved_input)
    try:
        return benchmark.run(template)
    finally:
        saved_input.unlink(missing_ok=True)


if __name__ == "__main__":
    raise SystemExit(main())
