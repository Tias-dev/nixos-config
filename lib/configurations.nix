{inputs}: let
  lib = inputs.nixpkgs.lib;
  mkConfiguration = {
    creationFunction,
    modules ? [],
    ...
  } @ args: let
    extraArgs = removeAttrs args ["creationFunction" "modules"];
  in
    creationFunction ({inherit modules;} // extraArgs);

  collectTypedModules = {
    config,
    type,
    addSelfModule ? true,
    modules ? [],
  }:
    (map (module: config.flake.modules.${type}.${module} or {}) modules)
    ++ (
      if addSelfModule
      then [(config.flake.modules.${type}.${type} or {})]
      else []
    );

  # plain NixOS + home-manager setup
  mkNixos = {
    flakeConfig,
    hostname,
    username,
    system ? "x86_64-linux",
    class ? "nixos",
    addHomeManager ? true,
    addSelfHomeManagerModule ? true,
    modules ? [],
    ...
  } @ args: let
    extraArgs =
      {
        inherit hostname username system;
        home-manager-enabled = addHomeManager;
        home-manager-standalone = false;
      }
      // args;
  in
    mkConfiguration
    {
      creationFunction =
        inputs.nixpkgs.lib.nixosSystem;
      modules =
        [
          # args
          {config._module.args = extraArgs;}
          # nixos modules
          ({lib, ...}: {
            imports = collectTypedModules {
              config = flakeConfig;
              type = class;
              addSelfModule = true;
              modules = lib.lists.uniqueStrings modules;
            };
          })
        ]
        # home-manager
        ++ (
          if addHomeManager
          then [
            inputs.home-manager.nixosModules.home-manager
            ({username, ...}: {
              home-manager.users.${username}.imports =
                [
                  {config._module.args = extraArgs;}
                ]
                ++ (
                  collectTypedModules {
                    config = flakeConfig;
                    type = "homeManager";
                    addSelfModule = addSelfHomeManagerModule;
                    modules = lib.lists.uniqueStrings modules;
                  }
                );
            })
          ]
          else []
        );
    };
  mkRpi5 = {
    flakeConfig,
    hostname,
    username,
    modules ? [],
    ...
  }:
    mkConfiguration {
      creationFunction =
        inputs.nixos-raspberrypi.lib.nixosSystem;
      modules = [
        {
          config._module.args = {
            inherit hostname username;
          };
        }
        ({lib, ...}: {
          imports = collectTypedModules {
            config = flakeConfig;
            type = "nixos";
            addSelfModule = false;
            modules = lib.lists.uniqueStrings modules;
          };
        })
      ];
    };
  # home-manager only
  mkHomeManager = {
    flakeConfig,
    hostname,
    username,
    system ? "x86_64-linux",
    modules ? [],
  }:
    mkConfiguration {
      creationFunction = inputs.home-manager.lib.homeManagerConfiguration;
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      modules = [
        {
          config._module.args = {
            inherit system hostname username;
            home-manager-standalone = true;
          };
        }
        {
          imports = collectTypedModules {
            config = flakeConfig;
            type = "homeManager";
            addSelfModule = true;
            inherit modules;
          };
        }
      ];
    };

  # Manage system for not NixOS distro
  mkSystemManager = {
    flakeConfig,
    hostname,
    username,
    system ? "x86_64-linux",
    modules ? [],
  }:
    mkConfiguration {
      creationFunction = inputs.system-manager.lib.makeSystemConfig;
      modules = [
        {config._module.args = {inherit system hostname username;};}
        {
          imports = collectTypedModules {
            config = flakeConfig;
            type = "systemManager";
            addSelfModule = true;
            inherit modules;
          };
        }
      ];
    };
  getPersonalModuleName = hostname: "hosts/${hostname}";
  personalModule = {
    type,
    hostname,
    module,
  }: {
    flake.modules.${type}.${getPersonalModuleName hostname} = module;
  };
in rec {
  personalNixosModule = {
    hostname,
    module,
  }:
    personalModule {
      type = "nixos";
      inherit module hostname;
    };

  personalRemoteNixosModule = {
    hostname,
    domain ? null,
    module,
  }: let
    server-name =
      if domain != null
      then domain
      else hostname;
  in
    personalModule {
      type = "nixos";
      hostname = server-name;
      inherit module;
    };

  personalHomeManagerModule = {
    hostname,
    module,
  }:
    personalModule {
      type = "homeManager";
      inherit module hostname;
    };
  personalSystemManagerModule = {
    hostname,
    module,
  }:
    personalModule {
      type = "systemManager";
      inherit module hostname;
    };

  mkSystems = flakeConfig: {
    linux = {
      hostname,
      username,
      modules ? [],
    }: let
      personaModuleName = getPersonalModuleName hostname;
      totalModules = modules ++ [personaModuleName];
    in {
      flake.nixosConfigurations.${hostname} = mkNixos {
        inherit username hostname flakeConfig;
        system = "x86_64-linux";
        modules = totalModules;
      };
    };
    raspberry-pi-5 = {
      hostname,
      username,
      modules ? [],
    }: let
      personaModuleName = getPersonalModuleName hostname;
      totalModules = modules ++ [personaModuleName "rpi5" "sops"];
      cfg = mkRpi5 {
        inherit username hostname flakeConfig;
        modules = totalModules;
      };
    in {
      flake = {
        nixosConfigurations.${hostname} = cfg;
        images.${hostname} = cfg.config.system.build.sdImage;
      };
    };

    remoteLinux = {
      hostname,
      username,
      domain ? null,
      modules ? [],
      defaultAdminTools ? true,
    }: let
      server-name =
        if domain != null
        then domain
        else hostname;
      personaModuleName = getPersonalModuleName server-name;
      totalModules =
        modules
        ++ [personaModuleName "remote-servers"]
        # basic admin setup
        ++ (
          if defaultAdminTools
          then [
            "homeManager"
            "neovim"
            "zsh"
            "tmux"
          ]
          else []
        );
    in
      lib.mkMerge [
        {
          flake.nixosConfigurations.${server-name} = mkNixos {
            inherit username hostname domain server-name flakeConfig;
            system = "x86_64-linux";
            modules = totalModules;
            addHomeManager = defaultAdminTools;
            addSelfHomeManagerModule = !defaultAdminTools;
          };
        }
        # basic admin setup for better cli
        (
          if defaultAdminTools
          then
            (personalHomeManagerModule {
              hostname = server-name;
              module = {system, ...}: {
                # light neovim without any lsp/formatter/treesitter binaries
                neovim-package = inputs.tias-nixvim.lib.neovimWithChangedOptions system {
                  langChanger.enable = false;
                };
              };
            })
          else {}
        )
      ];

    linuxHomeManager = {
      hostname,
      username,
      modules ? [],
    }: let
      personaModuleName = getPersonalModuleName hostname;
      totalModules = modules ++ [personaModuleName];
    in {
      flake.homeConfigurations.${hostname} = mkHomeManager {
        inherit username hostname flakeConfig;
        system = "x86_64-linux";
        modules = totalModules;
      };
    };

    linuxSystemManager = {
      hostname,
      username,
      modules ? [],
    }: let
      personaModuleName = getPersonalModuleName hostname;
      totalModules = modules ++ [personaModuleName];
    in {
      flake.systemConfigs.${hostname} = mkSystemManager {
        inherit username hostname flakeConfig;
        system = "x86_64-linux";
        modules = totalModules;
      };
    };
  };
}
