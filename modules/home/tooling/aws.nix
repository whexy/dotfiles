# AWS CLI v2 whose default profile reads secrets/aws-credentials.age through
# credential_process, so no key reaches ~/.aws/credentials or the shell
# environment, and credentials already in the environment still win. The
# secret is credential_process's JSON: `Version` 1, `AccessKeyId` and
# `SecretAccessKey`. No default region is set: pass `--region`, or set
# `programs.awscli.settings.default.region` in the home.
{
  config,
  lib,
  pkgs,
  flake,
  ...
}:
let
  # AWS runs credential_process without a shell, so the agenix path expands
  # in this script instead.
  credentials = pkgs.writeShellScript "aws-credentials" ''
    exec ${pkgs.coreutils}/bin/cat ${flake.lib.secretEnv.quote config.age.secrets.aws-credentials.path}
  '';
in
{
  config = lib.mkIf config.dotfiles.tooling.aws.enable {
    age.secrets.aws-credentials.file = ../../../secrets/aws-credentials.age;
    programs.awscli = {
      enable = true;
      settings.default.credential_process = "${credentials}";
    };
  };
}
