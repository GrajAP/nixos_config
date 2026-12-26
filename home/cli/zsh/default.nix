{
  config,
  lib,
  pkgs,
  heavy,
  ...
}: {
  home.sessionVariables = {
    STARSHIP_CACHE = "${config.xdg.cacheHome}/starship";
    MANPAGER = "sh -c 'col -bx | ${lib.getExe pkgs.bat} -l man -p'";
  };
  imports = [./tools.nix];
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    sessionVariables = {
      ZSH_AUTOSUGGEST_USE_ASYNC = "true";
    };
    history = {
      save = 2137;
      size = 2137;
      expireDuplicatesFirst = true;
      ignoreDups = true;
      ignoreSpace = true;
    };

    dirHashes = {
      docs = "$HOME/documents";
      notes = "$HOME/Nextcloud/Notes";
      dots = "/etc/nixos";
      dl = "$HOME/download";
      vids = "$HOME/vids";
      music = "$HOME/music";
      media = "/run/media/$USER";
    };

    shellAliases = import ./aliases.nix {inherit pkgs lib config heavy;};
    initContent = ''
      # Agents write `grep --include=*.ts` unquoted; zsh refused to run it.
      setopt NO_NOMATCH

      if command -v t3code-notify >/dev/null 2>&1; then
        alias t3code=t3code-notify
      fi

      sudo() {
        if [[ -r /proc/self/status ]] && grep -q 'NoNewPrivs:[[:space:]]*1' /proc/self/status 2>/dev/null; then
          if [[ -t 0 && -t 1 ]]; then
            systemd-run --user --quiet --pty --same-dir --collect /run/wrappers/bin/sudo "$@"
          else
            systemd-run --user --quiet --pipe --same-dir --collect /run/wrappers/bin/sudo "$@"
          fi
        else
          command sudo "$@"
        fi
      }
    '';
    plugins = [
      {
        name = "zsh-nix-shell";
        file = "nix-shell.plugin.zsh";
        src = pkgs.fetchFromGitHub {
          owner = "chisui";
          repo = "zsh-nix-shell";
          rev = "v0.7.0";
          sha256 = "149zh2rm59blr2q458a5irkfh82y3dwdich60s9670kl3cl5h2m1";
        };
      }
    ];
  };
}
