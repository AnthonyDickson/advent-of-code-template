# Advent of Code - Kotlin

A Kotlin/JVM template for Advent of Code, built with [Gradle](https://gradle.org/) and its Kotlin DSL.

The solutions are written in a functional style: pure, expression-bodied functions, function references, and collection
pipelines in place of mutable state. Two libraries are on the classpath for when the standard library falls short,
though the starter code does not use them:

- [Arrow](https://arrow-kt.io/) for errors as values: `Either`, the `either { }` builder, and `Raise` for functions that
  can fail.
- [kotlinx.collections.immutable](https://github.com/Kotlin/kotlinx.collections.immutable) for persistent data
  structures such as `PersistentList` and `PersistentMap`, whose `adding`/`putting` return a new collection that shares
  structure with the old one.

The build treats warnings as errors and enables Kotlin's return value checker, so discarding the result of a pure
function (for example calling `map` and ignoring the list it returns) fails the build.

## Getting Started

Refer to the repository's shared [flake.nix](../../flake.nix) for the packages needed to compile this project. If you
have `nix`, run `nix develop .#kotlin` from anywhere inside the repository to enter a dev shell with all of the
dependencies installed.

Gradle comes from the dev shell, so the project has no Gradle wrapper. It downloads the Kotlin compiler and the test
libraries on the first run and caches them under `~/.gradle`.

The language server is JetBrains' [`kotlin-lsp`](https://github.com/Kotlin/kotlin-lsp), which the repository's Helix
config starts with `kotlin-lsp --stdio`. Its completions only insert text once the editor runs a command the server
attaches to them, which no Helix release does yet, so the dev shell's `hx` is a build of Helix master, with a fix from a
fork so that accepting a completion keeps you in insert mode. The fork is not in Helix's binary cache, so the first `nix
develop .#kotlin` after its pin moves compiles Helix for a few minutes. With it:

- Select a completion with Tab (or `C-n`) and accept it with Enter. Nothing is previewed in the buffer while you choose,
  since the server only sends the text after you accept.
- Run `:workspace-trust` once in the repository (or answer Trust when prompted). Helix master does not load the
  repository's `.helix/languages.toml`, which selects `kotlin-lsp`, until the workspace is trusted, and asks again after
  that file changes.

## Useful Commands

- Build and run:

  ```shell
  just run
  ```

- Run tests:

  ```shell
  just test
  ```

- Package an executable jar and run it:

  ```shell
  just build
  java -jar build/libs/aoc.jar
  ```

- Format the entire project with `ktfmt`:

  ```shell
  just fmt
  ```

- Benchmark:

  ```shell
  just benchmark
  ```
