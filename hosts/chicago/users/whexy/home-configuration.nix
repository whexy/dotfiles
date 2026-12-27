{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    agenticTooling.video.editing.enable = true;
    streaming.bilibili.enable = true;
    # The built-in screen and camera. The camera has no 4K mode.
    streaming.obs = {
      enable = true;
      camera = {
        id = "6C707041-05AC-0011-000D-000000000001";
        name = "MacBook Pro Camera";
        width = 1920;
        height = 1080;
      };
      display = {
        uuid = "00093182-3487-401C-0000-0000CB78BFE3";
        width = 3024;
        height = 1986;
      };
    };
  };

  home.stateVersion = "26.05";
}
