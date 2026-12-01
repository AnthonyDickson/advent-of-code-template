# The new Roc compiler only ships as a nightly binary release from
# roc-lang/nightlies; nixpkgs still packages the old alpha4 line. Pin the
# nightly here, keep the `roc:` entry in the templates' `app` headers in step
# with it, and unpack the prebuilt binary, which is statically linked on Linux
# and so needs no patching.
{
  stdenvNoCC,
  fetchurl,
}:
let
  stamp = "2026-11-30-67e986d";
  version = "nightly-${stamp}";
  asset =
    {
      x86_64-linux = {
        platform = "linux_x86_64";
        hash = "sha256-/384nAh1rZvqZlR/mANsKVP5gPZ+XsDUVhhKjRzfrSg=";
      };
      aarch64-linux = {
        platform = "linux_arm64";
        hash = "sha256-gGB+3s+4EaaVOsfEDrzb08RvaehtRl6EYsqI2h33QTY=";
      };
      aarch64-darwin = {
        platform = "macos_apple_silicon";
        hash = "sha256-b5UBCXpw8R/4lAjj1OHg+oBImZefUo1TJGmHO9QdO84=";
      };
    }
    .${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "roc";
  inherit version;

  src = fetchurl {
    url = "https://github.com/roc-lang/nightlies/releases/download/${version}/roc_nightly-${asset.platform}-${stamp}.tar.gz";
    inherit (asset) hash;
  };

  sourceRoot = "roc_nightly-${asset.platform}-${stamp}";
  installPhase = ''
    install -Dm755 roc $out/bin/roc
  '';
}
