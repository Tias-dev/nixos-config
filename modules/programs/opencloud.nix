{
  config.flake.modules.homeManager.opencloud-client = {pkgs, ...}: {
    home.packages = [
      (pkgs.symlinkJoin {
        name = "opencloud-desktop-wrapped";
        paths = [pkgs.opencloud-desktop];
        buildInputs = [pkgs.makeWrapper];
        postBuild = ''
          wrapProgram $out/bin/opencloud \
            --set QT_STYLE_OVERRIDE Fusion \
            --unset QT_QPA_PLATFORMTHEME
        '';
      })
    ];
  };
}
