{
  flake.bundles.base = {
    nixos = ["nixos" "garbage-collector" "hardware" "polkit" "sops" "timezone" "user" "network" "unfree"];
    homeManager = ["sops" "homeManager"];
  };
}
