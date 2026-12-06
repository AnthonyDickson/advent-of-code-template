# The new Roc compiler ships as a prebuilt binary release from roc-lang/roc;
# nixpkgs still packages a build of the old compiler. Pin the release here,
# keep the `roc:` entry in the templates' `app` headers in step with it, and
# unpack the prebuilt binary, which is statically linked on Linux and so needs
# no patching.
{
  stdenvNoCC,
  fetchurl,
}:
let
  version = "0.1.0";
  asset =
    {
      x86_64-linux = {
        platform = "linux_x86_64";
        hash = "sha256-QPPkP3YtvxhZcgFzmm9kW63NBe2/nqNTgFxUU6kzbP0=";
      };
      aarch64-linux = {
        platform = "linux_arm64";
        hash = "sha256-Y1w4oBKP3HfP5PIl7NLiE+JPBP5l48y6/qXKIOBB0B8=";
      };
      aarch64-darwin = {
        platform = "macos_apple_silicon";
        hash = "sha256-YUPtfrK1vrrvpsS0j5fe3g6XZE1P3gdrYlgHbL7PxQQ=";
      };
    }
    .${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "roc";
  inherit version;

  src = fetchurl {
    url = "https://github.com/roc-lang/roc/releases/download/${version}/roc-${asset.platform}-${version}.tar.gz";
    inherit (asset) hash;
  };

  sourceRoot = "roc-${asset.platform}-${version}";
  installPhase = ''
    install -Dm755 roc $out/bin/roc
  '';
}
