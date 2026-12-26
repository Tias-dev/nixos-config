{
  self,
  inputs,
  ...
}: {
  config = {
    perSystem = {system, ...}: {
      checks = inputs.deploy-rs.lib.${system}.deployChecks self.deploy;
    };
    flake = {
      # deploy utility
      modules.homeManager.deploy = {pkgs, ...}: {
        home.packages = [pkgs.deploy-rs];
      };
    };
  };
}
