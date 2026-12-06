# AGENTS.md

Guidance for agents working in this repository.

## What this repo is

A collection of self-contained Advent of Code starter projects. There is **no build at the repo root** and **no CI**.
The root `README.md` explains the user workflow: copy one language folder out of `template/`, drop the puzzle input in
as `input.txt`, and implement the two solution functions.

```
template/<lang>/                   starter project, one per language
examples/<year>-day-<dd>/<lang>/   reference solutions for past days
lib/<lang>/                        standalone helper library, one per language
tools/lottery/                     the language lottery (a self-contained uv project)
tools/results/                     the benchmark recorder (a self-contained uv project)
tools/bootstrap.sh                 copy a named template, without the lottery
```

- `ls template/` is the list of languages. No file in this repository enumerates them, so adding a language means adding
  a folder, not editing a list.
- Each template owns its layout, recipes, and tooling. Read its `README.md` and `justfile` before changing it, and
  follow the idiom already in the folder rather than the one you would pick elsewhere.
- `examples/` is a **partial** snapshot set: a language does not have to appear in both, and the two drift. Do not
  assume they are in sync, do not treat a difference as a bug, and only port an example change into a template after
  checking that it still applies.
- `lib/` holds standalone helper libraries, one folder per language. A library is independent of the templates and
  examples (neither references the other), is built and tested in that language's dev shell, and is the reference
  implementation when the same helper is ported to another language. `lib/fsharp/` is the parser combinator library.

Each language folder is an independent project. Always run commands from inside the specific language directory, never
the root.

## Code of Conduct

- You MAY help with maintaining the templates, examples (2015 day 1 only), and shared libraries.
- You MUST NOT help solve puzzles in any way since that defeats the purpose of Advent of Code.

## The shared AoC contract

Every template follows the same shape, adapted to language idiom:

1. A `solve_part_one(input)` and `solve_part_two(input)` function returning an integer solution.
2. A CLI entry point that reads `input.txt` and prints part one, then part two, one per line.
3. Tests covering both parts with placeholder inputs.
4. A `justfile` with `test`, `run`, `build`, and `benchmark` recipes plus a `default` recipe that runs `just --list`.

Everything else follows the language's own conventions: function and file naming, whether the tests are a second
project, whether the solution is 32- or 64-bit. The template is the source of truth for all of it.

Two recipe behaviours are not obvious from a single file and matter when running a recipe unattended:

- Some recipes never exit on purpose (watch mode). Check a recipe body for `-w`/`--watch` before running it.
- `benchmark` recipes run `hyperfine` alone, which reports the mean time and each run's peak RAM, and usually depend on
  `build` having produced a release binary. `hyperfine` comes from the Nix dev shell. Every `benchmark` recipe takes
  `*args` and passes them on to `hyperfine`, which is how the results recorder asks for `--export-json`; keep that in
  any new or changed recipe.

## Adding a language

1. `template/<lang>/` must be a complete, self-contained project: `justfile`, `README.md`, `.gitignore`, language
   config, source, and tests, all following the shared contract above.
2. Add the dev shell as `nix/languages/<lang>.nix`, named after the template folder, pinning toolchains to an explicit
   version attribute where nixpkgs offers one. The file is a function of `pkgs` returning the attributes the language
   needs beyond the shared tooling, so it can set `env` entries and a `shellHook` as well as `packages`; it is
   discovered, so nothing else lists it. A toolchain nixpkgs cannot provide is packaged from its prebuilt release in
   `nix/packages/` and added with `pkgs.callPackage`. Read the existing files before adding one.
3. Add a `GUIDES` entry in `tools/lottery/src/aoc_lottery/guidance.py`; the lottery tests fail without one.
4. Nothing else. Markdown and Helix config are shared at the repository root, no list of languages lives outside
   `template/`, and the lottery takes the build output it must not copy from the template's own `.gitignore`.

## Adding a library

A library is a helper shared across days, so it follows the same rules as a template minus the puzzle contract: a
self-contained `lib/<lang>/` with source, tests, `justfile`, `README.md`, and language config, built in the language's
existing dev shell. It has no `run` or `benchmark` recipe, and nothing enumerates the set of libraries, so adding one
means adding the folder and nothing else. Keep it independent of `template/` and `examples/`: nothing in either
references a library, and a library must not import from them.

## Dev environment (Nix)

A single top-level [`flake.nix`](./flake.nix) defines every dev environment; there are no per-language flakes. Each
language's shell is a file in `nix/languages/`, where its toolchain is pinned to an explicit version, and
`nix/devshells.nix` adds the `common` tooling (task runner, markdown formatter, benchmark helpers, line counter, git) to
every shell. Toolchains packaged from prebuilt releases (Lean 4, Roc, and the Kotlin language server) live in
`nix/packages/`, each pinning its own version.

```shell
nix develop .#rust -c fish   # pick a language; omit -c to use $SHELL
```

- `devShells.default` (plain `nix develop`) contains only the shared tooling.
- Benchmark tooling, the line counter, and formatters are only available inside the flake, so failures about
  `hyperfine`/`tokei`/`dprint` usually mean you are not in the shell.
- Flakes only see git-tracked files, so `git add` new flake files before running `nix develop`.

## Dependency upgrades

Nothing here is updated automatically: there is no CI and no dependency bot. Check and upgrade by hand inside the
relevant dev shell, then re-run `just test`. A template exposes `outdated`/`update` recipes where its toolchain has
suitable commands, and `just --list` is the source of truth for those. Lockfiles (`manifest.toml`, `Cargo.lock`,
`aoc.opam`, `uv.lock`, ...) are committed and regenerated by the language tool, never edited by hand.

Two upgrade paths are not what they appear to be; check before "fixing" a version:

- The Haskell template is pinned to GHC 9.12 because the 9.14 toolchain is broken, so `cabal outdated` reporting a newer
  `base` is expected and must not be acted on.
- OCaml and Zig take their packages from the Nix dev shell rather than a package manager, so their versions move with
  nixpkgs alone.

### Toolchains and plugins

The remaining pins live at the repository root and are updated from there:

```shell
just update-flake       # move the nixpkgs, rust-overlay and Helix pins in flake.lock
just update-dprint      # bump the plugins pinned in dprint.json
just update-kotlin-lsp  # pin the Kotlin shell's language server to JetBrains' latest release
```

- `nix flake update` moves every toolchain at once, so verify each language afterwards. Templates whose `test` recipe
  watches for changes never exit, so prefer `nix develop .#<lang> -c sh -c 'cd template/<lang> && timeout 60 just test'`
  or run the language's `build` recipe.
- `nix/languages/` pins explicit version attributes (`go_1_27`, `zig_0_17`, `ghc912`, ...). Re-check it after a flake
  update and bump any attribute that has a newer sibling; tools on unversioned attributes follow nixpkgs automatically.
  The prebuilt toolchains in `nix/packages/` do not move with nixpkgs at all.
- The Roc shell provides its own `hx`, nixpkgs' Helix with the community tree-sitter-roc grammar added to its runtime
  (`nix/packages/helix-roc.nix`). Helix follows nixpkgs, but the grammar is pinned to a commit and moves only by hand.
- `dprint config update` may rewrite a plugin entry as an npm specifier (`npm:@dprint/markdown@0.24.0`) even when the
  version itself is unchanged.
- The Kotlin shell's `kotlin-lsp` is a proprietary JetBrains binary pinned in `nix/packages/kotlin-lsp/pin.json`, so
  `just update-flake` does not move it. JetBrains builds expire about a month after release and old downloads are
  deleted, so `just update-kotlin-lsp` rewrites that file from the latest GitHub release; the shell hook warns once the
  pinned build is 25 days old. It is the only unfree package, allowed by name in `flake.nix`, and its bundled Kotlin
  analyser must support the Kotlin version the templates use, so bump the two together.
- The Kotlin shell also provides Helix master as `hx`, from the `helix` flake input, because kotlin-lsp's completions
  only insert text through a command that Helix releases up to 25.07 never run. The input is the
  `fix/show-document-keep-mode` branch of the AnthonyDickson/helix fork: master plus one fix that keeps accepting a
  kotlin-lsp completion in insert mode (AnthonyDickson/helix#1). A fork is not on helix.cachix.org, so entering the
  shell after the pin moves compiles Helix for a few minutes. `just update-flake` follows that branch, which only moves
  when it is rebased onto newer master. It is temporary: point the input back at `github:helix-editor/helix` once the
  fix is upstream, and remove it and `helix-master` from `nix/languages/kotlin.nix` once a release includes both. The
  input deliberately does not follow nixpkgs, keeping the nixpkgs and Rust pins that Helix's own CI tests.

## Formatting and style

- **Markdown** is formatted with `dprint` and hard wrapped at 120 columns. Both formatter configs are shared at the
  repository root: a single `dprint.json` and a single `.helix/languages.toml` that makes Helix run `dprint fmt --stdin
  md` with a 120 column ruler. `just fmt` recipes format _code_, not markdown.
- Code style is enforced by each template's own formatter config and `fmt` recipe rather than by a rule here, so check
  the language folder before reformatting anything. Some formatters also read a repo-local config (for example the F#
  template's `.editorconfig` is what `fantomas` follows).
- **Roc** changed its syntax with the 0.1.0 compiler rewrite, so most Roc in training data is outdated: no `\x ->`
  lambdas, `List.walk`, `Task`, or `camelCase` names. Write Roc from the template's "Code Style" section and the 0.1.0
  [tutorial](https://www.roc-lang.org/tutorial/) and [examples](https://www.roc-lang.org/examples/) it links, not from
  memory, and confirm with `just check` and `just test`, since the compiler is the final word on what is valid.

## Commits and pull requests

- Commit history uses Conventional Commits (`feat:`, `chore:`, `refactor:`, `fix:`); keep the subject line under 72
  characters and describe the outcome for a reader unfamiliar with the change.
- There is no CI, so run `just test` (plus `just fmt`/`just lint` where the template defines them) inside the language
  directory before committing.

## Security

- Never commit puzzle inputs or session cookies: `input.txt` is git-ignored and Advent of Code asks that inputs stay
  private. Keep test fixtures synthetic (copied from the puzzle statement), not the real input.
- Solutions only read `input.txt`; there is no network code, and none should be added. Do not embed a personal AoC
  session token in source or config.

## The language lottery

`tools/lottery/` is a self-contained [uv](https://docs.astral.sh/uv/) project with a Textual TUI. It draws a language
using the weights in the root `lottery.toml`, lets the user re-roll, then copies `template/<lang>` to `<year>-day-<dd>`
in the repository root and prints the next steps. It writes only to that destination folder, and the `template/` folders
do not depend on it.

```shell
just lottery         # the TUI, from the repository root
just lottery-test    # pytest, including the TUI driven headlessly
just lottery-lint    # ruff check
just lottery-fmt     # ruff format
```

`uv` resolves and caches the dependencies, so the tool needs nothing installed beyond the dev shell. `just lottery`
forwards arguments to the tool (`just lottery --plain --day 5`), and `tools/lottery/README.md` documents the flags.

## The template bootstrapper

`tools/bootstrap.sh` is the by-name counterpart to the lottery: `just bootstrap <language> <folder>` copies the
committed `template/<language>` into a new folder with `git archive`, so git-ignored build output and `input.txt` never
come along. It refuses an existing destination and writes nothing else. Use the lottery when the draw should choose a
language, and this when you have already chosen one.

## The results recorder

`tools/results/` is the other self-contained uv project. It benchmarks one solution folder with that template's own
`just benchmark` recipe and upserts the hyperfine mean and peak RSS (read from its `--export-json` output), and the
application code's `tokei` line count into `results.csv`, deriving the baseline by benchmarking the untouched template
on the same input. The CSV is the source of truth: `RESULTS.md` is regenerated from it on every run, so edit the CSV,
never the markdown. It needs `just`, `tokei`, git, and `dprint`, so run it inside the language's dev shell.

```shell
just record 2026-day-05   # benchmark a solution and add it to results.csv and RESULTS.md
just render-results       # regenerate RESULTS.md from results.csv
just results-test         # pytest
just results-lint         # ruff check
just results-fmt          # ruff format
```

The monochrome SVGs under `tools/results/icons/` are vendored because GitHub strips the stylesheet an icon font needs;
`tools/results/README.md` documents the flags and `tools/results/icons/README.md` the provenance of each file.

## Gotchas

- `**/input.txt` is ignored globally; puzzle inputs are never committed. Tests use placeholder inputs, so a working tree
  without an `input.txt` is expected.
- Each language's `.gitignore` covers its own build output (`.build/`, `target/`, `zig-out/`, `bin/`, `obj/`, ...). The
  working tree will often contain ignored build artifacts; do not commit them and do not treat their absence as an
  error.
- The lottery derives the build output it must not copy from the template's own `.gitignore` (through git), so a
  bootstrapped folder never inherits a stale puzzle input or a compiled binary. It writes `<year>-day-<dd>/` folders in
  the repository root, which are committed like any other solution. The static `IGNORED_*` sets in `bootstrap.py` only
  apply where git is unavailable, so keep a template's build output in its `.gitignore`.
