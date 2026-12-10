{
  configurations-lib,
  inputs,
  ...
}: {
  config = configurations-lib.personalNixosModule {
    hostname = "laptop-tias";
    module = {
      lib,
      config,
      ...
    }: {
      imports = [
        inputs.disko.nixosModules.disko
      ];
      options.swap-size = lib.mkOption {
        type = lib.types.int;
        default = 16 * 1024; # 16 GB
        description = "swap size in MB(by default 16GB)";
      };
      config = {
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
}
