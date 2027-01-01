# Vesktop in the colors of the look. Vesktop owns settings.json, so the theme is
# only added to its list.
{
  config,
  fleet,
  lib,
  look,
  pkgs,
  ...
}: let
  recolored = import ../../theme/catppuccin-recolor.nix {
    inherit lib pkgs look;
    colors = config.lib.stylix.colors.withHashtag;
  };
in
  lib.mkIf (fleet.theme != "catppuccin-mocha") {
    xdg.configFile."vesktop/themes/rice.css".source = import ./discord-css.nix {inherit lib pkgs recolored;};

    home.activation.vesktopTheme = lib.hm.dag.entryAfter ["writeBoundary"] ''
      settings="$HOME/.config/vesktop/settings/settings.json"
      mkdir -p "$(dirname "$settings")"
      [ -s "$settings" ] || echo '{}' > "$settings"
      ${pkgs.jq}/bin/jq '.enabledThemes = ((.enabledThemes // []) + ["rice.css"] | unique)' \
        "$settings" > "$settings.tmp" && mv "$settings.tmp" "$settings"
    '';
  }
