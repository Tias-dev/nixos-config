{
  flake.hosts.generic = {
    username = "default";
    modules = {
      bundles = ["base" "remote-servers"];
    };
    nixos = {};
    config = {
      nixos = {
        networking.domain = "generic";
      };
    };
  };
}
