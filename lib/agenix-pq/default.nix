# The post-quantum identity ryantm/agenix#468 gives agenix, for the pinned
# agenix that lacks it. Its modules declare #468's options with its defaults
# and generate the key as it does, so the agenix that carries #468 replaces
# them without moving a key; they step aside once the pinned agenix declares
# `age.requirePostQuantum`. #468's `warnOnLegacyEncryption` and its sysusers
# unit are not carried.
{ inputs }:
let
  upstream =
    builtins.length (
      builtins.split "requirePostQuantum" (builtins.readFile "${inputs.agenix}/modules/age.nix")
    ) > 1;
in
{
  # NixOS and nix-darwin.
  system = if upstream then { } else ./system.nix;
  home = if upstream then { } else ./home.nix;
}
