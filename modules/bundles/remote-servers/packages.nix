{
  config.flake.modules.nixos.remote-servers-packages = {
    pkgs,
    lib,
    ...
  }: {
    environment.systemPackages = map lib.lowPrio (with pkgs; [
      curl
      gitMinimal
    ]);
  };
}
