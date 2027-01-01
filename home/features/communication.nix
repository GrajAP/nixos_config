{
  config,
  fleet,
  lib,
  look,
  pkgs,
  ...
}: let
  recolor = import ../misc/electron-recolor.nix {
    inherit lib pkgs;
    recolored = import ../../theme/catppuccin-recolor.nix {
      inherit lib pkgs look;
      colors = config.lib.stylix.colors.withHashtag;
    };
  };
in {
  home.packages =
    [pkgs.vesktop]
    ++ (
      if fleet.theme == "catppuccin-mocha"
      then [pkgs.proton-pass pkgs.signal-desktop]
      else [recolor.protonPass recolor.signal]
    );
}
