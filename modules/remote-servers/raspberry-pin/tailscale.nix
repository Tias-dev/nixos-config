# nginx ship to tailscale certs
{configurations-lib, ...}: {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      hostname = "raspberry-pin";
      module = {
        services.tailscale.extraUpFlags = ["--ssh"];
      };
    };
}
