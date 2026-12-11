pkgs: {
  # The compiler follows nixpkgs; keep the `roc:` entry in the templates' `app`
  # headers in step with `pkgs.roc.version`. It also provides the language
  # server, as `roc experimental-lsp`.
  #
  # Helix ships no Roc grammar, so the shell provides an `hx` whose runtime
  # adds one; see `../packages/helix-roc.nix`.
  packages = [
    pkgs.roc
    (pkgs.callPackage ../packages/helix-roc.nix { }) # editor
  ];
}
