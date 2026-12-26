{
  inputs,
  config,
  ...
}: let
  inherit (config.flake) ssh-keys;
in {
  config.flake.modules.nixos.rpi5 = {
    pkgs,
    username,
    hostname,
    ...
  }: {
    imports = with inputs.nixos-raspberrypi.nixosModules; [
      raspberry-pi-5.base
      sd-image
    ];

    config = {
      security.sudo.wheelNeedsPassword = false;
      sdImage.compressImage = false;
      # cross compile sops secrets install if enabled
      sops-cross-compile-arm = true;

      networking = {
        hostName = hostname;
        networkmanager.enable = true;
      };

      nix.settings = {
        experimental-features = ["nix-command" "flakes"];
        trusted-users = ["root" "@wheel"];
        extra-substituters = [
          "https://nixos-raspberrypi.cachix.org"
        ];
        extra-trusted-public-keys = [
          "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
      };

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          PermitRootLogin = "no";
        };
      };

      users.users.${username} = {
        isNormalUser = true;
        extraGroups = ["wheel" "networkmanager"];
        openssh.authorizedKeys.keys = ssh-keys;
        initialHashedPassword = "$6$QnO.qxlgQ6te0gd2$yMVE8G83vQ7m5fv9roswV3Z7i2x5eHz3SFXjX1QItgLHqrlMvURKHe89jiKCZ.pArdZXq77LRCEyIsZ0QhC0l.";
      };

      # Полезные базовые утилиты
      environment.systemPackages = with pkgs; [
        git
        vim
        btop
      ];

      # Не меняйте после первой установки
      system.stateVersion = "26.05";
    };
  };
}
