import pytest

from aoc_results import benchmark, lines, store
from aoc_results.__main__ import main


@pytest.fixture(autouse=True)
def fake_line_count(monkeypatch):
    """Keep the CLI tests off tokei: one fixed count, unless a test overrides it."""
    monkeypatch.setattr(lines, "count", lambda directory: 1234)


def test_records_a_row_with_a_given_baseline(repo, solution, monkeypatch, capsys):
    monkeypatch.setattr(benchmark, "run", lambda directory: benchmark.Benchmark(790.0, 2268))

    exit_code = main(
        ["--repo", str(repo), "--baseline", "500", "--baseline-ram", "2000", str(solution)]
    )

    assert exit_code == 0
    document = (repo / "RESULTS.md").read_text(encoding="utf-8")
    assert "| [5](2026-day-05) (Both)" in document
    assert "![Rust]" in document
    assert "rust.svg)" in document
    assert "500 µs" in document
    assert "290 µs" in document
    assert "2,000" in document
    assert "2,268" in document
    assert "| 268 |" in document
    assert "1,234" in document
    assert "1,234 lines" in capsys.readouterr().out


def test_a_given_baseline_time_still_measures_the_baseline_ram(repo, solution, monkeypatch):
    calls = []

    def fake_run(directory):
        calls.append(directory)
        if len(calls) == 1:
            return benchmark.Benchmark(5000.0, 9000)
        return benchmark.Benchmark(1000.0, 4000)

    monkeypatch.setattr(benchmark, "run", fake_run)

    exit_code = main(["--repo", str(repo), "--baseline", "500", str(solution)])

    assert exit_code == 0
    assert calls == [solution, repo / "template" / "rust"]
    document = (repo / "RESULTS.md").read_text(encoding="utf-8")
    assert "| 4,500 µs | 5,000 | 1,234 |" in document  # solution time, RAM and lines
    assert "| 500 µs | 5,000 µs | 4,000 | 9,000 |" in document  # the measurements


def test_measures_the_template_baseline_on_the_input(repo, solution, monkeypatch):
    calls = []

    def fake_run(directory):
        calls.append(directory)
        if len(calls) == 1:
            return benchmark.Benchmark(5000.0, 9000)
        return benchmark.Benchmark(1000.0, 4000)

    monkeypatch.setattr(benchmark, "run", fake_run)

    exit_code = main(["--repo", str(repo), str(solution)])

    assert exit_code == 0
    assert calls[0] == solution
    assert calls[1] == repo / "template" / "rust"  # the baseline is benchmarked in the template
    document = (repo / "RESULTS.md").read_text(encoding="utf-8")
    assert "1,000 µs" in document  # baseline column
    assert "4,000 µs" in document  # solution time column
    assert "| 4,000 µs | 5,000 | 1,234 |" in document  # solution time, RAM and lines
    assert "| 4,000 | 9,000 |" in document  # baseline and peak RAM


def test_a_failed_benchmark_is_reported(repo, solution, monkeypatch, capsys):
    def explode(directory):
        raise benchmark.BenchmarkError("`just benchmark` failed")

    monkeypatch.setattr(benchmark, "run", explode)

    exit_code = main(
        ["--repo", str(repo), "--baseline", "500", "--baseline-ram", "2000", str(solution)]
    )

    assert exit_code == 1
    assert "error:" in capsys.readouterr().err
    assert not (repo / "RESULTS.md").exists()
    assert not (repo / "results.csv").exists()


def test_a_missing_folder_is_reported(repo, capsys):
    exit_code = main(["--repo", str(repo), str(repo / "2026-day-09")])

    assert exit_code == 1
    assert "error:" in capsys.readouterr().err


@pytest.mark.parametrize(("part", "label"), [("1", "1"), ("2", "2"), ("both", "Both")])
def test_each_part_gets_its_own_label(repo, solution, monkeypatch, part, label):
    monkeypatch.setattr(benchmark, "run", lambda directory: benchmark.Benchmark(790.0, 2268))

    exit_code = main(
        [
            "--repo",
            str(repo),
            "--baseline",
            "500",
            "--baseline-ram",
            "2000",
            "--day",
            "7",
            "--part",
            part,
            str(solution),
        ]
    )

    assert exit_code == 0
    assert f"[7](2026-day-05) ({label})" in (repo / "RESULTS.md").read_text(encoding="utf-8")


def test_a_failed_line_count_is_reported(repo, solution, monkeypatch, capsys):
    monkeypatch.setattr(benchmark, "run", lambda directory: benchmark.Benchmark(790.0, 2268))

    def explode(directory):
        raise lines.LinesError("`tokei` is not on PATH")

    monkeypatch.setattr(lines, "count", explode)

    exit_code = main(
        ["--repo", str(repo), "--baseline", "500", "--baseline-ram", "2000", str(solution)]
    )

    assert exit_code == 1
    assert "error:" in capsys.readouterr().err
    assert not (repo / "RESULTS.md").exists()
    assert not (repo / "results.csv").exists()


def test_the_raw_measurements_are_stored_in_the_csv(repo, solution, monkeypatch):
    monkeypatch.setattr(benchmark, "run", lambda directory: benchmark.Benchmark(790.4, 2268))

    exit_code = main(
        ["--repo", str(repo), "--baseline", "500", "--baseline-ram", "2000", str(solution)]
    )

    assert exit_code == 0
    assert store.load(repo / "results.csv") == [
        store.Record(
            day=5,
            part="both",
            language="rust",
            folder="2026-day-05",
            baseline_us=500.0,
            total_us=790.4,
            baseline_ram_kib=2000,
            peak_ram_kib=2268,
            lines=1234,
        )
    ]


def test_recording_regenerates_the_page_from_every_stored_record(repo, solution, monkeypatch):
    store.save(
        repo / "results.csv",
        [store.Record(1, "both", "go", "2026-day-01", 100.0, 200.0, 10, 20, 12)],
    )
    (repo / "RESULTS.md").write_text("hand edits that will be replaced\n", encoding="utf-8")
    monkeypatch.setattr(benchmark, "run", lambda directory: benchmark.Benchmark(790.0, 2268))

    main(["--repo", str(repo), "--baseline", "500", "--baseline-ram", "2000", str(solution)])

    document = (repo / "RESULTS.md").read_text(encoding="utf-8")
    assert "hand edits" not in document
    assert "| [1](2026-day-01) (Both) |" in document
    assert "| [5](2026-day-05) (Both) |" in document


def test_render_rebuilds_the_page_without_benchmarking(repo, monkeypatch, capsys):
    store.save(
        repo / "results.csv",
        [store.Record(1, "both", "go", "2026-day-01", 100.0, 200.0, 10, 20, 12)],
    )

    def explode(directory):
        raise AssertionError("--render must not benchmark anything")

    monkeypatch.setattr(benchmark, "run", explode)

    exit_code = main(["--repo", str(repo), "--render"])

    assert exit_code == 0
    assert "| [1](2026-day-01) (Both) |" in (repo / "RESULTS.md").read_text(encoding="utf-8")
    assert "rendered" in capsys.readouterr().out


def test_a_folder_is_required_unless_rendering(repo, capsys):
    with pytest.raises(SystemExit) as exit_info:
        main(["--repo", str(repo)])

    assert exit_info.value.code == 2
    assert "--render" in capsys.readouterr().err
