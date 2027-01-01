# Signal and Proton Pass have no theme setting, so their colors are replaced in
# a copy of the package. Only app.asar changes, nothing is compiled again.
{
  lib,
  pkgs,
  recolored,
}: let
  p = recolored.palette;

  repack = package: dir: replacements:
    pkgs.runCommand "${package.name}-recolored" {
      nativeBuildInputs = [pkgs.python3];
      inherit (package) meta;
      json = builtins.toJSON replacements;
      passAsFile = ["json"];
    } ''
      cp -r ${package} "$out"
      chmod -R u+w "$out"
      python3 ${../../system/core/ferdium-patch-asar.py} "$out/share/${dir}/app.asar" "$jsonPath"
      # The launcher and the desktop file name the original.
      grep -rlIF ${package} "$out" | xargs -r sed -i "s|${package}|$out|g"
    '';
in {
  signal = repack pkgs.signal-desktop "signal-desktop" {
    "stylesheets/manifest.css" =
      # Links, before the same blue is darkened for buttons.
      map (start: ["${start}color:#2c6bed" "${start}color:${p.peach}"]) ["{" ";"]
      ++ lib.mapAttrsToList (from: to: [from to]) {
        "#121212" = p.mantle;
        "#1b1b1b" = p.base;
        "#262626" = p.surface0;
        "#2e2e2e" = p.surface0;
        "#343434" = p.surface1;
        "#3b3b3b" = p.surface1;
        "#4a4a4a" = p.surface2;
        "#545454" = p.surface2;
        "#5e5e5e" = p.overlay0;
        "#848484" = p.overlay2;
        "#b9b9b9" = p.subtext0;
        "#c6c6c6" = p.subtext1;
        "#dedede" = p.text;
        "#e9e9e9" = p.text;
        "rgba(46,46,46,.7)" = "${p.surface0}b3";
        # White text sits on this one.
        "#2c6bed" = "color-mix(in srgb,${p.peach} 62%,black)";
        "#6191f3" = p.peach;
        "#406ec9" = p.peach;
        "#f44336" = p.red;
        "#4caf50" = p.green;
      }
      ++ [(recolored.templateText ./signal-recolor.css)];
  };

  protonPass = repack pkgs.proton-pass "proton-pass" {
    ".webpack/renderer/styles/main_window.css" = [(recolored.templateText ./proton-pass-recolor.css)];
  };
}
