{
  pkgs,
  config,
  lib,
  fleet,
  heavy,
  look,
  ...
}: let
  isCatppuccin = fleet.theme == "catppuccin-mocha";
  catppuccinGtk = pkgs.catppuccin-gtk.override {
    accents = ["blue"];
    size = "standard";
    variant = "mocha";
  };
  t3codeTheme = pkgs.writeTextDir "${fleet.theme}.json" (import ../theme/t3code.nix {
    inherit lib;
    inherit (look) shell;
    stylixColors = config.lib.stylix.colors;
  });
in {
  stylix = {
    enable = true;
    icons = {
      enable = true;
      package = look.icons;
      dark = "Papirus-Dark";
      light = "Papirus-Dark";
    };
  };
  home = {
    pointerCursor = {
      enable = true;
      package = lib.mkForce look.cursor.package;
      name = lib.mkForce look.cursor.name;
      size = lib.mkForce 24;
      gtk.enable = true;
      x11.enable = true;
    };
    packages = [look.cursor.package];
    sessionVariables = {
      XCURSOR_THEME = look.cursor.name;
      XCURSOR_SIZE = "24";
      HYPRCURSOR_THEME = look.cursor.name;
      HYPRCURSOR_SIZE = "24";
    };
  };
  gtk = lib.mkIf isCatppuccin {
    theme = {
      package = lib.mkForce catppuccinGtk;
      name = lib.mkForce "catppuccin-mocha-blue-standard";
    };
    gtk4.theme.name = config.gtk.theme.name;
  };

  # Every desktop host gets T3 Code; the module only supplies packages and
  # timers, the autostart stays with the compositor in home/rice/hyprland.
  t3code = {
    enable = true;
    channel = "nightly";
    vscode = heavy;
    theme = lib.mkIf (!isCatppuccin) (t3codeTheme + "/${fleet.theme}.json");
    # Every nightly is a ~250 MB download, so the laptop looks less often.
    updateInterval = lib.mkIf fleet.laptop "12h";
  };

  # Local gate the T3 Gate browser extension polls.
  t3Gate = {
    enable = true;
    remotes = fleet.t3GateRemotes;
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
