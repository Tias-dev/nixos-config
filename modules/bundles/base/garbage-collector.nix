{
  config.flake.modules.nixos.garbage-collector = {
    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };
}
