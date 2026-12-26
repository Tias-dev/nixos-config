{
  inputs,
  config,
  ...
}: let
  inherit (config.flake.lib) mkSendMailProgram mkTailscaleService;
in {
  flake.hosts.laptop-tias = {
    username = "tias";
    system = "x86_64-linux";
    modules = {
      bundles = ["base" "develop" "desktop"];
      nixos = [
        "umbriel"
        "vial"
        "bluetooth"
        "zsh"
        "efiBoot"
        "sops"
        "xray-client"
        "docker"
        "rutranslit"
        inputs.disko.nixosModules.disko
      ];
      homeManager = ["umbriel" "deploy" "zsh" "neovim" "kitty" "alacritty" "config-merge" "browser" "recording" "torrent" "documents" "matrix-client" "opencloud-client" "rutranslit"];
    };
    nixos = {
      homeManager = true;
    };

    sshKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICx5NtGFqXj14jHKzORv2h7ugdDocSwOc7QaznKSDnn9 tias@laptop-tias"
    ];

    config = {
      homeManager = {system, ...}: {
        neovim-package = inputs.tias-nixvim.lib.neovimWithChangedOptions system {
          all-langs.enable = true;
          langChanger = {
            enable = true;
            preset = "umbriel";
          };
        };

        desktop = {
          primary-monitor = {
            name = "AU Optronics 0xE0B2 Unknown";
            mode = {
              width = 1920;
              height = 1080;
              refresh = 165.0;
            };
            extraNiriSettings = {
              scale = 1;
            };
          };
          secondary-monitor-name = "HDMI-A-2";
        };
      };
      nixos = {
        config,
        lib,
        username,
        ...
      }: {
        options.swap-size = lib.mkOption {
          type = lib.types.int;
          default = 16 * 1024; # 16 GB
          description = "swap size in MB(by default 16GB)";
        };
        imports = [
          (mkSendMailProgram {
            userEmail = "www.tias.dev@gmail.com";
            passwordPath = config.sops.secrets.tias-dev-email-pass.path;
          })
          (mkTailscaleService {})
        ];
        config = {
          # to be able to upload arduino brains over /dev/tty<some> port
          users.users.${username}.extraGroups = ["dialout"];

          # nvidia prime graphics
          hardware.graphics.enable = true;

          nixpkgs.config.allowUnfree = true;
          hardware.nvidia.open = false; # My nvidia GPU not supported by open source driver so i set proprietary one

          # There is my graphics config for integrated Intel Gpu and dedicated Nvidia rtx 4050 gpu
          # You may change this config to you hardware preset
          services.xserver.videoDrivers = [
            "modesetting" # intel iGPU
            "nvidia"
          ];

          # see https://wiki.nixos.org/wiki/NVIDIA#Hybrid_graphics_with_PRIME
          hardware.nvidia = {
            modesetting.enable = true; # for wayland support
            prime = {
              offload = {
                enable = true;
                enableOffloadCmd = true;
              };

              intelBusId = "PCI:0@0:2:0";
              nvidiaBusId = "PCI:1@0:0:0";
            };
          };

          sops.secrets.tias-dev-email-pass = {
            sopsFile = ../../secrets/forgejo/secrets.yaml;
            key = "mail-password";
            format = "yaml";
            owner = "tias";
          };

          swapDevices = [
            {
              device = "/swap.img";
              size = config.swap-size;
            }
          ];
          boot.loader = {
            efi = {
              efiSysMountPoint = lib.mkForce "/boot";
            };
          };
          disko.devices = {
            disk.main = {
              device = "/dev/disk/by-id/nvme-HFS001TEJ9X110N_5YD7N027214707U46";
              type = "disk";
              content = {
                type = "gpt";
                partitions = {
                  ESP = {
                    label = "ESP";
                    name = "ESP";
                    size = "1G";
                    type = "EF00";
                    content = {
                      type = "filesystem";
                      format = "vfat";
                      mountpoint = "/boot";
                      mountOptions = ["umask=0077"];
                      extraArgs = ["-F" "32"];
                    };
                  };
                  luks = {
                    label = "CRYPTLVM";
                    size = "100%";
                    content = {
                      type = "luks";
                      name = "cryptroot";
                      settings.allowDiscards = true;
                      content = {
                        type = "lvm_pv";
                        vg = "vg0";
                      };
                    };
                  };
                };
              };
            };
            lvm_vg = {
              vg0 = {
                type = "lvm_vg";
                lvs = {
                  nixos = {
                    size = "400G";
                    content = {
                      type = "filesystem";
                      format = "ext4";
                      mountpoint = "/";
                      extraArgs = ["-L" "nixos"];
                    };
                  };
                  games = {
                    size = "100%FREE";
                    content = {
                      type = "filesystem";
                      format = "ext4";
                      extraArgs = ["-L" "games"];
                    };
                  };
                };
              };
            };
          };
        };
      };
    };
  };
}
