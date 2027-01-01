{
  config,
  fleet,
  lib,
  ...
}: {
  xdg.configFile = {
    "nvim/init.lua".source = ./init.lua;
    "nvim/.luarc.json".source = ./.luarc.json;
    "nvim/lazy-lock.json".source = ./lazy-lock.json;
    "nvim/lua".source = ./lua;
    # Recolors the Catppuccin plugin on hosts with another theme. init.lua
    # skips it when the file is missing.
    "nvim/palette.json" = lib.mkIf (fleet.theme != "catppuccin-mocha") {
      text = builtins.toJSON (import ../../../theme/catppuccin-map.nix config.lib.stylix.colors.withHashtag);
    };
  };

  home.file.".vim/undodir/.keep".text = "";
}
