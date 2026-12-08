{
  config,
  inputs,
  ...
}: let
  inherit (config.flake) ssh-keys;
in {
  config.flake.modules = {
    nixos = {
      remote-servers = {
        modulesPath,
        lib,
        pkgs,
        username,
        domain ? null,
        ...
      }: {
        imports = [
          inputs.disko.nixosModules.disko
          (modulesPath + "/installer/scan/not-detected.nix")
          (modulesPath + "/profiles/qemu-guest.nix")
          ./_generic/hardware-configuration.nix
        ];

        boot.loader.grub = {
          efiSupport = true;
          efiInstallAsRemovable = true;
        };

        services.openssh = {
          enable = true;
          ports = [10100];
          settings = {
            PermitRootLogin = "no";
            PasswordAuthentication = false;
          };
        };
        services.fail2ban.enable = true;

        environment.systemPackages = map lib.lowPrio (with pkgs; [
          curl
          gitMinimal
        ]);

        networking = {
          inherit domain;
        };
        security.sudo.wheelNeedsPassword = false;
        nix.settings.trusted-users = ["root" "${username}"];
        users.users = {
          ${username} = {
            isNormalUser = true;
            extraGroups = ["wheel" "networkmanager" "docker"];
            openssh.authorizedKeys.keys = ssh-keys;
            initialHashedPassword = "$6$QnO.qxlgQ6te0gd2$yMVE8G83vQ7m5fv9roswV3Z7i2x5eHz3SFXjX1QItgLHqrlMvURKHe89jiKCZ.pArdZXq77LRCEyIsZ0QhC0l.";
          };
        };

        # for home-manager
        programs.dconf.enable = true;
      };
      rpi5 = {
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
          # default config
          networking = {
            hostName = hostname;
            networkmanager.enable = false;
            # Включаем wpa_supplicant для автоподключения при загрузке
            wireless = {
              enable = true;
              networks = {
                "ВЗРЫВ" = {
                  psk = "qwerty2411";
                };
              };
            };
          };

          # Включаем Flakes и новый CLI
          nix.settings.experimental-features = ["nix-command" "flakes"];

          # Настройка сети и SSH для удалённого управления
          services.openssh = {
            enable = true;
            settings = {
              PasswordAuthentication = false; # лучше заходить по SSH-ключу
              PermitRootLogin = "no";
            };
          };

          # Основной пользователь
          users.users.${username} = {
            isNormalUser = true;
            extraGroups = ["wheel" "networkmanager"];
            openssh.authorizedKeys.keys = ssh-keys;
            initialHashedPassword = "$6$QnO.qxlgQ6te0gd2$yMVE8G83vQ7m5fv9roswV3Z7i2x5eHz3SFXjX1QItgLHqrlMvURKHe89jiKCZ.pArdZXq77LRCEyIsZ0QhC0l.";
          };
          nix.settings.trusted-users = [ "root"  "@wheel" ];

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
      # extra substituters for raspberry packages
      nixos = {
        boot.binfmt.emulatedSystems = ["aarch64-linux"]; # for cross compile arm64 packages
        nix.settings = {
          extra-substituters = [
            "https://nixos-raspberrypi.cachix.org"
          ];
          extra-trusted-public-keys = [
            "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
          ];
        };
      };
    };
  };
}
