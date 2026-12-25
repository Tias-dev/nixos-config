{
  flake.modules.homeManager.notifications = {pkgs, ...}: {
    home.packages = with pkgs; [libnotify];
  };
}
