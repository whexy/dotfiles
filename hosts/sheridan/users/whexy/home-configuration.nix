{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.host-user ];

  dotfiles = {
    tooling.simpleStudio.enable = true;
    agenticTooling.spark.enable = true;
    streaming.bilibili.enable = true;
    streaming.obs = {
      enable = true;
      # Insta360 Link 2 Pro. The ID includes the USB port, so it changes when
      # the camera moves to another one.
      cameraId = "0x11000002e1a4c06";
      displayUuid = "4C070E2C-1ED1-4F6A-BD84-7D70C2D08798";
    };
  };

  home.stateVersion = "26.05";
}
