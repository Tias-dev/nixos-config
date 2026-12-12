{configurations-lib, ...}: let
  domain = "raspberry-pin.tail5dba31.ts.net";
in {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      hostname = "raspberry-pin";
      module = {
        config,
        pkgs,
        ...
      }: {
        # 1. Open firewall ports for HTTP/HTTPS
        networking.firewall.allowedTCPPorts = [80 443];
        sops.secrets.raspberrian-opencloud-admin-creds = {
          sopsFile = ../../../secrets/per-server/raspberry-pin/opencloud-admin-creds.env;
          format = "dotenv";
          key = "";
        };
        # 2. Nextcloud Service Configuration
        services.opencloud = {
          enable = true;
          package = pkgs.opencloud;
          url = "https://0.0.0.0:9200";
          address = "0.0.0.0";
          port = 9200;
          environmentFile = config.sops.secrets.raspberrian-opencloud-admin-creds.path;
          environment = {
            PROXY_TLS = "false";
            OC_BASE_DATA_PATH = "/mnt/storage/opencloud";
          };
        };

        services.nginx = {
          enable = true;
          virtualHosts."opencloud.tias-dev.tech" = {
            enableACME = false;
            forceSSL = false; # redirected from public node over secured tunnel
            locations."/" = {
              proxyPass = "http://127.0.0.1:9200";
              proxyWebsockets = true;
              recommendedProxySettings = true;
            };
            extraConfig = ''
              client_max_body_size 10G
            '';
          };
        };
      };
    };
}
