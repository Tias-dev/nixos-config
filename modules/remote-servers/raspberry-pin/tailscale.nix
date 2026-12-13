# nginx ship to tailscale certs
{configurations-lib, ...}: {
  config =
    configurations-lib.personalRemoteNixosModule
    {
      hostname = "raspberry-pin";
      module = {pkgs, ...}: let
        domain = "raspberry-pin.tail5dba31.ts.net";
        certDir = "/var/lib/nginx/certs";
      in {
        systemd.tmpfiles.rules = [
          "d ${certDir} 0700 nginx nginx -"
        ];
        systemd.services.tailscale-cert-renew = {
          description = "Renew Tailscale TLS certificate for Nginx";
          after = ["network-online.target" "tailscaled.service"];
          wants = ["network-online.target" "tailscaled.service"];
          serviceConfig = {
            Type = "oneshot";
            User = "nginx";
            Group = "nginx";
            ExecStart = "${pkgs.tailscale}/bin/tailscale cert --cert-file ${certDir}/${domain}.crt --key-file ${certDir}/${domain}.key ${domain}";
            ExecStartPost = "+${pkgs.systemd}/bin/systemctl reload nginx.service";
          };
        };

        systemd.timers.tailscale-cert-renew = {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnCalendar = "weekly";
            Persistent = true;
          };
        };
      };
    };
}
