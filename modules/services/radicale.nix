{
  config.flake.modules.nixos.services-radicale = {
    config,
    lib,
    ...
  }: {
    options.my = {
      radicale = {
        port = lib.mkOption {
          type = lib.types.port;
          default = 5232;
        };
        subdomain = lib.mkOption {
          type = lib.types.str;
          default = "calendar";
        };
        users-htpass-path = lib.mkOption {
          type = lib.types.str;
          description = "path to file with users data(htpasswd format)";
        };
      };
    };
    config = let
      cfg = config.my.radicale;
    in {
      assertions = [
        {
          assertion = config.services.nginx.enable;
          message = "Expected to run radicale under nginx, but nginx is not enabled!";
        }
        {
          assertion = config.networking.domain != null;
          message = "Expected config.networking.domain to be set";
        }
      ];

      services.radicale = {
        enable = true;
        settings = {
          server = {
            hosts = ["127.0.0.1:${toString cfg.port}" "[::1]:${toString cfg.port}"];
          };
          auth = {
            type = "htpasswd";
            htpasswd_filename = cfg.users-htpass-path;
            htpasswd_encryption = "bcrypt";
          };
          storage = {
            filesystem_folder = "/var/lib/radicale/collections";
          };
        };
        rights = {
          root = {
            user = ".+";
            collection = "";
            permissions = "R";
          };
          principal = {
            user = ".+";
            collection = "{user}";
            permissions = "RW";
          };
          calendars = {
            user = ".+";
            collection = "{user}/[^/]+";
            permissions = "rw";
          };
        };
      };

      nginx-vhosts = ["${cfg.subdomain}.${config.networking.domain}"];
      services.nginx.virtualHosts = {
        "${cfg.subdomain}.${config.networking.domain}" = {
          forceSSL = true;
          enableACME = true;
          locations."/" = {
            proxyPass = "http://localhost:${toString cfg.port}";
          };
        };
      };
    };
  };
}
