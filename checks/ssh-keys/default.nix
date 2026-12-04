# Every key in flake.lib.sshKeys parses, and no RSA key is under 3072 bits.
{ pkgs, flake, ... }:
let
  inherit (pkgs) lib;
  keys = lib.filterAttrs (_: builtins.isString) flake.lib.sshKeys;
in
pkgs.runCommand "ssh-keys" { nativeBuildInputs = [ pkgs.openssh ]; } ''
  ${lib.concatMapStrings (name: ''
    printf '%s\n' ${lib.escapeShellArg keys.${name}} > key.pub
    if ! fingerprint=$(ssh-keygen -l -f key.pub); then
      echo "sshKeys.${name} is not an SSH public key" >&2
      exit 1
    fi
    case $fingerprint in
      *"(RSA)")
        bits=''${fingerprint%% *}
        if [ "$bits" -lt 3072 ]; then
          echo "sshKeys.${name} is a $bits-bit RSA key; RSA keys need 3072 bits" >&2
          exit 1
        fi
        ;;
    esac
  '') (lib.attrNames keys)}
  touch "$out"
''
