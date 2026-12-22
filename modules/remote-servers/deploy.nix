{
  self,
  lib,
  inputs,
  ...
}: let
  systems = ["x86_64-linux" "aarch64-linux"];
  deploy-pkgs = lib.genAttrs systems (system: let
    pkgs = import inputs.nixpkgs {inherit system;};
  in
    import inputs.nixpkgs {
      inherit system;
      overlays = [
        inputs.deploy-rs.overlays.default
        (final: prev: {
          deploy-rs = {
            inherit (pkgs) deploy-rs;
            lib = prev.deploy-rs.lib;
          };
        })
      ];
    });
in {
  config = {
    perSystem = {system, ...}: {
      checks = deploy-pkgs.${system}.deploy-rs.lib.deployChecks self.deploy;
    };
    flake = {
      deploy = {
        nodes = {
          "tias-dev-tech" = rec {
            hostname = "tias-dev.tech";
            profiles = {
              system = {
                user = "root";
                sshUser = "tias-dev";
                sshOpts = ["-p 10100"];
                path = deploy-pkgs.x86_64-linux.deploy-rs.lib.activate.nixos self.nixosConfigurations.${hostname};
              };
            };
          };
          "repo-tias-dev-tech" = rec {
            confirmTimeout = 60;
            hostname = "repo.tias-dev.tech";
            profiles = {
              system = {
                user = "root";
                sshUser = "tias-dev";
                sshOpts = ["-p 10100"];
                path = deploy-pkgs.x86_64-linux.deploy-rs.lib.activate.nixos self.nixosConfigurations.${hostname};
              };
            };
          };
          "raspberry-pin" = rec {
            hostname = "raspberry-pin";
            profiles = {
              system = {
                user = "root";
                sshUser = "raspberrian";
                path = deploy-pkgs.aarch64-linux.deploy-rs.lib.activate.nixos self.nixosConfigurations.${hostname};
              };
            };
          };
        };
      };

      # deploy utility
      modules.homeManager.deploy = {pkgs, ...}: {
        home.packages = [pkgs.deploy-rs];
      };
    };
  };
}
