{ pkgs, ... }:

# celld, the CLI for deploying to and operating the cluster's celld fleets
# (https://celld.dev). Mixed versions cannot share a fleet, so this pin
# follows clusters-work's `nix/packages/celld.nix`, which moves together with
# the fleets' image.
let
  inherit (pkgs) lib stdenv;
  version = "0.6.3";
  assets = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-gnu";
      hash = "sha256-UISgg0cs8DZVGn6sY/ok0iu5pWMjxRf2MgVyTBJ4MEc=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-gnu";
      hash = "sha256-bWF8358EnkPKak43xMzl2ONTlcjoazccmE0yun2AO/U=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-Lfawg2k0XbjB+aXtzzkyzsqm+zX0ZYV1ptsX3yjCI3E=";
    };
  };
  asset = assets.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "celld";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/denoland/celld/releases/download/v${version}/celld-${asset.target}.gz";
    inherit (asset) hash;
  };
  dontUnpack = true;

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ pkgs.autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    gunzip -c $src >$out/bin/celld
    chmod 755 $out/bin/celld
    runHook postInstall
  '';

  nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
  doInstallCheck = true;

  # Moves only with the fleets, by hand (see above).
  passthru.updater = null;

  meta = {
    description = "Self-hosted, distributed Durable Objects";
    homepage = "https://celld.dev";
    changelog = "https://github.com/denoland/celld/releases/tag/v${version}";
    license = lib.licenses.asl20;
    mainProgram = "celld";
    platforms = builtins.attrNames assets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
