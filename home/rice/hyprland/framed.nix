# Compositor side of the framed look. Quickshell draws the frame itself
# (ScreenFrame.qml), the lock screen is in framed-lock.nix.
{
  config,
  lib,
  look,
  ...
}: let
  inherit (config.lib.stylix) colors;
in {
  wayland.windowManager.hyprland.settings = lib.mkIf look.framed {
    config = {
      general = {
        gaps_in = lib.mkForce 2;
        # 4 px stay free on every side and between windows. The frame takes 8 px,
        # the bar side has none, and the scrolling layout adds gaps_in at the
        # left and right.
        gaps_out = lib.mkForce {
          top = 12;
          right = 2;
          bottom = 12;
          left = 10;
        };
        "col.inactive_border" = lib.mkForce "rgba(${colors.base05}14)";
      };
      decoration = {
        # Concentric with the 20 px inner corners of the frame: 14, the 2 px
        # border and the 4 px gap.
        rounding = lib.mkForce 14;
        # On for the laptop too: xray blurs only the wallpaper, once, and every
        # window reuses that image.
        blur = {
          enabled = lib.mkForce true;
          size = lib.mkForce 7;
          contrast = lib.mkForce 0.9;
          brightness = lib.mkForce 0.7;
        };
        # Not a shadow: a flat backing exactly behind the window, only for Ardia
        # (see the no_shadow rule). Ardia shows pages on a separate surface in a
        # hole of its window, Hyprland rounds that surface too, and the
        # wallpaper showed through the corners.
        shadow = {
          enabled = lib.mkForce true;
          sharp = true;
          range = 0;
          color = lib.mkForce "rgb(${lib.removePrefix "#" look.shell})";
        };
      };
    };
    # The panels slide out of the frame on their own.
    animation = [
      {
        leaf = "layers";
        enabled = false;
      }
    ];
    # Apps that cannot draw a translucent background themselves.
    window_rule = [
      {
        match.class = "(com\\.t3tools\\.T3Code|t3code|obsidian)";
        opacity = "0.94 0.94";
      }
      {
        match.class = "negative:ardia";
        no_shadow = true;
      }
    ];
  };
}
