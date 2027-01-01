{
  config,
  fleet,
  lib,
  pkgs,
  ...
}: {
  programs.neovim = {
    enable = true;
    withNodeJs = false;
    withPython3 = false;
    withRuby = false;
    initLua = builtins.readFile ./init.lua;
    plugins = with pkgs.vimPlugins; [
      catppuccin-nvim
      cloak-nvim
      gitsigns-nvim
      mini-nvim
      nvim-lspconfig
      (nvim-treesitter.withPlugins (p:
        with p; [
          bash
          c
          cpp
          css
          diff
          html
          java
          javascript
          json
          latex
          lua
          markdown
          markdown_inline
          matlab
          nix
          python
          qmljs
          rust
          sql
          toml
          tsx
          typescript
          yaml
        ]))
      plenary-nvim
      render-markdown-nvim
      telescope-nvim
      which-key-nvim
      zen-mode-nvim
    ];
  };
  # init.lua sets the colors.
  stylix.targets.neovim.enable = false;

  # Recolors the Catppuccin plugin on hosts with another theme.
  xdg.configFile."nvim/palette.json" = lib.mkIf (fleet.theme != "catppuccin-mocha") {
    text = builtins.toJSON (import ../../../theme/catppuccin-map.nix {
      inherit lib;
      colors = config.lib.stylix.colors.withHashtag;
    });
  };

  home.file.".vim/undodir/.keep".text = "";
}
