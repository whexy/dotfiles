# GTX 1660 Super (Turing) beside the Alder Lake iGPU. The monitor is wired to
# the iGPU; the Nvidia card serves CUDA, containers, and programs launched
# through PRIME offload (`nvidia-offload`). The host has no desktop, but
# `services.xserver.videoDrivers` is still what makes NixOS load the driver.
{ config, ... }:
{
  services.xserver.videoDrivers = [
    "modesetting"
    "nvidia"
  ];

  hardware.nvidia = {
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    # Turing is the oldest generation the open kernel module supports.
    open = true;
    modesetting.enable = true;
    nvidiaSettings = false;
    prime = {
      offload = {
        enable = true;
        enableOffloadCmd = true;
      };
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };

  hardware.nvidia-container-toolkit.enable = config.dotfiles.virtualization.docker.enable;

  # EGL would otherwise take Mesa's iGPU.
  dotfiles.hardware.gpu = {
    vendor = "nvidia";
    environment.__EGL_VENDOR_LIBRARY_FILENAMES = "${config.hardware.nvidia.package}/share/glvnd/egl_vendor.d/10_nvidia.json";
  };
}
