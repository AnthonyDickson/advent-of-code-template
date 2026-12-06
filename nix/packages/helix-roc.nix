# Helix with Roc syntax highlighting. Helix ships no Roc grammar, in 25.07 or on
# master, so this builds the community tree-sitter grammar, which follows the
# new compiler's syntax, and adds it and the Helix flavour of its queries to
# nixpkgs' Helix runtime. nixpkgs' `hx` is a wrapper that fixes HELIX_RUNTIME
# to that runtime, so an extra directory cannot be added from outside it:
# instead this wraps the same unwrapped Helix around the extended runtime. The
# `roc` entry in `.helix/languages.toml` declares the language itself.
#
# The grammar has no releases, so this pins a commit; bump `rev` and `hash`
# together when highlighting falls behind the language.
{
  helix,
  helix-unwrapped,
  tree-sitter,
  fetchFromGitHub,
  runCommand,
  symlinkJoin,
  makeBinaryWrapper,
}:
let
  src = fetchFromGitHub {
    owner = "faldor20";
    repo = "tree-sitter-roc";
    rev = "19cc6243c82b2f706810ea71fb8d89000b68b335";
    hash = "sha256-pGvV/5l15vcRKn0oQ599qcgRIth2Fp9ulp6aEouQR+0=";
  };

  grammar = tree-sitter.buildGrammar {
    language = "roc";
    version = "0-unstable-2026-11-08";
    inherit src;
  };

  # Helix reads each runtime file from the first runtime directory holding
  # it, and the wrapper names a single one, so merge Roc into a copy of
  # nixpkgs' runtime rather than layering it on top.
  runtime = runCommand "helix-runtime-roc" { } ''
    mkdir -p $out/grammars $out/queries
    cp -rs ${helix.runtime}/grammars/. $out/grammars/
    cp -rs ${helix.runtime}/queries/. $out/queries/
    ln -s ${grammar}/parser $out/grammars/roc.so
    cp -r ${src}/queries-generated/helix/queries $out/queries/roc
  '';
in
symlinkJoin {
  pname = "helix-roc";
  inherit (helix-unwrapped) version;

  paths = [ helix-unwrapped ];
  nativeBuildInputs = [ makeBinaryWrapper ];

  postBuild = ''
    wrapProgram $out/bin/hx --set HELIX_RUNTIME "${runtime}"
  '';

  meta.mainProgram = "hx";
  passthru = { inherit grammar runtime; };
}
