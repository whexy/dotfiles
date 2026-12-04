# Services group: OpenSSH server and the T3 Code TestFlight runner.
{ lib, ... }:
{
  options.dotfiles.services = {
    openssh = {
      enable = lib.mkEnableOption "the OpenSSH server";

      hardened = lib.mkEnableOption ''
        hardened OpenSSH settings for internet-facing hosts (no root login,
        no password authentication)'';
    };

    t3codeRunner.enable = lib.mkEnableOption ''
      a GitHub Actions runner for whexy/t3code's ios-testflight job (Darwin
      only), labelled t3-testflight'';
  };
}
