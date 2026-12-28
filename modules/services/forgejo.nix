{
  config.flake.modules.nixos.services-forgejo = {
    lib,
    pkgs,
    config,
    ...
  }: let
    cfg = config.services.forgejo;
    my-cfg = config.my.forgejo;
    srv = cfg.settings.server;
  in {
    options.my.forgejo = let
      inherit (lib) mkOption mkEnableOption types;
    in {
      domain =
        # TODO: convert to subdomain + config.networking.domain
        mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "Full domain to set forgejo under";
        };
      registration.enable = mkEnableOption "Open registration";
      defaultRunner = {
        enable = mkEnableOption "Default runner for CI";
        extraPackages = mkOption {
          type = types.listOf types.package;
          default = [];
        };
        token-path = mkOption {
          type = types.str;
          description = "path to forgejo token used to connect to forgejo instance";
        };
        connection-url = mkOption {
          type = types.str;
          description = "url of forgejo instance to connect to";
          default = "https://${my-cfg.domain}";
        };
      };
      mailer = {
        enable = lib.mkEnableOption "Mailer for sending emails";
        email = mkOption {
          type = types.str;
          default = "root@localhost";
        };
        smtp-password-path = mkOption {
          type = types.str;
        };
      };
      admin = {
        enable = mkEnableOption "Admin user";
        login = mkOption {
          type = types.str;
          default = "Tias";
        };
        password-file-path = mkOption {
          type = types.str;
        };
      };
    };
    config = {
      assertions = [
        {
          assertion = config.services.openssh.enable;
          message = "For forgejo needed ssh connection";
        }
        {
          assertion = config.services.openssh.ports != [];
          message = "For forgejo ssh should open at least one port";
        }
      ];
      nginx-vhosts = [cfg.settings.server.DOMAIN];
      services.nginx = {
        virtualHosts.${cfg.settings.server.DOMAIN} = {
          forceSSL = true;
          enableACME = true;
          extraConfig = ''
            client_max_body_size 512M;
            proxy_connect_timeout 600;
            proxy_send_timeout    600;
            proxy_read_timeout    600;
            send_timeout          600;
          '';
          locations."/" = {
            proxyPass = "http://localhost:${toString srv.HTTP_PORT}";
            recommendedProxySettings = true;
          };
        };
      };
      systemd.services.forgejo.preStart = lib.mkIf my-cfg.admin.enable (let
        adminCmd = "${lib.getExe cfg.package} admin user";
        user = "Tias"; # Note, Forgejo doesn't allow creation of an account named "admin"
      in ''
        ${adminCmd} create \
        --admin ${lib.optionalString my-cfg.mailer.enable "--email  ${my-cfg.mailer.email}"} \
        --username ${user} \
        --password "$(cat ${config.my.forgejo.admin.password-file-path})" || true
      '');
      environment.systemPackages = [cfg.package];
      services.forgejo = {
        enable = true;
        database.type = "postgres";
        # Enable support for Git Large File Storage
        lfs.enable = true;
        settings = {
          server = {
            DOMAIN = config.my.forgejo.domain;
            # You need to specify this to remove the port from URLs in the web UI.
            ROOT_URL = "https://${srv.DOMAIN}/";
            HTTP_PORT = 3000;
            SSH_PORT = lib.lists.head config.services.openssh.ports;
            WRITE_TIMEOUT = 600;
            HTTP_GIT_TIMEOUT = 600;
          };

          git = {
            TIMEOUT_DEFAULT = 600;
            TIMEOUT_RECIEVE = 600;
          };
          # You can temporarily allow registration to create an admin user.
          service.DISABLE_REGISTRATION = !config.my.forgejo.registration.enable;
          # Add support for actions, based on act: https://github.com/nektos/act
          actions = {
            ENABLED = true;
            DEFAULT_ACTIONS_URL = "github";
          };
          mailer = lib.mkIf my-cfg.mailer.enable {
            ENABLED = true;
            NAME = "Forgejo (tias-dev)";
            SMTP_ADDR = "smtp.gmail.com";
            FROM = "noreply@${srv.DOMAIN}";
            USER = "${config.my.forgejo.mailer.email}";
          };
        };
        secrets = lib.mkIf my-cfg.mailer.enable {
          mailer.PASSWD = my-cfg.mailer.smtp-password-path;
        };
      };
      systemd.services.forgejo-runner-default = lib.mkIf my-cfg.defaultRunner.enable {
        after = ["forgejo.service"];
        wants = ["forgejo.service"];
        serviceConfig = {
          LoadCredential = [
            "runner-token:${my-cfg.defaultRunner.token-path}"
          ];
        };
      };
      services.forgejo-runner = lib.mkIf my-cfg.defaultRunner.enable (let
        instance-name = "default";
      in {
        instances.${instance-name} = {
          enable = true;
          settings = {
            runner.labels = [
              "ubuntu-latest:docker://node:18-bullseye"
              "native:host"
            ];
            server.connections.default = {
              url = my-cfg.defaultRunner.connection-url;
              uuid = "4d255629-6208-4a02-a637-25aa7ae34924";
              token_url = "file:/run/credentials/forgejo-runner-${instance-name}.service/runner-token";
            };
            container = {
              valid_volumes = [
                "/nix/store"
              ];
            };
          };
          hostPackages = with pkgs;
            [
              busybox
              curl
              nix
              gcc
              gnumake
              git
              git-lfs
              nodejs
              bash
              gawk
              jq
            ]
            ++ my-cfg.defaultRunner.extraPackages;
        };
      });
    };
  };

  config.flake.modules.homeManager.forgejo-client = {pkgs, ...}: {
    home.packages = with pkgs; [forgejo-cli];
    sops.secrets.admin-fj-token = {
      sopsFile = ../../secrets/forgejo/secrets.yaml;
      format = "yaml";
      key = "admin-fj-token";
    };
  };
}
