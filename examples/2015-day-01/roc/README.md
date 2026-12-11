# Advent of Code - Roc

A [Roc](https://www.roc-lang.org/) template for Advent of Code, built on the
[basic-cli](https://github.com/roc-lang/basic-cli) platform.

## Getting Started

Refer to the repository's shared [flake.nix](../../../flake.nix) for the packages needed to run this project. If you
have `nix`, run `nix develop .#roc` from anywhere inside the repository to enter a dev shell with all of the
dependencies installed. The dev shell provides a pinned release of Roc's new compiler, which nixpkgs does not package
yet.

## Useful Commands

- Run tests:

  ```shell
  just test
  ```

- Run the program:

  ```shell
  just run
  ```

- Build an optimized executable at `./main`, then run it:

  ```shell
  just build
  ./main
  ```

- Type-check the app without running it:

  ```shell
  just check
  ```

- Format the sources:

  ```shell
  just fmt
  ```

- Benchmark:

  ```shell
  just benchmark
  ```

## Layout

- `src/Aoc.roc` holds `solve_part_one` and `solve_part_two`, the two functions to implement.
- `tests.roc` holds the `expect` tests that `just test` runs. It sits next to `main.roc` rather than in a `test/` folder
  because Roc refuses imports that climb out of a file's directory, and its name keeps it out of the results recorder's
  line count.
- `main.roc` reads `input.txt` and prints both answers.

## Notes

- Roc keeps compiling after it reports an error, and runs the program anyway when the error is not fatal, so use `just
  check` when `just run` prints output despite diagnostics.
- `just test` only compiles `tests.roc` and `src/Aoc.roc`, so it needs nothing downloaded. The first `just run`, `just
  check` or `just build` fetches the `basic-cli` platform and caches it under `~/.cache/roc`, so that first run needs
  network.

## Code Style

Roc 0.1.0 comes from a compiler rewrite that also changed the syntax, so older Roc code, blog posts and answers you find
online (`\x ->` lambdas, `List.walk`, `Task`, `camelCase` names) no longer apply. Use these as the references:

- the [tutorial](https://www.roc-lang.org/tutorial/), which targets Roc 0.1.0,
- the [official examples](https://www.roc-lang.org/examples/), each validated against the Roc version it names, and
- the [basic-cli examples](https://github.com/roc-lang/basic-cli/tree/main/examples) and
  [API documentation](https://roc-lang.github.io/basic-cli/) for the platform `main.roc` runs on.

The conventions this template follows, all taken from those sources:

- `roc fmt` (`just fmt`) is the only formatter and has no options. It indents with tabs.
- Values and functions are `snake_case`; types, tags and modules are capitalised, and a module's file is named after it,
  which is why the solution lives in `src/Aoc.roc` as the `Aoc :: {}.{ ... }` module.
- Functions that perform effects end in `!`. The solution functions stay pure; only `main!` reads the file and prints.
- Annotate top-level functions (`solve_part_one : Str -> I64`) and write tests as top-level `expect` statements in
  `tests.roc`, which `roc test` runs. `roc test` also runs any `expect` it finds in the modules a file imports.
- Prefer method calls (`input.to_utf8()`, `list.len()`) to the qualified form (`List.len(list)`). Numeric literals are
  the exception: `(2 + 3).to_str()` defaults to `Dec` and gives `"5.0"`, so name the type (`I64.to_str(2 + 3)`).
- Loops come in two equally idiomatic styles: `fold` and `fold_until`, or `for` and `while` over local `var $name`
  bindings with `break` or `return`. Pick whichever reads more clearly for the problem.
- Handle recoverable failures with `Try` and `?`; `crash` is only for unreachable branches and placeholders. Use `dbg`
  for temporary debugging output.

## Editor Support

The dev shell provides an `hx` with Roc syntax highlighting, from the community
[tree-sitter-roc](https://github.com/faldor20/tree-sitter-roc) grammar, since Helix ships no Roc grammar of its own. The
repository's shared [.helix/languages.toml](../../../.helix/languages.toml) starts the compiler's own language server
(`roc experimental-lsp`) for diagnostics, hover, go to definition, completion and rename, and formats with `roc fmt`.
Open the editor from inside the dev shell; another `hx` gets the language server but no highlighting.

The language server is experimental and also reports warnings from inside the cached `basic-cli` platform, which can be
ignored.

## Upgrading Roc

The compiler is nixpkgs' `roc`, added in the shared [nix/languages/roc.nix](../../../nix/languages/roc.nix), so it moves
with the repository's nixpkgs pin. After `just update-flake`, check `roc version` in the dev shell and keep the `roc:`
entry in the `app` header of `main.roc` in step with it.

A newer compiler can also need a newer [basic-cli](https://github.com/roc-lang/basic-cli/releases) release, whose notes
name the oldest Roc it supports.
