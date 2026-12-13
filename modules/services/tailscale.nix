{
  config.flake.lib.mkTailscaleService = {
    port ? 51016,
    allowNginxUseCerts ? true,
  }: {
    config,
    lib,
    ...
  }: {
    services.tailscale = {
      enable = true;
      inherit port;
      permitCertUid = lib.mkIf allowNginxUseCerts "nginx";
    };
    services.resolved.enable = lib.mkForce true;

    # 2. Ensure tailscaled starts after nftables & xray, and restarts when nftables reloads
    systemd.services.tailscaled = {
      after = ["network-online.target" "nftables.service"] ++ (lib.optional (config.services.xray.enable) "xray.service");
      wants = ["network-online.target"];
      partOf = ["nftables.service"]; # Restarts tailscaled if nftables restarts
    };

    networking.firewall = {
      enable = true;
      trustedInterfaces = ["tailscale0"];
      allowedUDPPorts = [port];
    };
  };
}
