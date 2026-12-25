{
  config.flake.modules.nixos.remote-servers-network = {
    services.resolved.enable = true;
    networking = {
      nameservers = ["8.8.8.8"];
    };
  };
}
