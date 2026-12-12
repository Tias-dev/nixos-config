{
  config,
  lib,
  configurations-lib,
  ...
}: let
  hostname = "raspberry-pin";
  inherit
    (config.flake.lib)
    mkTailscaleService
    ;
in {
  config = lib.mkMerge [
    ((configurations-lib.mkSystems config).raspberry-pi-5
      {
        inherit hostname;
        username = "raspberrian";
      })
    (configurations-lib.personalRemoteNixosModule
      {
        inherit hostname;
        module = {config, ...}: {
          sops.secrets.raspberrian-wifi-passwords = {
            sopsFile = ../../../secrets/per-server/raspberry-pin/wifi-passwords.env;
            format = "dotenv";
            key = "";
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
              "home" = {
                connection = {
                  id = "TP-Link_2274_5G";
                  interface-name = "wlp63s0";
                  type = "wifi";
                  uuid = "6b6e91fb-8640-48b8-97a5-051b36ee55e4";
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
                  ssid = "TODO"; # TODO: replace by real value
                };
                wifi-security = {
                  auth-alg = "open";
                  key-mgmt = "wpa-psk";
                  psk = "$home";
                };
              };
            };
          };
          imports = [
            (mkTailscaleService {})
          ];
        };
      })
  ];
}
