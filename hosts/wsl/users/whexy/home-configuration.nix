{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    agenticTooling.video.editing.enable = true;
    # No post-quantum key yet, so no tunnel token to run its tunnel with
    # (secrets/secrets.nix offline).
    tunnels.enable = false;
  };

  home.stateVersion = "26.05";
}
