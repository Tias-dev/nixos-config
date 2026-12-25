{
  flake.bundles.base = {
    nixos = ["garbage-collector" "hardware" "polkit" "sops" "timezone" "user" "network"];
    homeManager = ["sops"];
  };
}
