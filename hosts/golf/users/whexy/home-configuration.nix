{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    wm.darwin.windowManager = "aerospace";
    # No tunnel token until this home has a post-quantum key
    # (secrets/secrets.nix).
    t3code.server.tunnel.enable = false;
    agenticTooling = {
      video.editing.enable = true;
      iphoneUse.enable = true;
    };
  };

  home.stateVersion = "26.05";
}
