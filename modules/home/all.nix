# Aggregates every dotfiles home feature module (options + config in each
# <feature>/default.nix). Capability presets (caps/<cap>.nix) are NOT
# imported here — they are imported selectively via flake.lib.homeCapsModules.
{
  inputs,
  flake,
  config,
  lib,
  ...
}:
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
}
