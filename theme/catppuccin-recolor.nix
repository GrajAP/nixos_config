# Catppuccin ports in the colors of another look: `palette` has the Catppuccin
# names, `text` and `file` swap the Mocha colors inside CSS in every notation
# the ports use.
{
  lib,
  pkgs,
  colors,
  look,
}: let
  mocha = {
    rosewater = "f5e0dc";
    flamingo = "f2cdcd";
    pink = "f5c2e7";
    mauve = "cba6f7";
    red = "f38ba8";
    maroon = "eba0ac";
    peach = "fab387";
    yellow = "f9e2af";
    green = "a6e3a1";
    teal = "94e2d5";
    sky = "89dceb";
    sapphire = "74c7ec";
    blue = "89b4fa";
    lavender = "b4befe";
    text = "cdd6f4";
    subtext1 = "bac2de";
    subtext0 = "a6adc8";
    overlay2 = "9399b2";
    overlay1 = "7f849c";
    overlay0 = "6c7086";
    surface2 = "585b70";
    surface1 = "45475a";
    surface0 = "313244";
    base = "1e1e2e";
    mantle = "181825";
    crust = "11111b";
  };
  names = builtins.attrNames mocha;

  palette =
    import ./catppuccin-map.nix {inherit lib colors;}
    // {
      # Sidebars continue the bar.
      mantle = look.shell;
      crust = look.shell;
    };
  # Blue is the accent in the CSS files.
  cssPalette = lib.mapAttrs (_: lib.removePrefix "#") (palette // {blue = colors.base0D;});

  notations = hex: let
    rgb = map (at: toString (lib.fromHexString (builtins.substring at 2 hex))) [0 2 4];
  in
    [hex (lib.toUpper hex)] ++ map (separator: lib.concatStringsSep separator rgb) [", " "," " "];

  text =
    builtins.replaceStrings
    (lib.concatMap (name: notations mocha.${name}) names)
    (lib.concatMap (name: notations cssPalette.${name}) names);
  templateText = path:
    builtins.replaceStrings (map (name: "@${name}@") names) (map (name: palette.${name}) names)
    (builtins.readFile path);
in {
  inherit palette text templateText;
  accent = colors.base0D;
  # Own styles, with the palette names as @placeholders@.
  template = path: pkgs.writeText (baseNameOf path) (templateText path);
  file = path: pkgs.writeText (baseNameOf path) (text (builtins.readFile path));
}
