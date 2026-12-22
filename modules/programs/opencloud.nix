{
  config.flake.modules.homeManager.opencloud-client = {pkgs, ...}: {
    home.packages = with pkgs; [opencloud-desktop];
  };
}
