{configurations-lib, ...}: let
  domain = "opencloud.tias-dev.tech";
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
        # add cosmic wm
        networking.firewall.allowedTCPPorts = [80 443];
        services.desktopManager.cosmic.enable = true;
        services.displayManager.cosmic-greeter.enable = true;
        sops.secrets = {
          raspberrian-opencloud-admin-creds = {
            sopsFile = ../../../secrets/per-server/raspberry-pin/opencloud-admin-creds.env;
            format = "dotenv";
            key = "";
          };
          regru-creds = {
            sopsFile = ../../../secrets/per-server/raspberry-pin/regru-creds.env;
            format = "dotenv";
            key = "";
          };
        };
        services.opencloud = {
          enable = true;
          package = pkgs.opencloud;
          url = "https://raspberry-pin.tail5dba31.ts.net";
          stateDir = "/mnt/storage/opencloud";
          address = "127.0.0.1";
          port = 9200;
          environmentFile = config.sops.secrets.raspberrian-opencloud-admin-creds.path;
          environment = {
            PROXY_TLS = "false";
          };
        };

        security.acme = {
          acceptTerms = true;
          defaults.email = "www.tias.dev@gmail.com";
          certs.${domain} = {
            dnsProvider = "reg.ru";
            environmentFile = config.sops.secrets.regru-creds.path;
            group = "nginx";
          };
        };
        services.nginx = {
          enable = true;
          recommendedProxySettings = true;
          recommendedTlsSettings = true;
          virtualHosts = {
            "${domain}" = {
              forceSSL = true;
              useACMEHost = domain;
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
            "raspberry-pin.tail5dba31.ts.net" = {
              forceSSL = true;
              sslCertificate = "/var/lib/nginx/certs/raspberry-pin.tail5dba31.ts.net.crt";
              sslCertificateKey = "/var/lib/nginx/certs/raspberry-pin.tail5dba31.ts.net.key";
              locations."/" = {
                proxyPass = "http://127.0.0.1:9200";
                proxyWebsockets = true;
                extraConfig = ''
                  client_max_body_size 10G;
                '';
              };
            };
          };
        };
      };
    };
}
