{
  config,
  inputs,
  ...
}: let
  inherit (config.flake) ssh-keys;
in {
  config.flake.modules.nixos = {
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
      lib,
      username,
      modulesPath,
      ...
    }: {
      imports = [
        inputs.nixos-hardware.nixosModules.rasberry-pi-5
        (modulesPath + "/installer/scan/not-detected.nix")
      ];
      # default hardware setup:
      config = {
        fileSystems."/" = {
          device = "/dev/disk/by-label/NIXOS_SD";
          fsType = "ext4";
        };

        fileSystems."/boot/firmware" = {
          device = "/dev/disk/by-label/FIRMWARE";
          fsType = "vfat";
          options = ["fmask=0022" "dmask=0022"];
        };

        nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

        # default config
        networking = {
          hostName = "rasberry-pin";
          networkmanager = {
            enable = true;
            ensureProfiles = {
              environmentFiles = ["/etc/nixos/wifi.env"];
              profiles = {
                home-wifi = {
                  connection = {
                    id = "home-wifi";
                    type = "wifi";
                    autoconnect = true;
                  };
                  wifi = {
                    mode = "infrastructure";
                    ssid = "Redmi";
                  };
                  wifi-security = {
                    key-mgmt = "wpa-psk";
                    psk = "$WIFI_PSK";
                  };
                  ipv4.method = "auto";
                  ipv6.method = "auto";
                };
              };
            };
          };
        };

        # Включаем Flakes и новый CLI
        nix.settings.experimental-features = ["nix-command" "flakes"];

        # Настройка сети и SSH для удалённого управления
        networking.useDHCP = true;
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
  };
}
