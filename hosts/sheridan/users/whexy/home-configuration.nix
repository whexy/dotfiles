{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    wm.darwin.windowManager = "aerospace";
    tooling.simpleStudio.enable = true;
    agenticTooling = {
      iphoneUse.enable = true;
      spark.enable = true;
    };
  };

  home.stateVersion = "26.05";
}
