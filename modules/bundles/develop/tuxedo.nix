{inputs, ...}: {
  config.flake.modules.homeManager.tuxedo = {system, ...}: {
    home.packages = [inputs.nixpkgs-unstable.legacyPackages.${system}.tuxedo];
  };
}
