{
  flake.bundles.remote-servers = let
    prefix-with = prefix: items: map (item: "${prefix}-${item}") items;
  in {
    nixos = prefix-with "remote-servers" ["network" "disko" "boot" "ssh" "packages" "security" "misc-to-remove"];
  };
}
