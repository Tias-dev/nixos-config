{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.lib) mkTailscaleService;

  opencloud-domain = "opencloud.tias-dev.tech";
  certDir = "/var/lib/certs/${opencloud-domain}";
  transmission-dir = "/mnt/storage/Transmission";
in {
  flake.hosts.raspberry-pin = {
    username = "raspberrian";
    system = "aarch64-linux";

    modules = {
      # No `base`: the raspberry-pi-5 baseline supplies its own system defaults.
      nixos = ["rpi5" "sops"];
    };

    nixos = {
      constructor = "raspberry-pi-5";
    };

    deploy = {
      targetHost = "raspberry-pin";
      sshUser = "raspberrian";
      system = "aarch64-linux";
    };

    config.nixos = {
      config,
      pkgs,
      ...
    }: {
      imports = [
        (mkTailscaleService {})
        inputs.nixos-raspberrypi.nixosModules.raspberry-pi-5.display-vc4
      ];

      # nginx ships tailscale certificates
      services.tailscale.extraUpFlags = ["--ssh"];

      sops.secrets = {
        raspberrian-wifi-passwords = {
          sopsFile = ../../secrets/per-server/raspberry-pin/wifi-passwords.env;
          format = "dotenv";
          key = "";
        };
        raspberrian-opencloud-admin-creds = {
          sopsFile = ../../secrets/per-server/raspberry-pin/opencloud-admin-creds.env;
          format = "dotenv";
          key = "";
        };
      };

      networking.networkmanager.ensureProfiles = {
        environmentFiles = [config.sops.secrets.raspberrian-wifi-passwords.path];
        profiles = {
          "Redmi Note 10 Pro" = {
            connection = {
              id = "Redmi Note 10 Pro";
              interface-name = "wlp63s0";
              type = "wifi";
              uuid = "09c3fc96-4690-49e5-b023-2cc69dac51df";
            };
            ipv4 = {
              method = "auto";
            };
            ipv6 = {
              addr-gen-mode = "default";
              method = "auto";
            };
            proxy = {};
            wifi = {
              mode = "infrastructure";
              ssid = "Redmi Note 10 Pro";
            };
            wifi-security = {
              auth-alg = "open";
              key-mgmt = "wpa-psk";
              psk = "$phone";
            };
          };
          TP-Link_2274_5G = {
            connection = {
              id = "TP-Link_2274_5G";
              interface-name = "wlp63s0";
              type = "wifi";
              uuid = "db69ded4-cf95-4c09-b000-a3b74ce2997f";
            };
            ipv4 = {
              method = "auto";
            };
            ipv6 = {
              addr-gen-mode = "default";
              method = "auto";
            };
            proxy = {};
            wifi = {
              mode = "infrastructure";
              ssid = "TP-Link_2274_5G";
            };
            wifi-security = {
              auth-alg = "open";
              key-mgmt = "wpa-psk";
              psk = "$home";
            };
          };
        };
      };

      # in the tailnet this node will be an additional DNS server
      services.dnsmasq = {
        enable = true;
        settings = {
          interface = "tailscale0";
          bind-interfaces = true;
          no-hosts = true;
          address = "/${opencloud-domain}/100.102.47.79";
        };
      };

      networking.firewall.allowedTCPPorts = [80 443];
      networking.hosts = {
        "127.0.0.1" = [opencloud-domain];
        "::1" = [opencloud-domain];
      };

      systemd.tmpfiles.rules = [
        "d /var/lib/certs 0750 nginx nginx -"
        "d ${certDir} 0750 nginx nginx -"
        "d ${transmission-dir} 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        "d ${transmission-dir}/.incomplete 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        "d ${transmission-dir}/watchdir 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        "d ${transmission-dir}/.config 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        "d ${transmission-dir}/.config/transmission-daemon 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
        "d ${transmission-dir}/Downloads 0755 ${config.services.transmission.user} ${config.services.transmission.user} -"
      ];

      services.opencloud = {
        enable = true;
        package = pkgs.opencloud;
        url = "https://${opencloud-domain}";
        stateDir = "/mnt/storage/opencloud";
        address = "0.0.0.0"; # all interfaces, accessible over tailnet
        port = 9200;
        environmentFile = config.sops.secrets.raspberrian-opencloud-admin-creds.path;
        environment = {
          PROXY_TLS = "false";
        };
      };

      services.nginx = {
        enable = true;
        recommendedProxySettings = true;
        recommendedTlsSettings = true;
        virtualHosts.${opencloud-domain} = {
          forceSSL = true;
          sslCertificate = "${certDir}/fullchain.pem";
          sslCertificateKey = "${certDir}/key.pem";
          locations."/" = {
            proxyPass = "http://127.0.0.1:9200";
            proxyWebsockets = true;
            recommendedProxySettings = true;
          };
          extraConfig = ''
            # Allow large files (0 disables the size check completely)
            client_max_body_size 0;

            # Stream the upload directly to OpenCloud instead of buffering to Nginx's disk
            proxy_request_buffering off;
            proxy_buffering off;

            # Prevent timeouts during long transfers
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;

            # Required for TUS resumable uploads and WebDAV headers
            proxy_http_version 1.1;
          '';
        };
      };

      fileSystems."/mnt/storage" = {
        device = "/dev/disk/by-label/STORAGE";
        fsType = "ext4";
        options = [
          "defaults"
          "noatime"
          "nofail"
        ];
      };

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
