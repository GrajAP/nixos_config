{
  config,
  lib,
  look,
  pkgs,
  ...
}: {
  programs.foot = {
    enable = true;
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
      # the real one.
      colors-dark = lib.mkIf look.framed {
        # foot has to ask for blur itself, or Hyprland leaves it out.
        blur = "yes";
        regular4 = lib.mkForce config.lib.stylix.colors.base09;
        bright4 = lib.mkForce config.lib.stylix.colors.base09;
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
