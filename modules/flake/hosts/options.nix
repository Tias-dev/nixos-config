{lib, ...}: let
  inherit (lib) types mkOption mkEnableOption;

  moduleRef = types.either types.str types.deferredModule;
  moduleList = types.listOf moduleRef;

  targets = {
    nixos = mkOption {
      type = types.nullOr (types.submodule {
        options = {
          constructor = mkOption {
            type = types.enum ["nixpkgs" "raspberry-pi-5"];
            default = "nixpkgs";
          };
          homeManager = mkOption {
            type = types.submodule {
              options.enable = mkEnableOption "home-manager embedded into this NixOS configuration";
            };
            default = {};
          };
        };
      });
      default = null;
    };
    homeManager = mkOption {
      type = types.nullOr (types.submodule {options = {};});
      default = null;
    };
    systemManager = mkOption {
      type = types.nullOr (types.submodule {options = {};});
      default = null;
    };
  };
in {
  options.flake.bundles = mkOption {
    type = types.attrsOf (types.submodule {
      options = {
        nixos = mkOption {
          type = types.listOf types.str;
          default = [];
        };
        homeManager = mkOption {
          type = types.listOf types.str;
          default = [];
        };
        systemManager = mkOption {
          type = types.listOf types.str;
          default = [];
        };
      };
    });
    default = {};
  };

  options.flake.hosts = mkOption {
    type = types.attrsOf (types.submodule ({name, ...}: {
      options = {
        hostname = mkOption {
          type = types.str;
          default = name; # flake output key by default
          description = "OS hostname (networking.hostName).";
        };
        username = mkOption {type = types.str;};
        system = mkOption {
          type = types.str;
          default = "x86_64-linux";
        };

        modules = mkOption {
          type = types.submodule {
            options = {
              bundles = mkOption {
                type = types.listOf types.str;
                default = [];
              };
              nixos = mkOption {
                type = moduleList;
                default = [];
              };
              homeManager = mkOption {
                type = moduleList;
                default = [];
              };
              type = moduleList;
              systemManager = mkOption {
                default = [];
              };
            };
          };
          default = {};
        };

        config = mkOption {
          type = types.submodule {
            options = {
              nixos = mkOption {
                type = types.deferredModule;
                default = {};
              };
              homeManager = mkOption {
                type = types.deferredModule;
                default = {};
              };
              systemManager = mkOption {
                type = types.deferredModule;
                default = {};
              };
            };
          };
          default = {};
        };

        sshKeys = mkOption {
          type = types.listOf types.str;
          default = [];
        };

        nixos = targets.nixos;
        homeManager = targets.homeManager;
        systemManager = targets.systemManager;

        deploy = mkOption {
          type = types.nullOr (types.submodule {
            options = {
              targetHost = mkOption {type = types.str;};
              sshUser = mkOption {type = types.str;};
              sshPort = mkOption {
                type = types.port;
                default = 22;
              };
              system = mkOption {
                type = types.nullOr types.str;
                default = null;
              };
              confirmTimeout = mkOption {
                type = types.nullOr types.int;
                default = null;
              };
            };
          });
          default = null;
        };
      };
    }));
    default = {};
  };
}
