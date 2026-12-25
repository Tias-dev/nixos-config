{
  flake.modules.homeManager.files = {pkgs, ...}: {
    home.packages = with pkgs; [
      kdePackages.dolphin
    ];
  };
}
