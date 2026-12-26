{
  flake.bundles.admin-tools = {
    # NixOS side: `homeManager` is the home-manager-in-nixos wiring, `zsh` the shell.
    nixos = ["homeManager" "zsh"];
    # `stylix` is needed by the tmux theme (old HM self-module pulled it in).
    homeManager = ["homeManager" "neovim" "zsh" "tmux" "stylix"];
  };
}
