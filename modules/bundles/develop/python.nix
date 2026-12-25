{
  config.flake.modules.nixos.python = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [python3];
  };
}
