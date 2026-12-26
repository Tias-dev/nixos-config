{
  config.flake.modules.nixos = {
    nixos = {
      system,
      hostname,
      lib,
      ...
    }: {
      # nixos
      nixpkgs.config.allowUnfree = true;
      networking = {
        hostName = lib.mkDefault hostname;
      };
      nixpkgs.hostPlatform = system;
      system.stateVersion = "25.11";

      # cross compile/substitute aarch64 packages (e.g. for the Raspberry Pi)
      boot.binfmt.emulatedSystems = ["aarch64-linux"];
      nix.settings = {
        extra-substituters = [
          "https://nixos-raspberrypi.cachix.org"
        ];
        extra-trusted-public-keys = [
          "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
      };
    };
    homeManager = {
      # home-manager
      home-manager = {
        backupFileExtension = ".bak";
      };
    };
  };
}
