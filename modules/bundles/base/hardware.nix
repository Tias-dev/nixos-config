{
  flake.modules.nixos.hardware = {
    hardware.enableAllFirmware = true;
    services.fwupd.enable = true;
  };
}
