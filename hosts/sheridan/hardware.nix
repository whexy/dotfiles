_: {
  dotfiles.hardware = {
    keyboards = [
      # VGN V98Pro V3
      {
        vendorId = 12815;
        productId = 20565;
        isPointingDevice = true;
      }
      # VGN V98Pro V3 over Bluetooth
      {
        vendorId = 1118;
        productId = 64;
        isPointingDevice = true;
      }
    ];
  };

  # Minutes idle; only the display sleeps (dotfiles.power.alwaysOn).
  power.sleep.display = 10;
}
