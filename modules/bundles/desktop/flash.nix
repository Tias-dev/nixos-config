{config, ...}: let
  inherit (config.flake.meta) fileManager;
in {
  flake.modules.homeManager.flash-drive = {pkgs, ...}: {
    services.udiskie = {
      enable = true;
      settings = {
        program_options = {
          file_manager = fileManager.binPath pkgs;
        };
      };
    };
  };
  flake.modules.nixos.flash-drive = {
    services.udisks2.enable = true;
  };
}
