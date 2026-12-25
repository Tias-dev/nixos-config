{
  flake.bundles.develop = {
    nixos = ["zsh" "python"];
    homeManager = ["cLangs" "nix" "zsh" "direnv" "git" "navi" "neovim" "tmux" "tuxedo"];
  };
}
