{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    panel.linuxBar = "eww";
    wm.niri.idleLock.enable = false;
    # No tunnel token until this home has a post-quantum key
    # (secrets/secrets.nix).
    t3code.server.tunnel.enable = false;
  };

  home.stateVersion = "26.05";
}
