# Hardware metadata shared by system and Home Manager modules.
# These are descriptive dotfiles options, not NixOS's hardware drivers.
{ config, lib, ... }:
{
  options.dotfiles.hardware = {
    gpu = {
      vendor = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.enum [
            "amd"
            "apple"
            "nvidia"
          ]
        );
        default = null;
        description = ''
          The vendor of the GPU that programs here draw and encode video on;
          null on a machine without one. Platforms that pass a GPU through
          set it themselves.
        '';
      };
      videoEncoder = lib.mkOption {
        type = lib.types.bool;
        default = config.dotfiles.hardware.gpu.vendor != null;
        defaultText = lib.literalExpression "config.dotfiles.hardware.gpu.vendor != null";
        description = "Whether that GPU has a hardware video encoder; NVIDIA's A100 has none.";
      };
      libraryPath = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Library directories a Nix program needs on LD_LIBRARY_PATH to
          reach the GPU's driver, where the driver is not built by Nix.
        '';
      };
      environment = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = ''
          Variables that steer a program onto that GPU, where the driver
          would otherwise pick another one.
        '';
      };
    };

    display = {
      macbookScreen = lib.mkEnableOption ''
        this machine is using a MacBook Retina panel. Linux home modules use
        this to compensate for the 72-DPI macOS versus 96-DPI GTK baseline
      '';

      dynamicIsland = lib.mkEnableOption ''
        this machine's built-in display has a Dynamic Island in place of a
        camera notch, as on the MacBook Pro with PROLED XDR Display
      '';

      autoHideMenuBar = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Auto-hide the macOS menu bar, freeing the top of the screen for a
          status bar such as SketchyBar.
        '';
      };
    };

    headless = lib.mkEnableOption ''
      this machine usually runs without a keyboard, pointing device, or
      display attached'';

    keyboards = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            vendorId = lib.mkOption {
              type = lib.types.int;
              description = "USB or Bluetooth vendor ID.";
            };
            productId = lib.mkOption {
              type = lib.types.int;
              description = "USB or Bluetooth product ID.";
            };
            isPointingDevice = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether the device is also a pointing device.";
            };
            description = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Optional human-readable device name.";
            };
          };
        }
      );
      default = [ ];
      description = "Physical keyboards consumed by tools such as Karabiner.";
    };

    monitors = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            connector = lib.mkOption {
              type = lib.types.str;
              description = "Compositor output name, e.g. HDMI-A-1 or eDP-1.";
            };
            resolution = lib.mkOption {
              type = lib.types.nullOr (
                lib.types.submodule {
                  options = {
                    width = lib.mkOption {
                      type = lib.types.int;
                      description = "Horizontal resolution in pixels.";
                    };
                    height = lib.mkOption {
                      type = lib.types.int;
                      description = "Vertical resolution in pixels.";
                    };
                  };
                }
              );
              default = null;
              description = "Desired resolution; null lets the compositor choose.";
            };
            refreshRate = lib.mkOption {
              type = lib.types.nullOr lib.types.float;
              default = null;
              description = "Refresh rate in Hz; null chooses the highest available.";
            };
            scale = lib.mkOption {
              type = lib.types.nullOr lib.types.float;
              default = null;
              description = "Logical scale factor; null lets the compositor choose.";
            };
          };
        }
      );
      default = [ ];
      description = "Monitor declarations consumed by compositor configuration.";
    };
  };
}
