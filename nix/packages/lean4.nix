# nixpkgs carries Lean 4 on the unversioned `lean4` attribute, but the
# derivation in the pinned nixpkgs fails its install step and its output is in
# no binary cache, so building it is slow as well as broken. Pin the official
# prebuilt toolchain instead, and keep the `lean-toolchain` file in the template
# in step with this version. `lean --server`, which that toolchain provides, is
# the language server, so there is no separate package.
{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
  autoPatchelfHook,
}:
let
  version = "4.36.0";
  asset =
    {
      x86_64-linux = {
        platform = "linux";
        hash = "sha256-K3qx7YuS0uar+vQTRII7UQBk28nAJgysc+tJarLepus=";
      };
      aarch64-linux = {
        platform = "linux_aarch64";
        hash = "sha256-NUcZmBUhke+AlBjOW/Yfj8XyCeXjvgW0i9xJSf2z5yY=";
      };
      aarch64-darwin = {
        platform = "darwin_aarch64";
        hash = "sha256-SaytqHSa0TQ+/xIko9JRCsYe1TNj03tec46MWH596r0=";
      };
    }
    .${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "lean4";
  inherit version;

  src = fetchurl {
    url = "https://github.com/leanprover/lean4/releases/download/v${version}/lean-${version}-${asset.platform}.tar.zst";
    inherit (asset) hash;
  };

  # The Linux binaries need their interpreter and libraries patched to point
  # into the store; the macOS ones are not ELF and need nothing.
  nativeBuildInputs = [
    zstd
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [ autoPatchelfHook ];

  installPhase = ''
    mkdir -p $out
    cp -r ./. $out/
  '';
}
