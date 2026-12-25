{
  flake.modules.nixos.libinput = {username, ...}: {
    services.libinput.enable = true;
    users.users.${username}.extraGroups = ["input"];
  };

  flake.modules.homeManager.libinput = {pkgs, ...}: {
    home.packages = [pkgs.libinput];
  };
}
