{
  flake.modules.homeManager.zsh = {
    config,
    pkgs,
    lib,
    ...
  }: let
    sesh-completions = pkgs.runCommand "sesh-zsh-completion" {} ''
      mkdir -p $out/share/zsh/site-functions
      ${config.programs.sesh.package}/bin/sesh completion zsh > $out/share/zsh/site-functions/_sesh
    '';
  in {
    programs.zsh = let
      zsh-fzf-search = pkgs.fetchFromGitHub {
        owner = "joshskidmore";
        repo = "zsh-fzf-history-search";
        rev = "35df458f7d9478fa88c74af762dcd296cdfd485d";
        hash = "sha256-6UWmfFQ9JVyg653bPQCB5M4jJAJO+V85rU7zP4cs1VI";
      };
      zsh-fzf-tab = pkgs.fetchFromGitHub {
        owner = "Aloxaf";
        repo = "fzf-tab";
        rev = "24105b15714bfec37989ed5c5b6e60f572253019";
        hash = "sha256-YhTSu0P7mFlVx1zBvbT0jNstkamcZHhPYJHKMAHgyuM=";
      };
    in {
      enable = true;
      enableCompletion = true;
      autosuggestion.enable = true;
      oh-my-zsh = {
        enable = true;
        plugins = [
          "git"
          "aliases"
          "alias-finder"
          "docker"
          "docker-compose"
          "kitty"
        ];
        theme = "robbyrussell";
        extraConfig = ''
          zstyle ':omz:plugins:alias-finder' autoload yes # disabled by default
          zstyle ':omz:plugins:alias-finder' longer yes # disabled by default
          zstyle ':omz:plugins:alias-finder' exact yes # disabled by default
          zstyle ':omz:plugins:alias-finder' cheaper yes # disabled by default
        '';
      };
      history = {
        append = true;
        saveNoDups = true;
      };
      shellAliases = {
        nxs = "sudo nixos-rebuild switch --flake ~/nix/#$(hostname)";
        hms = "home-manager switch --flake ~/nix/#$(hostname)";

        vi = "nvim";
        v = "nvim";

        ls = "eza";
        l = "eza -l --time-style=relative";
        lt = "eza -l";
        la = "eza --time-style=relative -a";
        lat = "eza -la";

        spf = "superfile";

        cat = "bat";
        less = "bat";

        top = "btop";
        htop = "btop";
        cd = "z";
      };

      # extra plugins source
      # aka add to the end of .zshrc
      initContent = lib.mkAfter ''
        ZVM_SYSTEM_CLIPBOARD_ENABLED=true
        ZVM_VI_SURROUND_BINDKEY=s-prefix
        export KEYTIMEOUT=1

        source ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh
        function zvm_after_init() {
          # Restore Alt+. in Insert mode
          zvm_bindkey viins '\e.' insert-last-word

          # Optional: Restore Alt+. in Normal mode (appending after cursor)
          function append-last-word() {
            (( ++CURSOR ))
            zle insert-last-word
          }
          zle -N append-last-word
          zvm_bindkey vicmd '\e.' append-last-word
        }

        source ${zsh-fzf-search}/zsh-fzf-history-search.plugin.zsh

        autoload -U compinit; compinit
        source ${zsh-fzf-tab}/fzf-tab.plugin.zsh
      '';
    };
    home.packages = lib.mkIf config.programs.sesh.enable [sesh-completions];
    home.shell.enableZshIntegration = true;
  };

  flake.modules.nixos.zsh = {
    pkgs,
    username,
    ...
  }: {
    environment.pathsToLink = ["/share/zsh"];
    users.users.${username}.shell = pkgs.zsh;
    programs.zsh.enable = true;
  };
}
