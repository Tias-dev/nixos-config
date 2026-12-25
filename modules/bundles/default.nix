{lib, ...}: let
  inherit (lib) mkOption types;
  modulesList = types.listOf types.str;
in {
  options.bundles = mkOption {
    type = types.attrsOf (types.submodule {
      options = {
        nixos = mkOption {
          type = modulesList;
          default = [];
        };
        homeManager = mkOption {
          type = modulesList;
          default = [];
        };
        systemManager = mkOption {
          type = modulesList;
          default = [];
        };
      };
    });
    default = {};
  };
}
