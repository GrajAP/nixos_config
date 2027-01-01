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

  shared = import ../../../theme/framed-lock.nix {
    inherit look pkgs;
    inherit (config.stylix) image;
    accent = "#${colors.base0D}";
  };

  clock = pkgs.writeShellApplication {
    name = "lock-clock";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      steps=(${lib.escapeShellArgs shared.clockColors})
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
        path = "${shared.background}";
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
