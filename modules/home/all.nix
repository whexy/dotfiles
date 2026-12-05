# Aggregates every dotfiles home feature module (options + config in each
# <feature>/default.nix). Capability presets (caps/<cap>.nix) are NOT
# imported here — they are imported selectively via flake.lib.homeCapsModules.
{
  inputs,
  flake,
  config,
  lib,
  pkgs,
  ...
}:
let
  # Runs the command it is given, if any, so launchd can prepend it to the
  # agent's program.
  clearStaleGeneration = pkgs.writeShellScript "agenix-clear-stale-generation" ''
    generation=$(${pkgs.coreutils}/bin/basename "$(${pkgs.coreutils}/bin/readlink "${config.age.secretsDir}")" 2>/dev/null) || true
    case $generation in "" | *[!0-9]*) generation=0 ;; esac
    ${pkgs.coreutils}/bin/rm -rf "${config.age.secretsMountPoint}/$((generation + 1))"
    if [ "$#" -gt 0 ]; then exec "$@"; fi
  '';
in
{
  imports = [
    inputs.agenix.homeManagerModules.default
    flake.lib.agenixPq.home
    inputs.nix-index-database.homeModules.default
  ]
  ++ flake.lib.importDir ./. {
    pattern = "default.nix";
    exclude = [ "caps/" ];
  };

  # The post-quantum identity first, then the SSH key the classic files are
  # encrypted to. A user cannot read the host key, so that one is generated
  # on the machine for agenix alone; agenix's default, ~/.ssh/id_ed25519, may
  # be a personal login key.
  age.identityPaths = [
    config.age.key.path
    (
      if config.home.username == "root" then
        "/etc/ssh/ssh_host_ed25519_key"
      else
        "${config.home.homeDirectory}/.ssh/agenix_ed25519"
    )
  ];

  # agenix's agent sets KeepAlive.Crashed = false, which launchd reads as
  # "restart after every exit that is not a crash", so every few seconds it
  # decrypts into a new generation and deletes the previous one, and a path
  # resolved through the agenix symlink vanishes while in use. Restarting
  # only after a failed run keeps the retry; activation and login still
  # start it.
  launchd.agents.activate-agenix.config.KeepAlive = lib.mkForce { SuccessfulExit = false; };

  # agenix decrypts into generation <current + 1>, each file to a 0400 .tmp
  # before moving it into place. A run killed in between leaves that .tmp,
  # and every later run picks the same generation and fails to open it, so
  # the secrets stop updating until the folder is removed. That generation is
  # never the live one, so clear it before each run.
  launchd.agents.activate-agenix.config.ProgramArguments = lib.mkBefore [ "${clearStaleGeneration}" ];
  systemd.user.services.agenix = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Service.ExecStartPre = "${clearStaleGeneration}";
  };
}
