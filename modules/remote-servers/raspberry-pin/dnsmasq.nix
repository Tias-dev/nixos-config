# in tailnet this node will be additional dns server
{configurations-lib, ...}: let
  domain = "opencloud.tias-dev.tech";
  rpi-tailnet-ip = "100.102.47.79";
in {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      hostname = "raspberry-pin";
      module = {
        services.dnsmasq = {
          enable = true;
          settings = {
            interface = "tailscale0";
            bind-interfaces = true;
            no-hosts = true;
            address = "/${domain}/${rpi-tailnet-ip}"; # there also could be list of domains mapping
          };
        };
      };
    };
}
