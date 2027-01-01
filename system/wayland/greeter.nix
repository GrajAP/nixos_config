# Graphical login for the framed look: the lock screen, drawn by Quickshell in
# the cage kiosk compositor. Other looks keep tuigreet from services.nix.
{
  config,
  lib,
  pkgs,
  ...
}: let
  look = (import ../../theme/looks.nix {inherit pkgs;}).${config.fleet.theme};
  inherit (config.lib.stylix) colors;
  session = ["${pkgs.uwsm}/bin/uwsm" "start" "-e" "-D" "Hyprland" "hyprland.desktop"];

  shared = import ../../theme/framed-lock.nix {
    inherit look pkgs;
    inherit (config.stylix) image;
    accent = "#${colors.base0D}";
  };

  settings = pkgs.writeText "greeter.json" (builtins.toJSON {
    inherit session;
    inherit (shared) background clockColors;
    user = "grajpap";
    locale = config.i18n.extraLocaleSettings.LC_TIME;
    scale = config.fleet.displayScale / 100.0;
    colors = {
      inherit (look) shell;
      accent = "#${colors.base0D}";
      date = "#${colors.base06}";
      error = "#${colors.base08}";
      text = "#${colors.base05}";
    };
  });

  cache = "/var/cache/greeter";

  greeter = pkgs.writeShellApplication {
    name = "framed-greeter";
    runtimeInputs = with pkgs; [cage quickshell tuigreet];
    text = ''
      export GREETER_SETTINGS=${settings}
      export HOME=${cache} XDG_CACHE_HOME=${cache}
      export LANG=C.UTF-8
      export QT_QPA_PLATFORM=wayland QT_WAYLAND_DISABLE_WINDOWDECORATION=1
      export XKB_DEFAULT_LAYOUT=pl
      export XKB_DEFAULT_OPTIONS=${
        if config.fleet.lean
        then "caps:escape"
        else "caps:none"
      }

      # A broken graphical greeter must not lock anyone out.
      cage -s -m last -- quickshell -p ${./greeter} ||
        exec tuigreet --time --remember --asterisks --cmd ${lib.escapeShellArg (lib.escapeShellArgs session)}
    '';
  };
in {
  config = lib.mkIf look.framed {
    services.greetd = {
      useTextGreeter = false;
      settings.default_session.command = lib.getExe greeter;
    };

    # The NixOS default, idle, holds the login screen back for up to 5 s while
    # other boot jobs run. That only keeps boot messages off a text greeter.
    systemd.services.greetd.serviceConfig.Type = lib.mkForce "simple";

    # Compiled QML and shaders, so only the first login screen starts cold.
    systemd.tmpfiles.rules = ["d ${cache} 0700 greeter greeter - -"];
  };
}
