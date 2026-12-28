{
  inputs,
  config,
  ...
}: let
  inherit
    (config.flake.lib)
    mkGrafanaNtfyForwarder
    mkMatrixServer
    mkMonitoringModule
    mkPostgRESTModule
    mkStaticNetworkAddressModule
    mkTailscaleService
    mkWebDavService
    ;

  hostname = "tias-dev-tech";
  domain = "tias-dev.tech";
  email = "www.tias.dev@gmail.com";
in {
  flake.hosts."tias-dev.tech" = {
    inherit hostname;
    username = "tias-dev";

    modules = {
      bundles = ["base" "remote-servers" "admin-tools"];
      nixos = [
        "sops"
        "docker"
        "nginx"
        "postgresql"
        "services-radicale"
        "services-ntfy-sh"
        "services-forgejo"
      ];
    };

    nixos = {
      homeManager = true;
    };

    deploy = {
      targetHost = "tias-dev.tech";
      sshUser = "tias-dev";
      sshPort = 10100;
    };

    config = {
      homeManager = {system, ...}: {
        # light neovim without any lsp/formatter/treesitter binaries
        neovim-package = inputs.tias-nixvim.lib.neovimWithChangedOptions system {
          langChanger.enable = false;
        };
      };

      nixos = {
        config,
        system,
        ...
      }: {
        networking.domain = domain;
        disko.devices.disk.disk1.device = "/dev/sda";

        sops.secrets.ntfy-spec = {
          sopsFile = ../../secrets/per-server/tias-dev.tech/ntfy-spec.json;
          format = "json";
          key = "";
          restartUnits = ["ntfy-sh.service"];
        };
        sops.secrets.radicale-users-htpass = {
          sopsFile = ../../secrets/radicale/users.htpass;
          owner = config.services.radicale.user;
          key = "data";
        };

        sops.secrets = {
          forgejo-admin-password = {
            sopsFile = ../../secrets/forgejo/secrets.yaml;
            format = "yaml";
            key = "admin-password";
            owner = "forgejo";
          };
          forgejo-mail-password = {
            sopsFile = ../../secrets/forgejo/secrets.yaml;
            format = "yaml";
            key = "mail-password";
            owner = "forgejo";
          };
          forgejo-runner-token = {
            sopsFile = ../../secrets/forgejo/secrets.yaml;
            format = "yaml";
            key = "runner-token";
            owner = "forgejo";
          };
        };

        my.radicale.users-htpass-path = config.sops.secrets.radicale-users-htpass.path;
        my.ntfy-sh = {
          unifiedPush.enable = true;
          ntfy-spec-path = config.sops.secrets.ntfy-spec.path;
        };

        my.forgejo = {
          domain = "git.tias-dev.tech";
          registration.enable = false;
          defaultRunner = {
            enable = true;
            extraPackages = with inputs.tias-nixpkgs.packages.${system}; [
              ost-toolkit
              VTM
              YAD-Studio
            ];
            token-path = config.sops.secrets.forgejo-runner-token.path;
          };
          mailer = {
            enable = true;
            email = email;
            smtp-password-path = config.sops.secrets.forgejo-mail-password.path;
          };
          admin = {
            enable = true;
            login = "Tias";
            password-file-path = config.sops.secrets.forgejo-admin-password.path;
          };
        };

        imports = [
          (mkStaticNetworkAddressModule {
            address = "178.208.81.239";
            gateway = "178.208.81.2";
            interface = "enp1s0";
          })
          (mkMatrixServer {
            subdomain = "matrix";
          })
          (mkMonitoringModule {
            domain = "monitoring.tias-dev.tech";
            adminEmail = email;
          })
          (mkGrafanaNtfyForwarder {
            ntfyFqdn = "ntfy.${config.networking.domain}";
            ntfyTopic = "notify-grafana";
          })
          (mkPostgRESTModule {
            port = 3007;
            extraSqlInitScriptPath = ./tias-dev.tech-init.sql;
          })
          (mkWebDavService {})
          (mkTailscaleService {})
          {
            services.postgresql.enableTCPIP = true; # for connect over tailscale
            services.postgresql.authentication = "host postgres authenticator 100.123.204.121/32 password";
          }
        ];

        security.acme.acceptTerms = true;
        security.acme.defaults.email = email;
        networking.firewall.allowedTCPPorts = [80 443];
      };
    };
  };
}
