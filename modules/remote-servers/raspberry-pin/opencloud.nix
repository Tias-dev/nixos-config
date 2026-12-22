{configurations-lib, ...}: let
  domain = "opencloud.tias-dev.tech";
  certDir = "/var/lib/certs/${domain}";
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
        networking.firewall.allowedTCPPorts = [80 443];
        networking.hosts = {
          "127.0.0.1" = [domain];
          "::1" = [domain];
        };

        systemd.tmpfiles.rules = [
          "d /var/lib/certs 0750 nginx nginx -"
          "d ${certDir} 0750 nginx nginx -"
        ];
        sops.secrets = {
          raspberrian-opencloud-admin-creds = {
            sopsFile = ../../../secrets/per-server/raspberry-pin/opencloud-admin-creds.env;
            format = "dotenv";
            key = "";
          };
        };
        services.opencloud = {
          enable = true;
          package = pkgs.opencloud;
          url = "https://${domain}";
          stateDir = "/mnt/storage/opencloud";
          address = "0.0.0.0"; # all ifaces to be accessible over tailnet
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
          virtualHosts = {
            "${domain}" = {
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
        };
      };
    };
}
