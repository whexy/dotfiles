{ flake, pkgs, ... }:

# simslim turns off the background daemons an Apple simulator does not need
# (https://github.com/MobAI-App/simslim). It drives Xcode's own simulators
# through xcrun, so it needs a full Xcode at run time.
let
  inherit (pkgs) lib;
  version = "0.19.1";
in
pkgs.buildGoModule {
  pname = "simslim";
  inherit version;

  src = pkgs.fetchFromGitHub {
    owner = "MobAI-App";
    repo = "simslim";
    tag = "v${version}";
    hash = "sha256-rNmydPCzoq5zQVkveC0NQaqpppz1b+Maf/ZXL1E69/E=";
  };
  vendorHash = "sha256-y6Nbszl+bmjxRII6pryzv31mZN2BpSTuZYmrEVKxqu4=";

  subPackages = [ "cmd/simslim" ];
  ldflags = [ "-X main.version=${version}" ];

  passthru.updater = flake.lib.updater { kind = "nix-update"; };

  meta = {
    description = "Runs iOS simulators without the background daemons they do not need";
    homepage = "https://github.com/MobAI-App/simslim";
    changelog = "https://github.com/MobAI-App/simslim/releases/tag/v${version}";
    license = lib.licenses.mit;
    mainProgram = "simslim";
    platforms = [ "aarch64-darwin" ];
  };
}
