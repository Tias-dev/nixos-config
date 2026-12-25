# HowTo !Imperatively! gen keys file(do on target machine on ${username} user):
# mkdir -p ~/.config/sops/age
# nix shell nixpkgs#age --command age-keygen -o ~/.config/sops/age/keys.txt
{inputs, ...}: let
  common-sops-opts = username: home-path: {
    sops = {
      # !Imperatively! place your age keys files on host :)
      age.keyFile = "${home-path}/${username}/.config/sops/age/keys.txt";
    };
  };
  cross-compile-sops-arm = inputs.sops-nix.packages.aarch64-linux.sops-install-secrets.override {
    buildGoModule = inputs.nixpkgs.legacyPackages.x86_64-linux.pkgsCross.aarch64-multiplatform.buildGoModule;
  };
in {
  config.flake.modules = {
    nixos.sops = {
      username,
      pkgs,
      lib,
      config,
      ...
    }: {
      options = {
        sops-home-path = lib.mkOption {
          type = lib.types.str;
          default = "/home";
        };
        sops-cross-compile-arm = lib.mkEnableOption "Change sops.package to arm64 cross compile fast";
      };
      imports = [
        inputs.sops-nix.nixosModules.default
        (common-sops-opts username config.sops-home-path)
      ];
      config = {
        environment.systemPackages = with pkgs; [sops];
        sops.package = lib.mkIf config.sops-cross-compile-arm cross-compile-sops-arm;
      };
    };

    homeManager.sops = {
      config,
      username,
      pkgs,
      lib,
      home-manager-standalone,
      ...
    }: {
      options = {
        sops-home-path = lib.mkOption {
          type = lib.types.str;
          default = "/home";
        };
      };
      imports = [
        inputs.sops-nix.homeManagerModules.default
        (common-sops-opts username config.sops-home-path)
      ];
      config = {
        home.packages = lib.mkIf home-manager-standalone (with pkgs; [sops]);
      };
    };
  };
}
