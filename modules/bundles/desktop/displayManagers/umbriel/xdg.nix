{
  config.flake.modules.homeManager.umbriel = {
    config,
    pkgs,
    ...
  }: {
    config = {
      xdg.portal = {
        extraPortals = [pkgs.xdg-desktop-portal-umbriel];
        configPackages = [config.programs.umbriel.package];
      };
    };
  };
}
