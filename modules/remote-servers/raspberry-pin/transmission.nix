{configurations-lib, ...}: let
  transmission-dir = "/mnt/storage/Transmission";
in {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      hostname = "raspberry-pin";
      module = {config, ...}: {
        fileSystems = {
          # cachy os
          "/mnt/storage" = {
            device = "/dev/disk/by-label/STORAGE";
            fsType = "ext4";
            options = [
              "defaults"
              "noatime"
              "nofail"
            ];
          };
        };

        systemd.tmpfiles.rules = [
          "d ${transmission-dir} 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
          "d ${transmission-dir}/.incomplete 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
          "d ${transmission-dir}/watchdir 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
          "d ${transmission-dir}/.config 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
          "d ${transmission-dir}/.config/transmission-daemon 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
          "d ${transmission-dir}/Downloads 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        ];
        systemd.services.transmission = {
          after = ["mnt-storage.mount" "systemd-tmpfiles-setup.service"];
          requires = ["mnt-storage.mount" "systemd-tmpfiles-setup.service"];
        };
        services.transmission = {
          enable = true;
          home = transmission-dir;
          settings = {
            download-dir = "${config.services.transmission.home}/Downloads";
          };
        };
      };
    };
}
