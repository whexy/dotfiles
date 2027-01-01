{ flake, hostName, ... }:
{
  dotfiles = {
    githubRunners = {
      t3code.enable = true;
      simpleStudio.enable = true;
    };
    network = {
      # Ethernet (en0) gives sheridan a public campus address; en1 is Wi-Fi.
      tailscaleOnly.interfaces = [
        "en0"
        "en1"
      ];
    };
  };

  imports = flake.lib.darwinHost {
    system = "aarch64-darwin";
    inherit hostName;
    caps = [
      "base"
      "headless-mac"
      "gui"
    ];
    modules = [ ./hardware.nix ];
  };

  system.stateVersion = 6;
}
