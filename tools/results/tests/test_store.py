import dataclasses

import pytest

from aoc_results import store


def test_an_absent_file_holds_no_records(tmp_path):
    assert store.load(tmp_path / "results.csv") == []


def test_records_round_trip_through_the_file(tmp_path):
    path = tmp_path / "results.csv"
    records = [_record(day=1), _record(day=2, baseline_us=0.005, total_us=1_234_567.25)]
    store.save(path, records)

    assert store.load(path) == records
    assert path.read_text(encoding="utf-8").splitlines() == [
        ",".join(store.FIELDS),
        "1,both,rust,2026-day-01,718,790.5,2000,2268,57",
        "2,both,rust,2026-day-02,0.005,1234567.25,2000,2268,57",
    ]


def test_solution_numbers_are_the_differences_and_never_negative():
    record = _record(day=1)
    assert record.solution_us == pytest.approx(72.5)
    assert record.solution_ram_kib == 268

    worse = dataclasses.replace(record, baseline_us=900.0, baseline_ram_kib=3000)
    assert worse.solution_us == 0.0
    assert worse.solution_ram_kib == 0


def test_upsert_replaces_the_same_day_and_part_and_sorts(tmp_path):
    path = tmp_path / "results.csv"
    store.upsert(path, _record(day=3))
    store.upsert(path, _record(day=1, part="both"))
    store.upsert(path, _record(day=1, part="2"))
    store.upsert(path, _record(day=1, part="1"))
    records = store.upsert(path, _record(day=3, total_us=5000.0))

    assert [(record.day, record.part) for record in records] == [
        (1, "1"),
        (1, "2"),
        (1, "both"),
        (3, "both"),
    ]
    assert records[-1].total_us == 5000.0
    assert store.load(path) == records


def test_a_missing_column_is_reported(tmp_path):
    path = tmp_path / "results.csv"
    path.write_text("day,part,language\n1,both,rust\n", encoding="utf-8")

    with pytest.raises(store.StoreError, match="baseline_us"):
        store.load(path)


@pytest.mark.parametrize(("field", "value"), [("lines", "many"), ("part", "3")])
def test_a_bad_value_is_reported_with_its_line(tmp_path, field, value):
    path = tmp_path / "results.csv"
    store.save(path, [_record(day=1)])
    header, row = path.read_text(encoding="utf-8").splitlines()
    cells = row.split(",")
    cells[store.FIELDS.index(field)] = value
    path.write_text(f"{header}\n{','.join(cells)}\n", encoding="utf-8")

    with pytest.raises(store.StoreError, match="line 2"):
        store.load(path)


def _record(
    *, day: int, part: str = "both", baseline_us: float = 718.0, total_us: float = 790.5
) -> store.Record:
    return store.Record(
        day=day,
        part=part,
        language="rust",
        folder=f"2026-day-{day:02}",
        baseline_us=baseline_us,
        total_us=total_us,
        baseline_ram_kib=2000,
        peak_ram_kib=2268,
        lines=57,
    )
