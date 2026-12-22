{
  config,
  lib,
  configurations-lib,
  ...
}: let
  hostname = "repo-tias-dev-tech";
  domain = "repo.tias-dev.tech";
  email = "www.tias.dev@gmail.ru";
  inherit
    (config.flake.lib)
    mkStaticNetworkAddressModule
    mkForgejoModule
    mkMonitoringModule
    mkJellyfinService
    mkTailscaleService
    mkXrayService
    ;

  nixosModules = [
    "user"
    "sops"
    "nginx"
  ];
in {
  config = lib.mkMerge [
    ((configurations-lib.mkSystems config).remoteLinux
      {
        inherit hostname domain;
        username = "tias-dev";
        modules = nixosModules;
        defaultAdminTools = false;
      })
    (configurations-lib.personalRemoteNixosModule
      {
        inherit hostname domain;
        module = {
          disko.devices.disk.disk1.device = "/dev/sda";
          imports = [
            (mkStaticNetworkAddressModule {
              address = "130.49.172.25";
              gateway = "130.49.172.1";
              interface = "enp1s0";
            })
            (mkForgejoModule {
              domain = "repo.tias-dev.tech";
              disableRegistration = true;
              addDefaultRunner = false;
              opensshPort = 10100;
            })
            (mkMonitoringModule {
              domain = "monitoring.repo.tias-dev.tech";
              adminEmail = email;
            })
            (mkTailscaleService {})
            (mkJellyfinService {
              domain = "jellyfin.tias-dev.tech";
            })
          ];
          security.acme.acceptTerms = true;
          security.acme.defaults.email = email;
          networking.firewall.allowedTCPPorts = [80 443];
        };
      })
    (configurations-lib.personalRemoteNixosModule
      {
        inherit hostname domain;
        module = {config, pkgs, ...}: {
          # setup xray secrets and service
          sops.secrets = {
            base-xray-config = {
              sopsFile = ../../../secrets/xray/per-server/repo.tias-dev.tech/peer.yaml;
              key = "";
              format = "yaml";
              restartUnits = ["xray.service" "xray-config-gen.service"];
            };
            clients-config = {
              sopsFile = ../../../secrets/xray/per-server/repo.tias-dev.tech/clients.yaml;
              key = "";
              format = "yaml";
              restartUnits = ["xray.service" "xray-config-gen.service"];
            };
            next-peer-config = {
              sopsFile = ../../../secrets/xray/per-server/repo.tias-dev.tech/next-peer.yaml;
              key = "";
              format = "yaml";
              restartUnits = ["xray.service" "xray-config-gen.service"];
            };
          };

          # Sync renewed certificate to Raspberry Pi over Tailscale and reload RPi Nginx
          security.acme.certs.${domain}.postRun = ''
            ${pkgs.openssh}/bin/scp -o StrictHostKeyChecking=accept-new \
              fullchain.pem key.pem root@100.102.47.79:/var/lib/certs/opencloud.tias-dev.tech/
            ${pkgs.openssh}/bin/ssh -o StrictHostKeyChecking=accept-new \
              root@100.102.47.79 "chown root:nginx /var/lib/certs/opencloud.tias-dev.tech/* && chmod 0640 /var/lib/certs/opencloud.tias-dev.tech/key.pem" # && systemctl reload nginx"
          '';

          imports = [
            (mkXrayService {
              inherit domain;
              mode = "peer";
              baseConfig = config.sops.secrets.base-xray-config.path;
              clientsConfig = config.sops.secrets.clients-config.path;
              nextPeerConfig = config.sops.secrets.next-peer-config.path;
            })
          ];
        };
      })
  ];
}
