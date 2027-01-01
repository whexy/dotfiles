{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    tooling.simpleStudio.enable = true;
    agenticTooling.spark.enable = true;
    streaming.obs = {
      enable = true;
      # Insta360 Link 2 Pro. The ID includes the USB port, so it changes when
      # the camera moves to another one.
      camera = {
        id = "0x11000002e1a4c06";
        name = "Insta360 Link 2 Pro";
        width = 3840;
        height = 2160;
      };
      display = {
        uuid = "4C070E2C-1ED1-4F6A-BD84-7D70C2D08798";
        width = 5120;
        height = 2880;
      };
    };
  };

  # 0 disables the screen saver: the display goes dark instead.
  targets.darwin.currentHostDefaults."com.apple.screensaver".idleTime = 0;

  home.stateVersion = "26.05";
}
