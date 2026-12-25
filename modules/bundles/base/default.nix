{
  flake.bundles.base = {
    nixos = ["garbage-collector" "hardware" "polkit" "sops" "timezone" "user"];
    homeManager = ["sops"];
  };
}
