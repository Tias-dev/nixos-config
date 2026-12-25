{
  config.flake.modules.nixos.remote-servers-network = {domain, ...}: {
    networking = {
      services.resolved.enable = true;
      networking = {
        nameservers = ["8.8.8.8"];
        inherit domain;
      };
    };
  };
}
