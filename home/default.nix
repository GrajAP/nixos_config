{
  pkgs,
  config,
  lib,
  hostName,
  heavy,
  ...
}: let
  catppuccinGtk = pkgs.catppuccin-gtk.override {
    accents = ["blue"];
    size = "standard";
    variant = "mocha";
  };
in {
  stylix = {
    enable = true;
    icons = {
      enable = true;
      package = pkgs.catppuccin-papirus-folders;
      dark = "Papirus-Dark";
      light = "Papirus-Dark";
    };
  };
  home = {
    pointerCursor = {
      enable = true;
      package = lib.mkForce pkgs.catppuccin-cursors.mochaBlue;
      name = lib.mkForce "catppuccin-mocha-blue-cursors";
      size = lib.mkForce 24;
      gtk.enable = true;
      x11.enable = true;
    };
    packages = [pkgs.catppuccin-cursors.mochaBlue];
    sessionVariables = {
      XCURSOR_THEME = "catppuccin-mocha-blue-cursors";
      XCURSOR_SIZE = "24";
      HYPRCURSOR_THEME = "catppuccin-mocha-blue-cursors";
      HYPRCURSOR_SIZE = "24";
    };
  };
  gtk.theme = {
    package = lib.mkForce catppuccinGtk;
    name = lib.mkForce "catppuccin-mocha-blue-standard";
  };
  gtk.gtk4.theme.name = config.gtk.theme.name;

  # Every desktop host gets T3 Code; the module only supplies packages and
  # timers, the autostart stays with the compositor in home/rice/hyprland.
  t3code = {
    enable = true;
    channel = "nightly";
    vscode = heavy;
    # Every nightly is a ~250 MB download, so the laptop looks less often.
    updateInterval = lib.mkIf (hostName == "dell") "12h";
  };

  # Local gate the T3 Gate browser extension polls. Each desktop checks the two
  # hosts that are not itself; the heavy PC is grajpap, the other desktop is
  # dellap on the tailnet.
  t3Gate = {
    enable = true;
    remotes =
      if hostName == "dell"
      then ["lenovo-user-ts" "grajpap"]
      else ["lenovo-user-ts" "dellap"];
  };

  imports = [
    # Core package surfaces shared across app, shell, and desktop config
    ./packages.nix
    # CLI tooling and shell UX
    ./cli
    # App-level feature collections (productivity, dev, media, voice, etc.)
    ./features
    # App-specific desktop config and tools
    ./misc
    # Helper scripts and rice config
    ./scripts
    ./rice
    # Fleet-wide AI agent instructions and skills
    ./agents
    # T3 Code desktop app, CLI, notify wrapper and AppImage update timer
    ../apps/t3code/modules/home-manager.nix
    # Local T3 busy gate the browser extension polls
    ../apps/t3-gate/modules/home-manager.nix
  ];
}
