{
  pkgs,
  lib,
  config,
  ...
}: {
  imports = [./fonts.nix ./kanata.nix ./pipewire.nix ./services.nix];
  environment.etc."greetd/environments".text = ''
    Hyprland (UWSM)
  '';

  environment = {
    # Mesa 26.3.1 on Polaris (grajpap RX 580) returns AMD modifier 0x02000001d0d80400,
    # whose signed 32-bit EGLint check crashes Chromium/Electron GPU processes on Wayland.
    sessionVariables.NIXOS_OZONE_WL = lib.mkIf (config.networking.hostName != "grajpap") "1";
    variables = {
      _JAVA_AWT_WM_NONEREPARENTING = "1";
      GDK_BACKEND = "wayland,x11";
      ANKI_WAYLAND = "1";
      DIRENV_LOG_FORMAT = "";
      QT_AUTO_SCREEN_SCALE_FACTOR = "1";
      QT_QPA_PLATFORM = "wayland;xcb";
      QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
      MOZ_ENABLE_WAYLAND = "1";
      XDG_SESSION_TYPE = "wayland";
      SDL_VIDEODRIVER = "wayland";
      CLUTTER_BACKEND = "wayland";
    };
  };
  xdg.portal = {
    enable = true;
    config.common.default = ["hyprland" "gtk"];
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
      xdg-desktop-portal-hyprland
    ];
  };
  programs.hyprland = {
    enable = true;
    package = pkgs.hyprland;
    withUWSM = true;
  };
}
