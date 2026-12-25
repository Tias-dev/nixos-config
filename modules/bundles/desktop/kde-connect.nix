{
  config.flake.modules = {
    homeManager.kde-connect = {
      services.kdeconnect.enable = true;
    };

    nixos.kde-connect = {
      config,
      username,
      ...
    }: {
      programs.ydotool.enable = true;
      users.users.${username}.extraGroups = [config.programs.ydotool.group];
      networking.firewall = rec {
        allowedTCPPortRanges = [
          {
            from = 1714;
            to = 1764;
          }
        ];
        allowedUDPPortRanges = allowedTCPPortRanges;
      };
    };
  };
}
