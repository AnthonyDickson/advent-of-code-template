default:
    @just --list

# Spin the language lottery, then optionally bootstrap the day's solution.
spin *args:
    uv run --directory tools/lottery aoc-lottery {{args}}

# Copy a language template into a new folder, leaving ignored build output behind.
bootstrap language folder:
    bash tools/bootstrap.sh {{quote(language)}} {{quote(folder)}}

# Check the lottery tool.
lottery-test:
    uv run --directory tools/lottery pytest

lottery-lint:
    uv run --directory tools/lottery ruff check

lottery-fmt:
    uv run --directory tools/lottery ruff format

# Move the lottery tool's lockfile to the latest dependency versions.
lottery-update:
    uv --directory tools/lottery lock --upgrade

# Benchmark a solution, store its times and line count in results.csv, and regenerate RESULTS.md.
record folder *args:
    uv run --directory tools/results aoc-results {{quote(absolute_path(folder))}} {{args}}
    dprint fmt

# Regenerate RESULTS.md from results.csv without benchmarking anything.
render-results:
    uv run --directory tools/results aoc-results --render
    dprint fmt

# Check the results recorder.
results-test:
    uv run --directory tools/results pytest

results-lint:
    uv run --directory tools/results ruff check

results-fmt:
    uv run --directory tools/results ruff format

# Move the results recorder's lockfile to the latest dependency versions.
results-update:
    uv --directory tools/results lock --upgrade

# Move the nixpkgs, rust-overlay and Helix pins in flake.lock to their latest revisions.
update-flake:
    nix flake update

# Bump the dprint plugins pinned in dprint.json.
update-dprint:
    dprint config update

# Pin the Kotlin shell's kotlin-lsp to JetBrains' latest release; builds expire about a month after release.
update-kotlin-lsp:
    nix/packages/kotlin-lsp/update.sh

alias lottery := spin
alias pick := spin
