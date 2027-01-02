{lib, ...}: let
  inherit (lib) types mkOption mkEnableOption;

  scalar = types.either types.str (types.either types.int (types.either types.bool types.float));

  uciSection = types.submodule {
    options = {
      type = mkOption {type = types.str;};
      name = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      options = mkOption {
        type = types.attrsOf scalar;
        default = {};
      };
      lists = mkOption {
        type = types.attrsOf (types.listOf scalar);
        default = {};
      };
    };
  };

  serviceType = types.submodule ({name, ...}: {
    options = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Install and enable the ${name} procd service.";
      };
      description = mkOption {
        type = types.str;
        default = name;
      };
      start = mkOption {
        type = types.int;
        default = 50;
        description = "START priority for /etc/rc.d/S<priority><name>.";
      };
      stop = mkOption {
        type = types.int;
        default = 10;
        description = "STOP priority for /etc/rc.d/K<priority><name>.";
      };
      command = mkOption {type = types.str;};
      arguments = mkOption {
        type = types.listOf types.str;
        default = [];
      };
      environment = mkOption {
        type = types.attrsOf types.str;
        default = {};
      };
      user = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      group = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      respawn = mkOption {
        type = types.bool;
        default = true;
      };
      stdout = mkOption {
        type = types.bool;
        default = true;
      };
      stderr = mkOption {
        type = types.bool;
        default = true;
      };
      preStart = mkOption {
        type = types.lines;
        default = "";
        description = "Shell code executed inside start_service() before procd_open_instance.";
      };
      postStart = mkOption {
        type = types.lines;
        default = "";
      };
      reload = mkOption {
        type = types.nullOr types.lines;
        default = null;
      };
      extraProcd = mkOption {
        type = types.lines;
        default = "";
        description = "Extra procd_set_param lines inserted before procd_close_instance.";
      };
    };
  });

  payloadType = types.submodule ({name, ...}: {
    options = {
      source = mkOption {
        type = types.either types.path types.package;
        description = "Directory or file to pack into /usr/share/nix-openwrt/payloads/${name}.tar.xz.";
      };
      destination = mkOption {
        type = types.str;
        default = "/tmp/${name}";
        description = "Writable runtime directory. Must be under /tmp or /run.";
      };
    };
  });

  firewallRuleType = types.submodule {
    options = {
      name = mkOption {type = types.str;};
      src = mkOption {
        type = types.str;
        default = "lan";
      };
      dest = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      proto = mkOption {type = types.str;};
      src_ip = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      dest_ip = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      src_port = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      dest_port = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      family = mkOption {
        type = types.nullOr (types.enum ["ipv4" "ipv6"]);
        default = null;
      };
      target = mkOption {
        type = types.enum ["ACCEPT" "REJECT" "DROP" "MARK" "DNAT" "SNAT"];
        default = "ACCEPT";
      };
    };
  };
in {
  options = {
    hostname = mkOption {
      type = types.str;
      default = "openwrt";
    };
    timezone = mkOption {
      type = types.str;
      default = "UTC";
    };
    zonename = mkOption {
      type = types.str;
      default = "UTC";
    };

    lan = {
      device = mkOption {
        type = types.str;
        default = "eth1";
      };
      address = mkOption {
        type = types.str;
        default = "192.168.1.1";
      };
      netmask = mkOption {
        type = types.str;
        default = "255.255.255.0";
      };
      dhcpStart = mkOption {
        type = types.str;
        default = "100";
      };
      dhcpLimit = mkOption {
        type = types.str;
        default = "150";
      };
      dhcpLease = mkOption {
        type = types.str;
        default = "12h";
      };
    };

    wan = {
      device = mkOption {
        type = types.str;
        default = "eth0";
      };
      proto = mkOption {
        type = types.enum ["dhcp" "static" "pppoe"];
        default = "dhcp";
      };
    };

    wifi = {
      country = mkOption {
        type = types.str;
        default = "";
        description = ''
          Regulatory country code (ISO 3166-1 alpha-2) written to every
          explicitly declared radio. Empty leaves OpenWrt on the world domain.
        '';
      };

      radios = mkOption {
        type = types.attrsOf (types.submodule {
          options = {
            path = mkOption {
              type = types.str;
              description = ''
                Radio path as reported by `wifi config`, for example
                `platform/soc/18000000.wifi` or `platform/soc/18000000.wifi+1`.
              '';
            };
            band = mkOption {
              type = types.enum ["2g" "5g" "6g" "60g"];
              default = "2g";
            };
            channel = mkOption {
              type = types.str;
              default = "auto";
            };
            htmode = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "HT/VHT/HE mode, e.g. `HE20` or `HE80`. Null leaves it to the driver.";
            };
            disabled = mkOption {
              type = types.bool;
              default = false;
            };
            extraOptions = mkOption {
              type = types.attrsOf scalar;
              default = {};
              description = "Extra `wifi-device` options.";
            };
          };
        });
        default = {};
        description = ''
          Radios declared explicitly, keyed by the UCI section name used by
          `wifi.ap.device` and `wifi.client.device` (`radio0`, `radio1`, ...).
          When empty, OpenWrt's `wifi config` autodetection creates the radio
          sections at first boot.
        '';
      };

      ap = {
        enable = mkEnableOption "a WiFi access point for LAN devices";
        device = mkOption {
          type = types.str;
          default = "radio0";
          description = "Radio section (see `wifi.radios`) used for the access point.";
        };
        network = mkOption {
          type = types.str;
          default = "lan";
          description = "Logical network the access point is bridged into.";
        };
        ssid = mkOption {
          type = types.str;
          default = "OpenWrt";
        };
        encryption = mkOption {
          type = types.str;
          default = "psk2+ccmp";
          description = "UCI `encryption` value. Use `none` for an open network.";
        };
        key = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "WPA passphrase. Required unless `encryption = \"none\"`.";
        };
        hidden = mkOption {
          type = types.bool;
          default = false;
        };
        isolate = mkOption {
          type = types.bool;
          default = false;
          description = "Prevent clients on this SSID from talking to each other.";
        };
        extraOptions = mkOption {
          type = types.attrsOf scalar;
          default = {};
          description = "Extra `wifi-iface` options.";
        };
      };

      client = {
        enable = mkEnableOption "the router's own WiFi uplink (STA) as its WAN gateway";
        device = mkOption {
          type = types.str;
          default = "radio0";
          description = "Radio section (see `wifi.radios`) used for the uplink.";
        };
        network = mkOption {
          type = types.str;
          default = "wwan";
          description = ''
            Logical network for the uplink. When it is new (the default
            `wwan`), an interface is generated and added to the `wan` firewall
            zone. Set it to `wan` to attach the uplink to the existing wired
            WAN interface instead.
          '';
        };
        ssid = mkOption {
          type = types.str;
          default = "";
          description = "SSID of the upstream access point.";
        };
        encryption = mkOption {
          type = types.str;
          default = "psk2+ccmp";
          description = "UCI `encryption` value. Use `none` for an open network.";
        };
        key = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "WPA passphrase. Required unless `encryption = \"none\"`.";
        };
        proto = mkOption {
          type = types.enum ["dhcp" "static"];
          default = "dhcp";
        };
        metric = mkOption {
          type = types.nullOr types.int;
          default = 10;
          description = ''
            Route metric of the generated uplink interface. Higher than the
            wired WAN's default so Ethernet is preferred while both are up.
          '';
        };
        ipaddr = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "Static address, used when `client.proto = \"static\"`.";
        };
        netmask = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        gateway = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        dns = mkOption {
          type = types.listOf types.str;
          default = [];
          description = "DNS servers for the uplink. Empty uses AdGuard or the public defaults.";
        };
        extraOptions = mkOption {
          type = types.attrsOf scalar;
          default = {};
          description = "Extra `wifi-iface` options.";
        };
      };
    };

    extraPackages = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Extra packages appended to the ImageBuilder package list.";
    };

    rootFsPartSize = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = "ROOTFS_PARTSIZE in MiB, if the target supports it.";
    };

    uci = mkOption {
      type = types.attrsOf (types.listOf uciSection);
      default = {};
      description = "Complete UCI files. A host definition overrides the generated defaults per file.";
    };

    files = mkOption {
      type = types.attrsOf (types.either types.lines (types.either types.path types.package));
      default = {};
      description = "Extra files copied into the image, keyed by absolute path.";
    };

    assertions = mkOption {
      type = types.listOf (types.submodule {
        options = {
          assertion = mkOption {type = types.bool;};
          message = mkOption {type = types.str;};
        };
      });
      default = [];
      description = "Configuration checks reported before the image is built.";
    };

    services = mkOption {
      type = types.attrsOf serviceType;
      default = {};
      description = "Declarative procd services.";
    };

    payloads = mkOption {
      type = types.attrsOf payloadType;
      default = {};
      description = "Compressed runtime payloads unpacked into tmpfs at boot.";
    };

    nftables = {
      enable = mkOption {
        type = types.bool;
        default = false;
      };
      extraRules = mkOption {
        type = types.lines;
        default = "";
        description = "Raw nftables statements included inside table inet fw4.";
      };
      tproxy = {
        enable = mkOption {
          type = types.bool;
          default = false;
        };
        port = mkOption {
          type = types.port;
          default = 12345;
        };
        mark = mkOption {
          type = types.str;
          default = "0x1";
        };
        markMask = mkOption {
          type = types.str;
          default = "0xff";
        };
        proxyMark = mkOption {
          type = types.str;
          default = "0x2";
        };
        reserved = mkOption {
          type = types.listOf types.str;
          default = [
            "10.0.0.0/8"
            "100.64.0.0/10"
            "127.0.0.0/8"
            "169.254.0.0/16"
            "172.16.0.0/12"
            "192.168.0.0/24"
            "224.0.0.0/4"
            "240.0.0.0/4"
            "255.255.255.255/32"
          ];
        };
        lanCidrs = mkOption {
          type = types.listOf types.str;
          default = ["192.168.0.0/16"];
        };
        dnsPort = mkOption {
          type = types.port;
          default = 53;
        };
        bypassDns = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Do not TPROXY DNS traffic. Enable this when a local resolver
            (e.g. AdGuard Home) is the DNS server and DNS is redirected to it
            by a firewall DNAT rule. The DNAT hook ({-100}) runs after the
            TPROXY hook ({-150}), so DNS must be left untouched here.
          '';
        };
        blockQUIC = mkEnableOption "Block quic traffic (udp over 443 port)";
        excludeOutputPorts = mkOption {
          type = types.listOf types.port;
          default = [123];
        };
      };
    };

    policyRouting = {
      tables = mkOption {
        type = types.attrsOf types.int;
        default = {};
        description = "Named routing tables. Numeric IDs are used in UCI directly.";
      };
      rules = mkOption {
        type = types.listOf (types.submodule {
          options = {
            mark = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            mask = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            invert = mkOption {
              type = types.bool;
              default = false;
            };
            table = mkOption {type = types.either types.int types.str;};
            priority = mkOption {
              type = types.nullOr types.int;
              default = null;
            };
            family = mkOption {
              type = types.enum ["ipv4" "ipv6"];
              default = "ipv4";
            };
          };
        });
        default = [];
      };
      routes = mkOption {
        type = types.listOf (types.submodule {
          options = {
            table = mkOption {type = types.either types.int types.str;};
            target = mkOption {
              type = types.str;
              default = "0.0.0.0/0";
            };
            type = mkOption {
              type = types.enum ["local" "unicast" "blackhole" "unreachable" "prohibit" "throw"];
              default = "local";
            };
            interface = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            family = mkOption {
              type = types.enum ["ipv4" "ipv6"];
              default = "ipv4";
            };
          };
        });
        default = [];
      };
    };

    firewall = {
      extraRules = mkOption {
        type = types.listOf firewallRuleType;
        default = [];
      };
    };

    wireguard = {
      enable = mkOption {
        type = types.bool;
        default = false;
      };
      interface = mkOption {
        type = types.str;
        default = "wg0";
      };
      privateKey = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      addresses = mkOption {
        type = types.listOf types.str;
        default = [];
      };
      listenPort = mkOption {
        type = types.nullOr types.port;
        default = null;
      };
      peers = mkOption {
        type = types.listOf (types.submodule {
          options = {
            publicKey = mkOption {type = types.str;};
            presharedKey = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            endpoint = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            allowedIPs = mkOption {
              type = types.listOf types.str;
              default = ["0.0.0.0/0"];
            };
            persistentKeepalive = mkOption {
              type = types.nullOr types.int;
              default = null;
            };
            routeAllowedIPs = mkOption {
              type = types.bool;
              default = true;
            };
          };
        });
        default = [];
      };
    };
  };
}
