{
  config.flake.modules.nixos.accounts-daemon = {
    services.accounts-daemon.enable = true;
  };

  config.flake.modules.homeManager.account-logo = {
    home.file.".face".source = ../../../docs/account-image.png;
  };
}
