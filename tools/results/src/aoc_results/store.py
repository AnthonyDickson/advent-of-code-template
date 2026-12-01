"""Keep every recorded result in ``results.csv``, the source ``RESULTS.md`` is generated from."""

from __future__ import annotations

import csv
from dataclasses import dataclass, fields
from pathlib import Path

DATA_FILENAME = "results.csv"
PARTS = ("1", "2", "both")
PART_ORDER = {part: index for index, part in enumerate(PARTS)}


class StoreError(Exception):
    """Raised when ``results.csv`` cannot be read."""


@dataclass(frozen=True)
class Record:
    """One benchmark result: the raw measurements, before any rounding or subtraction."""

    day: int
    part: str
    language: str
    folder: str
    """The solution folder relative to the repository root, with forward slashes."""
    baseline_us: float
    total_us: float
    baseline_ram_kib: int
    peak_ram_kib: int
    lines: int

    @property
    def key(self) -> tuple[int, int]:
        return (self.day, PART_ORDER.get(self.part, len(PART_ORDER)))

    @property
    def solution_us(self) -> float:
        return max(self.total_us - self.baseline_us, 0.0)

    @property
    def solution_ram_kib(self) -> int:
        return max(self.peak_ram_kib - self.baseline_ram_kib, 0)


FIELDS = tuple(field.name for field in fields(Record))


def load(path: Path) -> list[Record]:
    """Every record in *path*, sorted by day then part; an absent file holds none."""
    if not path.is_file():
        return []
    with path.open(newline="", encoding="utf-8") as handle:
        reader = csv.DictReader(handle)
        missing = set(FIELDS) - set(reader.fieldnames or ())
        if missing:
            raise StoreError(f"{path} has no {', '.join(sorted(missing))} column")
        try:
            records = [_parse(row) for row in reader]
        except ValueError as error:
            raise StoreError(f"{path} line {reader.line_num}: {error}") from error
    return sorted(records, key=lambda record: record.key)


def upsert(path: Path, record: Record) -> list[Record]:
    """Add *record* to *path*, replacing any record for the same day and part."""
    records = [existing for existing in load(path) if existing.key != record.key]
    records = sorted([*records, record], key=lambda existing: existing.key)
    save(path, records)
    return records


def save(path: Path, records: list[Record]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(FIELDS)
        for record in records:
            writer.writerow(_format(getattr(record, name)) for name in FIELDS)


def _parse(row: dict[str, str]) -> Record:
    part = row["part"]
    if part not in PART_ORDER:
        raise ValueError(f"part {part!r} is not one of {', '.join(PARTS)}")
    return Record(
        day=int(row["day"]),
        part=part,
        language=row["language"],
        folder=row["folder"],
        baseline_us=float(row["baseline_us"]),
        total_us=float(row["total_us"]),
        baseline_ram_kib=int(row["baseline_ram_kib"]),
        peak_ram_kib=int(row["peak_ram_kib"]),
        lines=int(row["lines"]),
    )


def _format(value: object) -> str:
    """Write floats without trailing zeros or exponents, so the file diffs and reads cleanly."""
    if isinstance(value, float):
        return f"{value:.3f}".rstrip("0").rstrip(".")
    return str(value)
