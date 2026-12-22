{configurations-lib, ...}: let
  redirect-domain = "opencloud.tias-dev.tech";
  redirect-ip = "100.102.47.79";
  hostname = "repo-tias-dev-tech";
  domain = "repo.tias-dev.tech";
in {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      inherit hostname domain;
      module = {
        nginx-vhosts = [redirect-domain];
        services.nginx.virtualHosts.${redirect-domain} = {
          enableACME = true;
          forceSSL = true;

          locations."/" = {
            proxyPass = "http://${redirect-ip}:9200";
            proxyWebsockets = true;
            recommendedProxySettings = false;
            extraConfig = ''
              # Critical for OpenCloud large file uploads
              client_max_body_size 0;
              proxy_request_buffering off;
              proxy_buffering off;

              # Forward original client details
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
              proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;

              proxy_set_header X-Forwarded-Proto https; # force https header
            '';
          };
        };
      };
    };
}
