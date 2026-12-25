{config, ...}: let
  inherit (config.flake) ssh-keys;
in {
  config.flake.modules.nixos.remote-servers-ssh = {username, ...}: {
    services.openssh = {
      enable = true;
      ports = [10100];
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
      };
    };
    services.fail2ban.enable = true;
    users.users = {
      ${username} = {
        isNormalUser = true;
        extraGroups = ["wheel" "networkmanager" "docker"];
        openssh.authorizedKeys.keys = ssh-keys;
        initialHashedPassword = "$6$QnO.qxlgQ6te0gd2$yMVE8G83vQ7m5fv9roswV3Z7i2x5eHz3SFXjX1QItgLHqrlMvURKHe89jiKCZ.pArdZXq77LRCEyIsZ0QhC0l.";
      };
    };
  };
}
