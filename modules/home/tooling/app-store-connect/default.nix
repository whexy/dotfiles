# App Store Connect: the asc CLI, and my API key where asc, Apple's tools,
# and my scripts find it.
#
# Apple serves a key's .p8 only once, at creation, so the agenix secret is
# its only lasting copy. altool finds the key by ID in
# ~/.appstoreconnect/private_keys; asc, xcodebuild, notarytool, and API
# scripts take it from the ASC_* variables. With all three set, asc skips
# the keychain, so no home needs `asc auth login`.
{
  config,
  lib,
  pkgs,
  perSystem,
  flake,
  ...
}:
let
  cfg = config.dotfiles.tooling.appStoreConnect;

  # The IDs authenticate nothing without the key, so they stay in plaintext.
  # They name the key in the secret; replace them when re-encrypting it.
  keyId = "X35TPPL7V7";
  issuerId = "ef1c3fa8-e9ae-4581-b6c8-fea147b0786a";
  keyPath = "${config.home.homeDirectory}/.appstoreconnect/private_keys/AuthKey_${keyId}.p8";

  # asc refuses a key path with a symlink anywhere in it, and agenix serves
  # the key through two: keyPath, then the secrets directory, which points
  # at the generation activation made last. That target changes on every
  # activation, so asc gets it resolved at each run; `symlink = false` would
  # instead leave the decrypted key in the home on disk.
  asc = pkgs.symlinkJoin {
    inherit (perSystem.self.asc) name meta;
    paths = [ perSystem.self.asc ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/asc --run '
        if [ -n "''${ASC_PRIVATE_KEY_PATH-}" ]; then
          ASC_PRIVATE_KEY_PATH=$(${pkgs.coreutils}/bin/realpath -e -- "$ASC_PRIVATE_KEY_PATH" 2>/dev/null || printf %s "$ASC_PRIVATE_KEY_PATH")
          export ASC_PRIVATE_KEY_PATH
        fi'
    '';
  };
in
{
  config = lib.mkIf cfg.enable {
    dotfiles.agents.skills = import ./skills.nix { inherit pkgs perSystem flake; };
    home.packages = [ asc ];

    age.secrets.app-store-connect-api-key = {
      file = ../../../../secrets/app-store-connect-api-key.age;
      path = keyPath;
    };

    home.sessionVariables = {
      ASC_KEY_ID = keyId;
      ASC_ISSUER_ID = issuerId;
      ASC_PRIVATE_KEY_PATH = keyPath;
    };
  };
}
