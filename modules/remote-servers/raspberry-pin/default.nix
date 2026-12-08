{
  config,
  lib,
  configurations-lib,
  ...
}: let
  hostname = "raspberry-pin";
  inherit
    (config.flake.lib)
    mkTailscaleService
    ;
in {
  config = lib.mkMerge [
    ((configurations-lib.mkSystems config).raspberry-pi-5
      {
        inherit hostname;
        username = "raspberrian";
      })
    (configurations-lib.personalRemoteNixosModule
      {
        inherit hostname;
        module = {
          imports = [
            (mkTailscaleService {})
          ];
        };
      })
  ];
}
