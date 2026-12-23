{
  pkgs,
  lib,
  heavy,
  lean,
  ...
}: {
  home.packages = with pkgs;
    [
      udev
      nemo
      rnnoise-plugin
      rnnoise

      # AI coding harnesses
      aider-chat
      claude-code

      # Hyprland's Home Manager package places its portal descriptor in the
      # user profile, which takes precedence over the system portal directory.
      # Keep GTK's descriptor beside it so file chooser requests can be routed.
      xdg-desktop-portal-gtk
    ]
    ++ lib.optionals (!lean) [
      easyeffects
      solaar
    ]
    ++ lib.optionals heavy [
      krita
      zed-editor
    ];
}
