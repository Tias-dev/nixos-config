{inputs, ...}: {
  config.flake.modules.nixos.umbriel = {
    config,
    username,
    pkgs,
    lib,
    ...
  }: {
    tui-greeter.enable = false;

    imports = [inputs.noctalia-greeter.nixosModules.default];
    services.greetd.settings = lib.mkIf (config.boot.initrd.luks.devices != {}) {
      initial_session = {
        # bypass auth if OS behind LUKS encryption
        command = "start-umbriel";
        user = username;
      };
    };
    services.displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        user = {
          default = username;
        };
        appearance = {
          wallpaper = {
            path = "${../../../../docs/wallpaper.jpg}";
            fill_mode = "crop";
          };
        };
        cursor = {
          theme = "Bibata-Modern-Ice";
          size = 24;
          path = pkgs.bibata-cursors;
        };
      };
    };
  };
}
