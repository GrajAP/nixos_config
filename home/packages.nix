{
  pkgs,
  lib,
  heavy,
  ...
}: {
  home.packages = with pkgs;
    [
      udev
      nemo
      easyeffects
      rnnoise-plugin
      rnnoise
      solaar

      # AI coding harnesses
      aider-chat
      cc-switch
      claude-code

      # Hyprland's Home Manager package places its portal descriptor in the
      # user profile, which takes precedence over the system portal directory.
      # Keep GTK's descriptor beside it so file chooser requests can be routed.
      xdg-desktop-portal-gtk
    ]
    ++ lib.optionals heavy [
      krita
      zed-editor
    ];
}
