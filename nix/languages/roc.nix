pkgs: {
  # The compiler release, pinned in `../packages/roc.nix`; keep the `roc:`
  # entry in the templates' `app` headers in step with it. It also provides the
  # language server, as `roc experimental-lsp`.
  #
  # Helix ships no Roc grammar, so the shell provides an `hx` whose runtime
  # adds one; see `../packages/helix-roc.nix`.
  packages = [
    (pkgs.callPackage ../packages/roc.nix { })
    (pkgs.callPackage ../packages/helix-roc.nix { }) # editor
  ];
}
