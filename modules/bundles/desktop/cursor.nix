{
  config.flake.modules.homeManager.cursor = {pkgs, ...}: {
    stylix.cursor = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Ice";
      size = 24;
    };
  };
}
