{
  config.flake.modules.homeManager.video-player = {pkgs, ...}: {
    home.packages = with pkgs; [vlc];
  };
}
