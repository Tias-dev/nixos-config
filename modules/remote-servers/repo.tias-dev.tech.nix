{
  config,
  inputs,
  ...
}: let
  inherit
    (config.flake.lib)
    mkMonitoringModule
    mkStaticNetworkAddressModule
    mkTailscaleService
    mkXrayService
    ;

  hostname = "repo-tias-dev-tech";
  domain = "repo.tias-dev.tech";
  email = "www.tias.dev@gmail.ru";
  redirect-domain = "opencloud.tias-dev.tech";
  redirect-ip = "100.102.47.79";
in {
  flake.hosts."repo.tias-dev.tech" = {
    inherit hostname;
    username = "tias-dev";

    modules = {
      bundles = ["base" "remote-servers"];
      nixos = [
        "nginx"
        "docker"
        "services-forgejo"
      ];
    };

    # No embedded home-manager: this is a minimal remote server.
    nixos = {};

    deploy = {
      targetHost = "repo.tias-dev.tech";
      sshUser = "tias-dev";
      sshPort = 10100;
      confirmTimeout = 60;
    };

    config.nixos = {
      config,
      pkgs,
      system,
      ...
    }: {
      networking.domain = domain;
      disko.devices.disk.disk1.device = "/dev/sda";

      sops.secrets = {
        base-xray-config = {
          sopsFile = ../../secrets/xray/per-server/repo.tias-dev.tech/peer.yaml;
          key = "";
          format = "yaml";
          restartUnits = ["xray.service" "xray-config-gen.service"];
        };
        clients-config = {
          sopsFile = ../../secrets/xray/per-server/repo.tias-dev.tech/clients.yaml;
          key = "";
          format = "yaml";
          restartUnits = ["xray.service" "xray-config-gen.service"];
        };
        next-peer-config = {
          sopsFile = ../../secrets/xray/per-server/repo.tias-dev.tech/next-peer.yaml;
          key = "";
          format = "yaml";
          restartUnits = ["xray.service" "xray-config-gen.service"];
        };
      };
      sops.secrets = {
        forgejo-admin-password = {
          sopsFile = ../../secrets/forgejo/secrets.yaml;
          format = "yaml";
          key = "admin-password";
          owner = "forgejo";
        };
        forgejo-runner-token = {
          sopsFile = ../../secrets/forgejo/secrets.yaml;
          format = "yaml";
          key = "runner-token";
          owner = "forgejo";
        };
      };

      my.forgejo = {
        domain = "repo.tias-dev.tech";
        registration.enable = false;
        admin = {
          enable = true;
          login = "Tias";
          password-file-path = config.sops.secrets.forgejo-admin-password.path;
        };
        defaultRunner = {
          enable = true;
          extraPackages = with inputs.tias-nixpkgs.packages.${system}; [
            ost-toolkit
            VTM
            YAD-Studio
          ];
          token-path = config.sops.secrets.forgejo-runner-token.path;
          connection-url = "https://git.tias-dev.tech";
        };
      };

      imports = [
        (mkStaticNetworkAddressModule {
          address = "130.49.172.25";
          gateway = "130.49.172.1";
          interface = "enp1s0";
        })
        (mkMonitoringModule {
          domain = "monitoring.repo.tias-dev.tech";
          adminEmail = email;
        })
        (mkTailscaleService {})

        (mkXrayService {
          inherit domain;
          mode = "peer";
          baseConfig = config.sops.secrets.base-xray-config.path;
          clientsConfig = config.sops.secrets.clients-config.path;
          nextPeerConfig = config.sops.secrets.next-peer-config.path;
        })
      ];

      security.acme.acceptTerms = true;
      security.acme.defaults.email = email;
      networking.firewall.allowedTCPPorts = [80 443];

      # Sync renewed certificate to Raspberry Pi over Tailscale and reload RPi Nginx
      security.acme.certs.${domain}.postRun = ''
        ${pkgs.openssh}/bin/scp -o StrictHostKeyChecking=accept-new \
          fullchain.pem key.pem root@100.102.47.79:/var/lib/certs/opencloud.tias-dev.tech/
        ${pkgs.openssh}/bin/ssh -o StrictHostKeyChecking=accept-new \
          root@100.102.47.79 "chown root:nginx /var/lib/certs/opencloud.tias-dev.tech/* && chmod 0640 /var/lib/certs/opencloud.tias-dev.tech/key.pem" # && systemctl reload nginx
      '';

      # opencloud redirect hosted on this server, proxied to the Raspberry Pi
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
