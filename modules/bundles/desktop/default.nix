{
  flake.bundles.desktop = {
    nixos = [
      "accounts-daemon"
      "bluetooth"
      "flash-drive"
      "fonts"
      "greeter"
      "libinput"
      "kde-connect"
      "plymouth"
      "power-management"
      "rtkit"
      "stylix"
      "xwayland"
      "sound"
      # "desktop"
    ];
    homeManager = [
      "desktop"
      "account-logo"
      "clipboard"
      "cursor"
      "flash-drive"
      "libinput"
      "kde-connect"
      "notifications"
      "stylix"
      "video-player"
      "xdg"
      "xwayland"
      "files"
      "browser"
    ];
  };
}
