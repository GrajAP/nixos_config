{
  config,
  lib,
  look,
  pkgs,
  ...
}: let
  hasDayNight = look ? nightWallpaper;
  inherit (config.lib.stylix) colors;
  footNightWrapper = pkgs.writeShellScript "foot" ''
    mode=dark
    if [ "$(cat "''${XDG_STATE_HOME:-$HOME/.local/state}/night-light/mode" 2>/dev/null || true)" = day ]; then
      mode=light
    fi
    exec ${pkgs.foot}/bin/foot --override="main.initial-color-theme=$mode" "$@"
  '';
  footWithNightSync = pkgs.symlinkJoin {
    name = "foot-night-sync";
    paths = [pkgs.foot];
    postBuild = ''
      rm "$out/bin/foot"
      ln -s ${footNightWrapper} "$out/bin/foot"
    '';
  };
in {
  programs.foot = {
    enable = true;
    package =
      if hasDayNight
      then footWithNightSync
      else pkgs.foot;
    server.enable = false;
    settings = {
      main = {
        app-id = "foot";
        title = "foot";
        locked-title = "no";
        term = "xterm-256color";
        vertical-letter-offset = "0";
        # Framed: the gaps are wider, and half a screen still has to fit the 80
        # columns btop asks for.
        pad =
          if look.framed
          then "8x18 center"
          else "12x21 center";
        resize-delay-ms = 100;
        selection-target = "primary";
        box-drawings-uses-font-glyphs = "no";
        dpi-aware = "no";
        bold-text-in-bright = "no";
        word-delimiters = ",│`|:\"'()[]{}<>";
      };
      # base0D carries the orange accent there. Programs that ask for blue get
      # the real one. With day/night sync, colors-dark is night and colors-light
      # holds the more opaque daytime variant.
      colors-dark = lib.mkIf look.framed (
        {
          # foot has to ask for blur itself, or Hyprland leaves it out.
          blur = "yes";
          regular4 = lib.mkForce colors.base09;
          bright4 = lib.mkForce colors.base09;
        }
        // lib.optionalAttrs hasDayNight {
          alpha = lib.mkForce look.nightTerminalOpacity;
          background = lib.mkForce (lib.removePrefix "#" look.nightBackground);
        }
      );
      colors-light = lib.mkIf hasDayNight {
        blur = "yes";
        alpha = look.dayTerminalOpacity;
        dim-blend-towards = "black";
        background = colors.base00;
        foreground = colors.base05;
        regular0 = colors.base00;
        regular1 = colors.base08;
        regular2 = colors.base0B;
        regular3 = colors.base0A;
        regular4 = colors.base09;
        regular5 = colors.base0E;
        regular6 = colors.base0C;
        regular7 = colors.base05;
        bright0 = colors.base03;
        bright1 = colors.base08;
        bright2 = colors.base0B;
        bright3 = colors.base0A;
        bright4 = colors.base09;
        bright5 = colors.base0E;
        bright6 = colors.base0C;
        bright7 = colors.base07;
        "16" = colors.base09;
        "17" = colors.base0F;
        "18" = colors.base01;
        "19" = colors.base02;
        "20" = colors.base04;
        "21" = colors.base06;
      };
      cursor = {
        style = "beam";
        beam-thickness = 2;
      };
      scrollback = {
        lines = 10000;
        multiplier = 3;
      };

      bell = {
        urgent = "yes";
        notify = "yes";
        command = "${pkgs.libnotify}/bin/notify-send 'bell'";
        command-focused = "no";
      };
      url = {
        launch = "xdg-open \${url}";
        label-letters = "sadfjklewcmpgh";
        osc8-underline = "url-mode";
      };
      mouse = {
        hide-when-typing = "yes";
      };
      key-bindings = {
        show-urls-launch = "Control+Shift+u";
        unicode-input = "Control+Shift+i";
      };

      search-bindings = {
        cursor-home = "Control+A";
      };
      mouse-bindings = {
        selection-override-modifiers = "Shift";
        primary-paste = "BTN_MIDDLE";
        select-begin = "BTN_LEFT";
        select-begin-block = "Control+BTN_LEFT";
        select-extend = "BTN_RIGHT";
        select-extend-character-wise = "Control+BTN_RIGHT";
        select-word = "BTN_LEFT-2";
        select-word-whitespace = "Control+BTN_LEFT-2";
        #select-row = "BTN_LEFT-3";
      };
    };
  };
}
