{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    agenticTooling.iphoneUse.enable = true;
    t3code.mesh.enable = true;
    tooling.cloudflare.terraformToken.enable = true;
  };

  home.stateVersion = "26.05";
}
