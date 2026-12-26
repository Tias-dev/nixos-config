# TODO: xwayland-satellite needed only for niri wm, not umbriel
{
  flake.modules.nixos.xwayland = {
    programs.xwayland.enable = true;
    services.xserver.enable = true;
  };

  flake.modules.homeManager.xwayland = {pkgs, ...}: {
    home.packages = with pkgs; [xwayland-satellite];
  };

  flake.modules.systemManager.xwayland = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [xwayland-satellite];
  };
}
