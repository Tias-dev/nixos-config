{config, ...}: let
  inherit (config.flake.meta) xray-assets-path;
  inherit (config.flake.modules.nixos) xray-update-blocklists;
in {
  flake.modules.nixos.xray-client = {
    config,
    lib,
    pkgs,
    ...
  }: let
    proxy-addr = "socks5://localhost:10800";
  in {
    services.xray = {
      enable = true;
      settingsFile = config.sops.secrets.xray-client.path;
    };
    systemd.services.xray.environment = {XRAY_LOCATION_ASSSET = xray-assets-path;};
    networking = {
      proxy.default = proxy-addr;
      proxy.noProxy = "127.0.0.1,localhost";
      firewall.extraReversePathFilterRules = ''
        meta mark & 0xff == 0x1 accept
      '';

      # nftables routing + iproute for transparent proxy
      nftables = {
        tables.xray = {
          family = "inet";
          content = ''
            define XRAY_RESERVED_IP = {
                10.0.0.0/8,
                100.64.0.0/10,
                127.0.0.0/8,
                169.254.0.0/16,
                172.16.0.0/12,
                192.0.0.0/24,
                224.0.0.0/4,
                240.0.0.0/4,
                255.255.255.255/32
            }

            chain xray_prerouting {
                type filter hook prerouting priority mangle; policy accept;
                counter
                ip daddr $XRAY_RESERVED_IP return
                ip daddr 192.168.0.0/16 tcp dport != 53 return
                ip daddr 192.168.0.0/16 udp dport != 53 return
                ip protocol tcp tproxy ip to 127.0.0.1:12345 meta mark set mark | 1
                ip protocol udp tproxy ip to 127.0.0.1:12345 meta mark set mark | 1
            }

            chain xray_output {
                type route hook output priority mangle; policy accept;
                counter
                ip daddr $XRAY_RESERVED_IP return
                ip daddr 192.168.0.0/16 tcp dport != 53 return
                ip daddr 192.168.0.0/16 udp dport != 53 return
                meta mark & 0xff == 2 return
                ip protocol tcp meta mark set mark | 1
                ip protocol udp meta mark set mark | 1
            }
          '';
        };
      };
      networkmanager.dispatcherScripts = [
        {
          source = pkgs.writeText "upHook" ''
            if [ "$2" != "up" ]; then
              logger "exit: event $2 != up"
              exit
            fi

            logger "Start setting xray routes"
            ${pkgs.iproute2}/bin/ip route replace local default dev lo table xray

            ${pkgs.iproute2}/bin/ip rule del fwmark 0x1/0xff table xray 2>/dev/null || true
            ${pkgs.iproute2}/bin/ip rule add fwmark 0x1/0xff table xray

            ${pkgs.iproute2}/bin/ip rule del fwmark 0x2/0xff table main 2>/dev/null || true
            ${pkgs.iproute2}/bin/ip rule add fwmark 0x2/0xff table main
            logger "xray routes: Done"

          '';
          type = "basic";
        }
      ];
    };
    # ensure ip route table 100 exists
    environment.etc."iproute2/rt_tables.d/xray.conf".text = ''
      100 xray
    '';
    sops = {
      secrets.xray-client = {
        format = "json";
        sopsFile = ../../secrets/xray/xray-client.json;
        key = "";
        restartUnits = ["xray.service"];
      };
    };

    # auto-import xray blocklists updater
    imports = [
      xray-update-blocklists
    ];
    xray-update-blocklists = {
      enable = lib.mkDefault true;
      proxy.enable = lib.mkDefault true;
    };
  };
}
