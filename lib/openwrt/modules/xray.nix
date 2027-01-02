{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkDefault mkEnableOption mkIf mkOption types;

  cfg = config.xray;

  archive = pkgs.fetchurl {
    url = "https://github.com/XTLS/Xray-core/releases/download/v${cfg.version}/Xray-linux-arm64-v8a.zip";
    inherit (cfg) hash;
  };

  source =
    pkgs.runCommand "xray-${cfg.version}" {
      nativeBuildInputs = [pkgs.unzip];
      dontFixup = true;
    } ''
      mkdir -p $out
      unzip -q ${archive} -d $out
      chmod +x $out/xray
    '';

  configFile =
    if builtins.isPath cfg.config
    then cfg.config
    else pkgs.writeText "xray.json" cfg.config;
in {
  options.xray = {
    enable = mkEnableOption "Xray transparent proxy";
    config = mkOption {
      type = types.nullOr (types.either types.path types.lines);
      default = null;
      description = "Xray JSON config file. Required when xray.enable is true.";
    };
    version = mkOption {
      type = types.str;
      default = "26.12.22";
    };
    hash = mkOption {
      type = types.str;
      default = "sha256-goW7aUfNVJq97jkewCKGC98SMKQQtPxXvS7L7b6cS9Y=";
      description = "SRI hash of Xray-linux-arm64-v8a.zip.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.config != null;
        message = "openwrt.xray.config is required when openwrt.xray.enable = true";
      }
    ];

    payloads.xray.source = mkDefault source;

    # These are defaults: the host can override any of them through the
    # regular `openwrt.services.xray.*` options.
    services.xray = {
      description = mkDefault "Xray transparent proxy";
      start = mkDefault 60;
      command = mkDefault "/tmp/xray/xray";
      arguments = mkDefault ["run" "-config" "/etc/nix-openwrt/xray.json"];
      environment = mkDefault {XRAY_LOCATION_ASSET = "/tmp/xray";};
    };

    files = mkIf (cfg.config != null) {
      "/etc/nix-openwrt/xray.json" = mkDefault configFile;
    };
  };
}
