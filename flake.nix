{
  description = "Advent of Code development environments";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Helix master for the Kotlin shell only: kotlin-lsp inserts a completion
    # through the item's command, which no Helix release runs yet
    # (helix-editor/helix@d3ff1caf6). The fork adds one fix on top, so that
    # accepting a kotlin-lsp completion stays in insert mode
    # (AnthonyDickson/helix#1). Being a fork, it is not on helix.cachix.org and
    # builds locally; it keeps Helix's own nixpkgs and Rust pins, which are
    # what Helix's CI tests. Point this back at `github:helix-editor/helix`
    # once the fix is upstream, and drop it (and `helix-master` in
    # `nix/languages/kotlin.nix`) once a release includes both commits.
    helix.url = "github:AnthonyDickson/helix/fix/show-document-keep-mode";
  };

  outputs =
    {
      self,
      nixpkgs,
      rust-overlay,
      helix,
      ...
    }:
    let
      devshells = import ./nix/devshells.nix;
      overlays = [
        (import rust-overlay)
        # Language files only receive `pkgs`, so expose the flake's package
        # there under its own name, leaving nixpkgs' `helix` untouched.
        (final: _: { helix-master = helix.packages.${final.stdenv.hostPlatform.system}.default; })
      ];
    in
    {
      # `nix develop .#<language>` from anywhere in the repository.
      # `nix develop` (or `.#default`) provides only the shared tooling.
      devShells = nixpkgs.lib.genAttrs devshells.systems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system overlays;
            # The Kotlin shell's language server is a proprietary JetBrains
            # binary (see `nix/packages/kotlin-lsp`); allow it by name and nothing else.
            config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "kotlin-lsp" ];
          };
          mkShell =
            spec:
            let
              attrs = spec pkgs;
            in
            pkgs.mkShell (
              attrs
              // {
                # The shared tooling is added to every shell, including `default`.
                packages = devshells.common pkgs ++ attrs.packages;
              }
            );
        in
        {
          default = mkShell (_: { packages = [ ]; });
        }
        // nixpkgs.lib.mapAttrs (_: mkShell) devshells.languages
      );
    };
}
