{
  config.flake.modules.nixos.remote-servers-misc-to-remove = {
    # for home-manager. TODO: optimize servers to use admin tools without home-manager
    programs.dconf.enable = true;
  };
}
