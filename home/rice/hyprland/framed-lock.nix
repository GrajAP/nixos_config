# Lock screen for the framed look: the wallpaper itself, a huge clock up in the
# fog and a small black pill below the car.
{
  config,
  lib,
  look,
  pkgs,
  ...
}: let
  inherit (config.lib.stylix) colors;
  rgb = color: "rgb(${color})";
  shell = rgb (lib.removePrefix "#" look.shell);

  # Same 8 px frame as on the desktop, drawn for the 1920x1080 panel at scale
  # 1.25. The photo is darkened so the white date stays readable.
  background = pkgs.runCommand "lock-background.png" {nativeBuildInputs = [pkgs.imagemagick];} ''
    magick ${config.stylix.image} -resize 1920x1080^ -gravity center -extent 1920x1080 \
      -fill black -colorize 14 \
      \( -size 1920x1080 xc:"${look.shell}" \
         \( -size 1920x1080 xc:white -fill black -draw "roundrectangle 10,10 1909,1069 25,25" \) \
         -alpha off -compose CopyOpacity -composite \) \
      -compose Over -composite "$out"
  '';

  # hyprlock has no gradients, so each character gets its own step from fog
  # white to the accent.
  clock = pkgs.writeShellApplication {
    name = "lock-clock";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      steps=("#fdeee4" "#fbd8c0" "#f9c8a6" "#f8b385" "#${colors.base0D}")
      now="$(date +%H:%M)"
      for ((i = 0; i < ''${#now}; i++)); do
        printf '<span foreground="%s">%s</span>' "''${steps[i]}" "''${now:i:1}"
      done
    '';
  };
in {
  programs.hyprlock.settings = lib.mkIf look.framed {
    general = {
      hide_cursor = true;
      ignore_empty_input = true;
    };
    background = [
      {
        monitor = "";
        path = "${background}";
        color = shell;
        blur_passes = 0;
      }
    ];
    label = [
      {
        monitor = "";
        text = "cmd[update:1000] ${lib.getExe clock}";
        font_family = "Lexend ExtraBold";
        font_size = 130;
        position = "0, -56";
        halign = "center";
        valign = "top";
      }
      {
        monitor = "";
        text = "cmd[update:60000] date +'%A, %-d %B'";
        color = rgb colors.base06;
        font_family = "Lexend";
        font_size = 18;
        position = "0, -252";
        halign = "center";
        valign = "top";
      }
    ];
    input-field = [
      {
        monitor = "";
        size = "220, 44";
        position = "0, 48";
        halign = "center";
        valign = "bottom";
        rounding = -1;
        outline_thickness = 2;
        dots_center = true;
        dots_size = 0.24;
        dots_spacing = 0.45;
        fade_on_empty = false;
        font_family = "Lexend";
        font_color = rgb colors.base05;
        inner_color = shell;
        outer_color = shell;
        check_color = rgb colors.base0D;
        fail_color = rgb colors.base08;
        placeholder_text = "";
        fail_text = "nope";
      }
    ];
  };
}
