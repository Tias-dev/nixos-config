{lib}: {
  tproxy,
  extraRules ? "",
}: let
  inherit (lib) concatMapStringsSep concatStringsSep optionalString;

  reserved = ''
    define XRAY_RESERVED_IP = {
      ${concatStringsSep ",\n  " tproxy.reserved}
    }
  '';

  lanReturn =
    concatMapStringsSep "\n" (cidr: ''
      ip daddr ${cidr} tcp dport != ${toString tproxy.dnsPort} return
      ip daddr ${cidr} udp dport != ${toString tproxy.dnsPort} return
    '')
    tproxy.lanCidrs;

  outputPortExcludes = concatMapStringsSep "\n" (port: "udp dport ${toString port} return") tproxy.excludeOutputPorts;

  # The TPROXY hook runs before the DNAT hook, so DNS has to be excluded here
  # to let the firewall redirect reach a local resolver such as AdGuard Home.
  dnsBypass =
    if tproxy.bypassDns
    then ''
      udp dport ${toString tproxy.dnsPort} return
      tcp dport ${toString tproxy.dnsPort} return
    ''
    else "";

  # Forwarded traffic is redirected to xray directly by the TPROXY statement.
  tproxyRule = "tproxy ip to 127.0.0.1:${toString tproxy.port}";

  # Locally generated traffic cannot use TPROXY from the output hook. Instead
  # we mark it here; the fwmark ip rule sends it to the `local ... dev lo`
  # route in table 100, so it re-enters prerouting and is TPROXY'd there.
  markRule = "meta mark set mark | ${tproxy.mark}";

  # Xray doesn't support proxying QUIC traffic so we disable it
  # Browsers will have to fallback to default http/2 connection after QUIC failed
  blockQUIC = lib.optionalString tproxy.blockQUIC "ip protocol udp dport 443 block";
in ''
  ${optionalString tproxy.enable ''
    ${reserved}

    chain xray_prerouting {
      type filter hook prerouting priority mangle; policy accept;
      ip daddr $XRAY_RESERVED_IP return
      ip protocol udp dport {67, 68} return # dhcp allow
    ${dnsBypass}
    ${lanReturn}
    ${blockQUIC}
      ip protocol tcp ${tproxyRule} ${markRule}
      ip protocol udp ${tproxyRule} ${markRule}
    }

    chain xray_output {
      type route hook output priority mangle; policy accept;
      ip daddr $XRAY_RESERVED_IP return
    ${lanReturn}
      meta mark & ${tproxy.markMask} == ${tproxy.proxyMark} return
    ${dnsBypass}
    ${outputPortExcludes}
      ip protocol tcp ${markRule}
      ip protocol udp ${markRule}
    }
  ''}
  ${extraRules}
''
