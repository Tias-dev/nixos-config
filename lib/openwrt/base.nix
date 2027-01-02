{lib}: let
  inherit (lib) optional optionals optionalAttrs;

  section = type: name: options: lists: {
    inherit type name options lists;
  };
in {
  # Default UCI files for a small OpenWrt router. A host can override any of
  # these files completely by setting `openwrt.uci.<file>` itself.
  mkBaseUci = {
    hostname,
    timezone,
    zonename,
    lan,
    wan,
    wifi,
    adguard,
  }: let
    lanAddress = lan.address;
    defaultDns =
      if adguard.enable
      then ["127.0.0.1"]
      else ["1.1.1.1" "8.8.8.8"];
    wanDns = defaultDns;

    # The WiFi uplink only needs a generated interface when it does not reuse
    # the existing wired WAN. `wan`/`wan6` are already configured above.
    hasWifiClientInterface =
      wifi.client.enable
      && wifi.client.network != "wan"
      && wifi.client.network != "wan6";

    wifiClientOptions =
      {proto = wifi.client.proto; peerdns = false;}
      // optionalAttrs (wifi.client.metric != null) {inherit (wifi.client) metric;}
      // optionalAttrs (wifi.client.proto == "static" && wifi.client.ipaddr != null) {inherit (wifi.client) ipaddr;}
      // optionalAttrs (wifi.client.proto == "static" && wifi.client.netmask != null) {inherit (wifi.client) netmask;}
      // optionalAttrs (wifi.client.proto == "static" && wifi.client.gateway != null) {inherit (wifi.client) gateway;};

    wifiClientDns =
      if wifi.client.dns != []
      then wifi.client.dns
      else defaultDns;

    # WiFi clients can only join the LAN through a bridge, so promote the
    # wired LAN device to one when the access point uses the lan network.
    lanBridge =
      wifi.ap.enable
      && wifi.ap.network == "lan"
      && !(lib.hasPrefix "br-" lan.device);
    lanDevice =
      if lanBridge
      then "br-lan"
      else lan.device;

    wifiEnabled = wifi.radios != {} || wifi.ap.enable || wifi.client.enable;

    wirelessSections =
      map (name: let
        radio = wifi.radios.${name};
      in
        section "wifi-device" name ({
            type = "mac80211";
            inherit (radio) path band channel disabled;
          }
          // optionalAttrs (wifi.country != "") {inherit (wifi) country;}
          // optionalAttrs (radio.htmode != null) {inherit (radio) htmode;}
          // radio.extraOptions)
        {})
      (lib.attrNames wifi.radios)
      ++ optionals wifi.ap.enable [
        (section "wifi-iface" "lan_ap" ({
            inherit (wifi.ap) device network ssid encryption;
            mode = "ap";
            disabled = false;
          }
          // optionalAttrs (wifi.ap.key != null) {inherit (wifi.ap) key;}
          // optionalAttrs wifi.ap.hidden {hidden = true;}
          // optionalAttrs wifi.ap.isolate {isolate = true;}
          // wifi.ap.extraOptions)
        {})
      ]
      ++ optionals wifi.client.enable [
        (section "wifi-iface" "wan_client" ({
            inherit (wifi.client) device network ssid encryption;
            mode = "sta";
            disabled = false;
          }
          // optionalAttrs (wifi.client.key != null) {inherit (wifi.client) key;}
          // wifi.client.extraOptions)
        {})
      ];
  in {
    system = [
      (section "system" null {
        hostname = hostname;
        timezone = timezone;
        zonename = zonename;
        log_size = "64";
        log_proto = "udp";
        conloglevel = "8";
        cronloglevel = "8";
        urandom_seed = "0";
      } {})
      (section "timeserver" "ntp" {
          enabled = true;
        } {
          server = [
            "0.openwrt.pool.ntp.org"
            "1.openwrt.pool.ntp.org"
            "2.openwrt.pool.ntp.org"
            "3.openwrt.pool.ntp.org"
          ];
        })
    ];

    network =
      optional lanBridge (section "device" "br_lan" {
        name = "br-lan";
        type = "bridge";
      } {
        ports = [lan.device];
      })
      ++ [
        (section "interface" "loopback" {
          device = "lo";
          proto = "static";
          ipaddr = "127.0.0.1";
          netmask = "255.0.0.0";
        } {})
        (section "globals" "globals" {} {})
        (section "interface" "lan" {
          device = lanDevice;
          proto = "static";
          ipaddr = lanAddress;
          netmask = lan.netmask;
          ip6assign = "60";
        } {})
        (section "interface" "wan" {
            device = wan.device;
            proto = wan.proto;
            peerdns = false;
          } {
            dns = wanDns;
          })
        (section "interface" "wan6" {
          device = wan.device;
          proto = "dhcpv6";
          reqaddress = "try";
          reqprefix = "auto";
          peerdns = false;
        } {})
      ]
      ++ optional hasWifiClientInterface (section "interface" wifi.client.network wifiClientOptions {
        dns = wifiClientDns;
      });

    dhcp = [
      (section "dnsmasq" null {
        domainneeded = false;
        localise_queries = false;
        rebind_protection = false;
        local = "/lan/";
        domain = "lan";
        expandhosts = false;
        cachesize = "0";
        authoritative = false;
        readethers = true;
        leasefile = "/tmp/dhcp.leases";
        resolvfile = "/tmp/resolv.conf.d/resolv.conf.auto";
        nonwildcard = true;
        localservice = false;
        ednspacket_max = "1232";
        # AdGuard Home owns port 53; otherwise dnsmasq stays the resolver.
        port =
          if adguard.enable
          then "0"
          else "53";
      } {})
      (section "dhcp" "lan" {
          interface = "lan";
          start = lan.dhcpStart;
          limit = lan.dhcpLimit;
          leasetime = lan.dhcpLease;
          dhcpv4 = "server";
          dhcpv6 = "server";
          ra = "server";
          ra_slaac = true;
        } {
          dhcp_option = optional adguard.enable "6,${lanAddress}";
        })
      (section "dhcp" "wan" {
        interface = "wan";
        ignore = true;
      } {})
      (section "odhcpd" "odhcpd" {
        maindhcp = false;
        leasefile = "/tmp/hosts/odhcpd";
        leasetrigger = "/usr/sbin/odhcpd-update";
        loglevel = "4";
      } {})
    ];

    firewall =
      [
        (section "defaults" null {
          synflood_protect = true;
          input = "REJECT";
          output = "ACCEPT";
          forward = "REJECT";
          flow_offloading = false;
          flow_offloading_hw = false;
        } {})
        (section "zone" "lan" {
            name = "lan";
            input = "ACCEPT";
            output = "ACCEPT";
            forward = "ACCEPT";
          } {
            network = ["lan"];
          })
        (section "zone" "wan" {
            name = "wan";
            input = "REJECT";
            output = "ACCEPT";
            forward = "REJECT";
            masq = true;
            mtu_fix = true;
          } {
            network =
              ["wan" "wan6"]
              ++ optional hasWifiClientInterface wifi.client.network;
          })
        (section "forwarding" "lan_wan" {
          src = "lan";
          dest = "wan";
        } {})
        (section "rule" "allow-dhcp-renew" {
          name = "Allow-DHCP-Renew";
          src = "wan";
          proto = "udp";
          dest_port = 68;
          family = "ipv4";
          target = "ACCEPT";
        } {})
        (section "rule" "allow-ping" {
          name = "Allow-Ping";
          src = "wan";
          proto = "icmp";
          icmp_type = "echo-request";
          family = "ipv4";
          target = "ACCEPT";
        } {})
        (section "rule" "allow-igmp" {
          name = "Allow-IGMP";
          src = "wan";
          proto = "igmp";
          family = "ipv4";
          target = "ACCEPT";
        } {})
        (section "rule" "allow-dhcpv6" {
          name = "Allow-DHCPv6";
          src = "wan";
          proto = "udp";
          dest_ip = "fe80::/10";
          dest_port = 546;
          family = "ipv6";
          target = "ACCEPT";
        } {})
        (section "rule" "allow-mld" {
            name = "Allow-MLD";
            src = "wan";
            proto = "icmp";
            src_ip = "fe80::/10";
            family = "ipv6";
            target = "ACCEPT";
          } {
            icmp_type = [
              "130/0"
              "131/0"
              "132/0"
              "143/0"
            ];
          })
        (section "rule" "allow-icmpv6-input" {
            name = "Allow-ICMPv6-Input";
            src = "wan";
            proto = "icmp";
            limit = "1000/sec";
            family = "ipv6";
            target = "ACCEPT";
          } {
            icmp_type = [
              "echo-request"
              "echo-reply"
              "destination-unreachable"
              "packet-too-big"
              "time-exceeded"
              "bad-header"
              "unknown-header-type"
              "router-solicitation"
              "neighbour-solicitation"
              "router-advertisement"
              "neighbour-advertisement"
            ];
          })
        (section "rule" "allow-icmpv6-forward" {
            name = "Allow-ICMPv6-Forward";
            src = "wan";
            dest = "*";
            proto = "icmp";
            limit = "1000/sec";
            family = "ipv6";
            target = "ACCEPT";
          } {
            icmp_type = [
              "echo-request"
              "echo-reply"
              "destination-unreachable"
              "packet-too-big"
              "time-exceeded"
              "bad-header"
              "unknown-header-type"
            ];
          })
      ]
      ++ optional adguard.enable (section "redirect" "dns-hijack" {
        name = "DNS-hijack";
        src = "lan";
        proto = "tcp udp";
        src_dport = 53;
        dest_ip = lanAddress;
        dest_port = adguard.port;
        target = "DNAT";
      } {});
  }
  // optionalAttrs wifiEnabled {wireless = wirelessSections;};
}
