# SimpleStudio's TestFlight credentials, for simple-pipe's
# mobile/scripts/testflight.sh, which signs and uploads on this home's Mac
# over ssh and reads them from the SIMPLESTUDIO_* variables.
#
# The key and the identity are SimpleStudio's own, apart from my App Store
# Connect key, so either can be revoked without the other. The .p12's
# password is the non-secret "simplestudio": agenix guards the file, and
# macOS cannot import a .p12 without one.
{ config, lib, ... }:
let
  cfg = config.dotfiles.tooling.simpleStudio;

  # The IDs authenticate nothing without the key, so they stay in plaintext.
  # They name the key in the secret; replace them when re-encrypting it.
  keyId = "GQPGZUWMM4";
  issuerId = "ef1c3fa8-e9ae-4581-b6c8-fea147b0786a";

  # agenix's default paths are shell fragments; these are plain paths the
  # session variables can name.
  dir = "${config.xdg.configHome}/simplestudio";
  keyPath = "${dir}/AuthKey_${keyId}.p8";
  p12Path = "${dir}/distribution.p12";
in
{
  config = lib.mkIf cfg.enable {
    age.secrets.simplestudio-asc-api-key = {
      file = ../../../secrets/simplestudio-asc-api-key.age;
      path = keyPath;
    };
    age.secrets.simplestudio-distribution-p12 = {
      file = ../../../secrets/simplestudio-distribution-p12.age;
      path = p12Path;
    };

    home.sessionVariables = {
      SIMPLESTUDIO_ASC_KEY_ID = keyId;
      SIMPLESTUDIO_ASC_ISSUER_ID = issuerId;
      SIMPLESTUDIO_ASC_KEY_PATH = keyPath;
      SIMPLESTUDIO_DISTRIBUTION_P12 = p12Path;
    };
  };
}
