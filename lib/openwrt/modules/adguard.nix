{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkDefault mkIf mkOption types;

  cfg = config.adguard;

  archive = pkgs.fetchurl {
    url = "https://github.com/AdguardTeam/AdGuardHome/releases/download/v${cfg.version}/AdGuardHome_linux_arm64.tar.gz";
    inherit (cfg) hash;
  };

  source =
    pkgs.runCommand "adguardhome-${cfg.version}" {
      nativeBuildInputs = [pkgs.gnutar pkgs.gzip];
      dontFixup = true;
    } ''
      mkdir -p $out
      tar -xzf ${archive} -C $out --strip-components=1
      chmod +x $out/AdGuardHome
    '';

  settings =
    lib.recursiveUpdate {
      http = {
        address = "${builtins.head cfg.bindHosts}:${toString cfg.webPort}";
        session_ttl = "720h";
      };
      users = [
        {
          name = cfg.adminUser;
          password = cfg.adminPasswordHash;
        }
      ];
      auth_attempts = 5;
      block_auth_min = 15;
      http_proxy = "";
      language = "en";
      theme = "auto";
      dns = {
        bind_hosts = cfg.bindHosts;
        port = cfg.port;
        upstream_dns = cfg.upstreams;
        bootstrap_dns = cfg.bootstrapDns;
        upstream_mode = "load_balance";
        fallback_dns = [];
        ratelimit = 0;
        refuse_any = true;
        edns_cs_enabled = false;
      };
      filters =
        map (filter: {
          inherit (filter) name url enabled;
        })
        cfg.filters;
      schema_version = cfg.schemaVersion;
    }
    cfg.extraConfig;

  configFile = (pkgs.formats.yaml {}).generate "AdGuardHome.yaml" settings;
in {
  options.adguard = {
    enable = mkOption {
      type = types.bool;
      default = false;
    };
    port = mkOption {
      type = types.port;
      default = 53;
    };
    webPort = mkOption {
      type = types.port;
      default = 3000;
    };
    bindHosts = mkOption {
      type = types.listOf types.str;
      default = ["0.0.0.0"];
    };
    upstreams = mkOption {
      type = types.listOf types.str;
      default = [
        "https://1.1.1.1/dns-query"
        "https://dns.google/dns-query"
      ];
    };
    bootstrapDns = mkOption {
      type = types.listOf types.str;
      default = ["1.1.1.1" "8.8.8.8"];
    };
    adminUser = mkOption {
      type = types.str;
      default = "admin";
    };
    adminPasswordHash = mkOption {
      type = types.str;
      default = "$2b$05$AMklKLKveRRkiPV46QJqyOvUoCRn9XSKwpPKSQmgkCDMtPxEiWeGa";
      description = "bcrypt hash. The default is the hash of 'changeme'.";
    };
    filters = mkOption {
      type = types.listOf (types.submodule {
        options = {
          name = mkOption {type = types.str;};
          url = mkOption {type = types.str;};
          enabled = mkOption {
            type = types.bool;
            default = true;
          };
        };
      });
      default = [];
    };
    extraConfig = mkOption {
      type = types.attrs;
      default = {};
      description = "Recursively merged into the generated AdGuardHome.yaml.";
    };
    schemaVersion = mkOption {
      type = types.int;
      default = 35;
      description = ''
        AdGuard Home config schema version. Must match the pinned release
        (schema 35 for AdGuard Home 1.0.3). A partial config is merged onto
        AdGuard's built-in defaults, so this must not trigger migrations.
      '';
    };
    version = mkOption {
      type = types.str;
      default = "1.0.3";
    };
    hash = mkOption {
      type = types.str;
      default = "sha256-h8zA0jX01rF0bKFz1N+ea63aCgP/kcSZxL9tLfeM7kU=";
      description = "SRI hash of AdGuardHome_linux_arm64.tar.gz.";
    };
  };

  config = mkIf cfg.enable {
    payloads.adguardhome.source = mkDefault source;

    # Defaults only: `openwrt.services.adguardhome.*` still wins when the host
    # sets it, e.g. to replace preStart.
    services.adguardhome = {
      description = mkDefault "AdGuard Home DNS server";
      start = mkDefault 61;
      command = mkDefault "/tmp/adguardhome/AdGuardHome/AdGuardHome";
      arguments = mkDefault [
        "--config"
        "/tmp/adguardhome/AdGuardHome.yaml"
        "--work-dir"
        "/tmp/adguardhome"
      ];
      preStart = ''
        mkdir -p /tmp/adguardhome
        cp /etc/nix-openwrt/adguardhome.yaml /tmp/adguardhome/AdGuardHome.yaml
      '';
    };

    files."/etc/nix-openwrt/adguardhome.yaml" = mkDefault configFile;
  };
}
