{
  inputs,
  config,
  resolve,
  lib,
  ...
}: let
  inherit (config.flake) bundles modules hosts;
  collectClassModules = class: hostConfig: let
    # `resolve` returns leaf module names, expanding bundles without nesting.
    # Resolve strings first, then deduplicate names: module values are
    # functions and can't be compared with `lib.lists.unique`.
    resolvedNames = lib.lists.unique (
      (lib.concatMap (
          bundleName:
            resolve {
              name = bundleName;
              inherit class bundles modules;
            }
        )
        hostConfig.modules.bundles)
      ++ (lib.concatMap
        (name: resolve {inherit name class bundles modules;})
        (lib.filter (name: builtins.isString name) hostConfig.modules.${class}))
    );
    deferredModules = lib.filter (module: !(builtins.isString module)) hostConfig.modules.${class};
  in
    deferredModules
    ++ (map (name: modules.${class}.${name}) resolvedNames)
    ++ [hostConfig.config.${class}];
  # badHosts = lib.mapAttrsToList (name: _: name) (lib.filterAttrs (_: hostConfig: hostConfig.nixos == null && hostConfig.homeManager == null && hostConfig.systemConfig == null) hosts);
in {
  flake = {
    inherit collectClassModules;
    # Global feed: every host's public keys are published as `flake.ssh-keys`.
    ssh-keys = lib.concatMap (hostConfig: hostConfig.sshKeys) (lib.attrValues hosts);

    nixosConfigurations = lib.mapAttrs (_: hostConfig: let
      specialArgs = {inherit (hostConfig) hostname username system;};
      constuctorFunc =
        if hostConfig.nixos.constructor == "nixpkgs"
        then inputs.nixpkgs.lib.nixosSystem
        else if hostConfig.nixos.constructor == "raspberry-pi-5"
        then inputs.nixos-raspberrypi.lib.nixosSystem
        else throw "Undefined nixos constructor: ${hostConfig.nixos.constructor}";
    in
      constuctorFunc {
        inherit (hostConfig) system;
        modules =
          [
            {
              _module.args =
                specialArgs
                // {
                  home-manager-standalone = false;
                  home-manager-enabled = hostConfig.nixos.homeManager;
                };
            }
          ]
          ++ (collectClassModules "nixos" hostConfig)
          ++ (lib.optional hostConfig.nixos.homeManager {
            imports = [inputs.home-manager.nixosModules.home-manager];
            home-manager.users.${hostConfig.username}.imports =
              [{_module.args = specialArgs // {home-manager-standalone = false;};}]
              ++ (collectClassModules "homeManager" hostConfig);
          });
      }) (lib.filterAttrs (_: hostConfig: hostConfig.nixos != null) hosts);

    images =
      lib.mapAttrs
      (name: _: config.flake.nixosConfigurations.${name}.config.system.build.sdImage)
      (lib.filterAttrs (_: hostConfig: hostConfig.nixos != null && hostConfig.nixos.constructor == "raspberry-pi-5") hosts);

    homeConfigurations = lib.mapAttrs (
      _: hostConfig: let
        specialArgs = {inherit (hostConfig) hostname username system;};
      in
        if hostConfig ? "nixos" && hostConfig.nixos.homeManager
        then throw "Distinct homeManager config not allowed when homeManager is enabled in nixos config!"
        else
          inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = inputs.nixpkgs.legacyPackages.${specialArgs.system};
            modules =
              [{_module.args = specialArgs // {home-manager-standalone = true;};}]
              ++ (collectClassModules "homeManager" hostConfig);
          }
    ) (lib.filterAttrs (_: hostConfig: hostConfig.homeManager != null) hosts);

    systemConfigs = lib.mapAttrs (
      _: hostConfig: let
        specialArgs = {inherit (hostConfig) hostname username system;};
      in
        if hostConfig ? "nixos"
        then throw "systemConfig not allowed when already configured nixos config!"
        else
          inputs.system-manager.lib.makeSystemConfig {
            modules =
              [{_module.args = specialArgs;}]
              ++ (collectClassModules "systemManager" hostConfig);
          }
    ) (lib.filterAttrs (_: hostConfig: hostConfig.systemManager != null) hosts);

    # deploy.nodes = # TODO: deploy nodes
    #   lib.mapAttrs' (_: hostConfig: {
    #   });
  };
}
