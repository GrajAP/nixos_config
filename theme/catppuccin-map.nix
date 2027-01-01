# Catppuccin color names mapped to the Stylix palette, for things that only
# exist as Catppuccin ports. `colors` is `config.lib.stylix.colors.withHashtag`.
{
  lib,
  colors,
}:
with colors;
let
  # Base16 has one gray between the surfaces and the text, Catppuccin has six.
  mix = from: to: percent: let
    channel = color: at: lib.fromHexString (builtins.substring at 2 color);
    hex = at: let
      value = (channel from at * (100 - percent) + channel to at * percent) / 100;
    in
      lib.optionalString (value < 16) "0" + lib.toLower (lib.toHexString value);
  in "#${hex 1}${hex 3}${hex 5}";
in {
  rosewater = base06;
  flamingo = base0F;
  pink = base0E;
  mauve = base0E;
  red = base08;
  maroon = base08;
  peach = base0D;
  yellow = base0A;
  green = base0B;
  teal = base0C;
  sky = base0C;
  sapphire = base09;
  blue = base09;
  lavender = base0D;
  text = base05;
  subtext1 = mix base04 base05 50;
  subtext0 = base04;
  overlay2 = mix base03 base04 50;
  overlay1 = base03;
  overlay0 = mix base02 base03 65;
  surface2 = mix base02 base03 30;
  surface1 = base02;
  surface0 = base01;
  base = base00;
  mantle = base00;
  crust = base00;
}
