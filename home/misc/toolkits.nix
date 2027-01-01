# Gaps Stylix leaves in GTK and Qt apps.
{
  config,
  fleet,
  inputs,
  lib,
  pkgs,
  ...
}: let
  inherit (config.lib.stylix) colors;
  hex = colors.withHashtag;
  template = name: extension:
    colors {
      template = builtins.readFile "${inputs.stylix}/modules/qt/${name}.mustache";
      inherit extension;
    };
in
  lib.mkIf (fleet.theme != "catppuccin-mocha") {
    # GTK4 takes the accent from these variables and stayed blue.
    stylix.targets.gtk.extraCss = ''
      :root {
        --accent-bg-color: ${hex.base0D};
        --accent-fg-color: ${hex.base00};
        --accent-color: ${hex.base0D};
      }
    '';

    # Selected rows were light gray under light text, highlights purple.
    qt.kvantum.themes = lib.mkForce [
      (pkgs.runCommandLocal "base16-kvantum" {} ''
        directory="$out/share/Kvantum/Base16Kvantum"
        mkdir -p "$directory"
        sed 's/^highlight.color=.*/highlight.color=${hex.base0D}/; s/^inactive.highlight.color=.*/inactive.highlight.color=${hex.base02}/' \
          ${template "kvconfig" ".kvconfig"} > "$directory/Base16Kvantum.kvconfig"
        sed -E '/id="itemview-(toggled|pressed)/,/(<\/g>|\/>)/ s/fill:#[0-9a-fA-F]{6}/fill:${hex.base02}/' \
          ${template "kvantum.svg" ".svg"} > "$directory/Base16Kvantum.svg"
      '')
    ];
  }
