# The Catppuccin Discord theme in the colors of another look. It also has shades
# mixed from the palette when it was compiled, those are mixed again here.
{
  lib,
  pkgs,
  recolored,
}: let
  p = recolored.palette;
  accent = lib.removePrefix "#" recolored.accent;
  mix = color: percent: other: "color-mix(in srgb, #${lib.removePrefix "#" color} ${toString percent}%, ${other})";

  shades =
    {
      "#0d0d15" = p.crust;
      "#1c1c2b" = p.base;
      "#2b2b3b" = p.surface0;
      "#343644" = p.surface0;
      "#3a3c4c" = p.surface1;
      "#63677e" = p.overlay0;
      "#969ebe" = p.subtext0;
      "#b077f3" = p.mauve;
      "#ec4674" = p.red;
      "#9de097" = p.green;
      "#f27f9f" = mix p.red 90 "white";
      "#f17497" = mix p.red 90 "black";
      "#ee5d85" = mix p.red 80 "black";
      "#93dd8d" = mix p.green 90 "black";
      "#8ada84" = mix p.green 80 "black";
      # Lines next to threads.
      "#4d638b" = mix accent 50 p.base;
      "#824e62" = mix p.red 50 p.base;
      "#866251" = mix p.peach 50 p.base;
      "#857a65" = mix p.yellow 50 p.base;
      "#5c7a5e" = mix p.green 50 p.base;
      "#6e5c89" = mix p.mauve 50 p.base;
    }
    // lib.mapAttrs (_: percent: mix accent percent "white") {
      "#ebf2fe" = 15;
      "#d2e3fd" = 35;
      "#bad3fc" = 55;
      "#a1c4fb" = 80;
    }
    // lib.mapAttrs (_: percent: mix accent percent "black") {
      "#7dacf9" = 95;
      "#71a4f9" = 92;
      "#649df8" = 88;
      "#5895f8" = 85;
      "#4c8df7" = 80;
      "#4085f7" = 75;
      "#2776f6" = 70;
      "#0f66f5" = 65;
      "#0a5be0" = 60;
      "#0956d4" = 56;
      "#0851c8" = 52;
      "#084cbc" = 48;
      "#0747b0" = 44;
      "#0742a3" = 40;
      "#063d97" = 36;
    };
in
  pkgs.writeText "discord.css" (
    builtins.replaceStrings (builtins.attrNames shades) (builtins.attrValues shades)
    (recolored.text (builtins.readFile ./ferdium-discord-darkmode.css))
    + ''

      /* The purple artwork behind the login form. */
      [class*="characterBackground_"] {
        background: ${p.crust} !important;
      }
      [class*="characterBackground_"] > [class*="artwork_"] {
        display: none !important;
      }
    ''
  )
