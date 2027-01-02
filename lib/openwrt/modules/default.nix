# OpenWrt feature modules. They are imported by the option evaluation in
# `modules/flake/hosts/openwrt.nix`, so a host only has to set
# `openwrt.<feature>.enable = true;` and can still adjust the generated
# services/payloads/files with normal module priorities.
{
  imports = [
    ./adguard.nix
    ./xray.nix
  ];
}
