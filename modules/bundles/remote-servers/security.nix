{
  config.flake.modules.nixos.remote-servers-security = {username, ...}: {
    security.sudo.wheelNeedsPassword = false;
    nix.settings.trusted-users = ["root" "${username}"];
  };
}
