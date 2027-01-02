{
  config,
  lib,
  pkgs,
  breaks,
  calendarHeader,
  fleet,
  lean,
  look,
  ...
}: let
  inherit (look) framed;
  colors = config.lib.stylix.colors.withHashtag;
  calendarPython = pkgs.python3.withPackages (pythonPackages: [
    pythonPackages.icalendar
    pythonPackages.recurring-ical-events
  ]);
  weatherQuery = pkgs.writeShellApplication {
    name = "quickshell-weather-query";
    runtimeInputs = with pkgs; [python3];
    text = builtins.readFile ./scripts/weather-query.sh;
  };
  codexUsageQuery = pkgs.writeShellApplication {
    name = "quickshell-codex-usage";
    runtimeInputs = with pkgs; [
      bash
      coreutils
      findutils
      gawk
      gnugrep
      jq
      ripgrep
    ];
    text = builtins.readFile ./scripts/codex-usage-query.sh;
  };
  workspaceStateQuery = pkgs.writeShellApplication {
    name = "quickshell-workspace-state";
    runtimeInputs = with pkgs; [
      hyprland
      jq
    ];
    text = ''
      jq -n \
        --slurpfile workspaces <(hyprctl -j workspaces) \
        --slurpfile clients <(hyprctl -j clients) \
        '{workspaces: $workspaces[0], clients: $clients[0]}'
    '';
  };
  calendarTool = pkgs.writeShellApplication {
    name = "quickshell-calendar";
    runtimeInputs = with pkgs; [
      calendarPython
      xdg-utils
    ];
    text = builtins.readFile ./scripts/calendar.sh;
  };
  clipboardTool = pkgs.writeShellApplication {
    name = "quickshell-clipboard";
    runtimeInputs = with pkgs; [
      cliphist
      coreutils
      libnotify
      python3
      wl-clipboard
    ];
    text = builtins.readFile ./scripts/clipboard.sh;
  };
  dndToggleTool = pkgs.writeShellApplication {
    name = "quickshell-dnd-toggle";
    runtimeInputs = with pkgs; [
      coreutils
      libnotify
    ];
    text = builtins.readFile ./scripts/dnd-toggle;
  };
  katanaSwitchTool = pkgs.writeShellScriptBin "katana-switch" (builtins.readFile ../../scripts/katana-switch);
  screenshotTool = pkgs.writeShellApplication {
    name = "quickshell-screenshot";
    runtimeInputs = with pkgs; [
      coreutils
      grim
      libnotify
      procps
      (python3.withPackages (pythonPackages:
        with pythonPackages; [
          pillow
        ]))
      slurp
      wl-clipboard
    ];
    text = builtins.readFile ./scripts/screenshot.sh;
  };
  voiceTool = pkgs.writeShellApplication {
    name = "quickshell-voice";
    runtimeInputs = with pkgs; [
      coreutils
      libnotify
    ];
    text = builtins.readFile ./scripts/voice.sh;
  };
  shutdownTimerTool = pkgs.writeShellApplication {
    name = "quickshell-shutdown-timer";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      libnotify
      pipewire
      systemd
    ];
    text =
      builtins.replaceStrings
      ["@alarmSound@" "@breakSound@"]
      [
        "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
        "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/complete.oga"
      ]
      (builtins.readFile ./scripts/shutdown-timer.sh);
  };
  nightLightTool = pkgs.writeShellApplication {
    name = "night-light";
    runtimeInputs = with pkgs; [
      coreutils
      hyprland
      hyprsunset
      procps
      python3
      systemd
    ];
    text = builtins.readFile ./scripts/night-light.sh;
  };
  spotifyPickerScript = pkgs.writeText "quickshell-spotify-picker.mjs" (
    builtins.readFile ./scripts/spotify-picker.mjs
  );
  spotifyPickerTool = pkgs.writeShellApplication {
    name = "quickshell-spotify-picker";
    runtimeInputs = with pkgs; [
      nodejs
      xdg-utils
    ];
    text = ''
      exec node ${spotifyPickerScript} "$@"
    '';
  };
  kanataStatusMonitor = pkgs.writeShellApplication {
    name = "quickshell-kanata-status-monitor";
    runtimeInputs = [pkgs.dbus];
    text = ''
      exec dbus-monitor --system \
        "type='signal',path='/org/freedesktop/systemd1/unit/kanata_2dinternalKeyboard_2eservice',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged'"
    '';
  };
  spotifyLauncher = pkgs.writeShellApplication {
    name = "spotify";
    runtimeInputs = with pkgs; [
      coreutils
      hyprland
      jq
      playerctl
      uwsm
    ];
    text = ''
      set -euo pipefail
      requested_uri="''${1:-}"

      spotify_client_exists() {
        hyprctl clients -j \
          | jq -e 'any(.[]; ((.class // "") | ascii_downcase) == "spotify")' \
          >/dev/null
      }

      if ! spotify_client_exists; then
        # Chromium can leave these links behind after a forced Spotify exit.
        # Remove them only when their recorded process no longer exists.
        cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/spotify"
        singleton_lock="$(readlink "$cache_dir/SingletonLock" 2>/dev/null || true)"
        singleton_pid="''${singleton_lock##*-}"
        if [[ "$singleton_pid" =~ ^[0-9]+$ ]] && ! kill -0 "$singleton_pid" 2>/dev/null; then
          singleton_socket="$(readlink "$cache_dir/SingletonSocket" 2>/dev/null || true)"
          rm -f "$cache_dir/SingletonCookie" "$cache_dir/SingletonLock" "$cache_dir/SingletonSocket"
          case "$singleton_socket" in
            /tmp/.org.chromium.Chromium.*/SingletonSocket)
              rm -rf "''${singleton_socket%/*}"
              ;;
          esac
        fi

        uwsm app \
          -t service \
          -a spotify \
          -S both \
          -- /run/current-system/sw/bin/spotify "$@"
      fi

      for _ in $(seq 1 30); do
        spotify_client_exists && break
        sleep 0.25
      done

      spotify_client_exists || exit 1

      if [[ -n "$requested_uri" ]]; then
        playerctl --player=spotify open "$requested_uri" >/dev/null 2>&1 || true
      fi

      visible_monitor="$(
        hyprctl monitors -j \
          | jq -r '.[] | select((.specialWorkspace.name // "") == "special:tools") | .name' \
          | head -n1
      )"

      if [[ -z "$visible_monitor" ]]; then
        toggle-special-workspace tools
      else
        hyprctl dispatch "hl.dsp.focus({ monitor = \"$visible_monitor\" })" >/dev/null
      fi

      spotify_addr="$(hyprctl clients -j | jq -r '[.[] | select(.class == "Spotify" or .class == "spotify")][0].address // empty')"
      if [[ -n "$spotify_addr" ]]; then
        hyprctl dispatch "hl.dsp.focus({ window = \"address:$spotify_addr\" })" >/dev/null
      fi
    '';
  };
  quickshellIpc = pkgs.writeShellApplication {
    name = "quickshell-ipc";
    runtimeInputs = with pkgs; [
      coreutils
      procps
      quickshell
      systemd
    ];
    text = builtins.readFile ./scripts/quickshell-ipc.sh;
  };
  keybinds = import ../hyprland/keybinds.nix {
    inherit config lib lean;
    ipc = "${quickshellIpc}/bin/quickshell-ipc";
  };
  shellConfig = pkgs.replaceVars ./shell.qml {
    weatherQuery = "${weatherQuery}/bin/quickshell-weather-query";
    codexUsageQuery = "${codexUsageQuery}/bin/quickshell-codex-usage";
    calendarQuery = "${calendarTool}/bin/quickshell-calendar";
    calendarTask = "${calendarTool}/bin/quickshell-calendar";
    clipboardTool = "${clipboardTool}/bin/quickshell-clipboard";
    katanaSwitchTool = "${katanaSwitchTool}/bin/katana-switch";
    dndToggleTool = "${dndToggleTool}/bin/quickshell-dnd-toggle";
    kanataStatusMonitor = "${kanataStatusMonitor}/bin/quickshell-kanata-status-monitor";
    screenshotTool = "${screenshotTool}/bin/quickshell-screenshot";
    voiceTool = "${voiceTool}/bin/quickshell-voice";
    shutdownTimerTool = "${shutdownTimerTool}/bin/quickshell-shutdown-timer";
    nightLightTool = lib.getExe nightLightTool;
    nightLightDefault = toString fleet.nightLight.night;
    breaksEnabled =
      if breaks
      then "true"
      else "false";
    calendarHeader =
      if calendarHeader
      then "true"
      else "false";
    lean =
      if lean
      then "true"
      else "false";
    keybindHelp = builtins.toJSON keybinds.help;
    primaryMonitor = builtins.toJSON fleet.monitors.primary;
  };
  launcherWindowConfig = pkgs.replaceVars ./LauncherWindow.qml {
    uwsm = lib.getExe pkgs.uwsm;
  };
  mediaWidgetConfig = pkgs.replaceVars ./MediaWidget.qml {
    spotifyLauncher = "${spotifyLauncher}/bin/spotify";
    spotifyPickerTool = "${spotifyPickerTool}/bin/quickshell-spotify-picker";
  };
  workspaceStateConfig = pkgs.replaceVars ./WorkspaceState.qml {
    workspaceStateQuery = "${workspaceStateQuery}/bin/quickshell-workspace-state";
  };
  themeConfig = pkgs.writeText "Theme.qml" ''
    pragma Singleton
    import QtQuick

    QtObject {
      readonly property color background: "${look.shell or colors.base00}"
      readonly property color panel: background
      readonly property color surface: "${
      if framed
      then colors.base01
      else colors.base02
    }"
      readonly property color surfaceAlt: "${colors.base01}"
      readonly property color border: "${
      if framed
      then colors.base02
      else colors.base03
    }"
      readonly property color text: "${colors.base05}"
      readonly property color muted: "${colors.base04}"
      readonly property color accent: "${colors.base0D}"
      readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
      readonly property color danger: "${colors.base08}"
      readonly property color success: "${colors.base0B}"
      readonly property color warning: "${colors.base0A}"

      // Framed look: the bar continues as a frame around the screen and panels
      // are attached to it. Off means floating panels with a border.
      readonly property bool framed: ${lib.boolToString framed}
      readonly property int barWidth: 44
      readonly property int frameWidth: framed ? 8 : 0
      readonly property int frameRadius: framed ? 20 : 0
      readonly property color barIcon: framed ? muted : text

      readonly property int radiusXs: 7
      readonly property int radiusSm: 9
      readonly property int radiusMd: 12
      readonly property int radiusLg: 16
      readonly property int radiusXl: 22

      readonly property int gapXs: 4
      readonly property int gapSm: 8
      readonly property int gapMd: 12
      readonly property int gapLg: 18

      readonly property int padSm: 12
      readonly property int padMd: 16
      readonly property int padLg: 18

      readonly property int motionFast: 120
      readonly property int motionMedium: 180
      readonly property int motionPanel: 260
      readonly property int motionModal: 300

      readonly property string fontSans: "Lexend"
      readonly property string fontMono: framed ? fontSans : "Maple Mono NF"
      readonly property string fontIcon: "JetBrainsMono Nerd Font"
      readonly property string font: framed ? fontSans : fontIcon
    }
  '';
  qmldirConfig = pkgs.writeText "qmldir" ''
    singleton Theme 1.0 Theme.qml
    singleton WorkspaceState 1.0 WorkspaceState.qml
    AudioWidget 1.0 AudioWidget.qml
    Bar 1.0 Bar.qml
    NotificationHistoryWindow 1.0 NotificationHistoryWindow.qml
    NotificationPopup 1.0 NotificationPopup.qml
    OsdWindow 1.0 OsdWindow.qml
    ToolStatusWindow 1.0 ToolStatusWindow.qml
    WidgetWindow 1.0 WidgetWindow.qml
    BarWorkspaceList 1.0 BarWorkspaceList.qml
    BatteryWidget 1.0 BatteryWidget.qml
    CalendarWidget 1.0 CalendarWidget.qml
    ClipboardWidget 1.0 ClipboardWidget.qml
    CodexUsageWindow 1.0 CodexUsageWindow.qml
    KeybindHelpWindow 1.0 KeybindHelpWindow.qml
    LauncherWindow 1.0 LauncherWindow.qml
    MediaWidget 1.0 MediaWidget.qml
    NightLightWidget 1.0 NightLightWidget.qml
    NotificationCenter 1.0 NotificationCenter.qml
    PanelSkin 1.0 PanelSkin.qml
    PowerMenuWindow 1.0 PowerMenuWindow.qml
    ScreenFrame 1.0 ScreenFrame.qml
    ShutdownWidget 1.0 ShutdownWidget.qml
    ToolsWidget 1.0 ToolsWidget.qml
    TrayWidget 1.0 TrayWidget.qml
    WeatherWidget 1.0 WeatherWidget.qml
  '';
  codexIcon = pkgs.writeText "codex.svg" (
    builtins.replaceStrings
    ["fill=\"#fff\"" "fill=\"url(#codex-gradient)\""]
    ["fill=\"none\"" "fill=\"${colors.base05}\""]
    (builtins.readFile ./assets/codex.svg)
  );
  codexIconAccent = pkgs.writeText "codex-accent.svg" (
    builtins.replaceStrings
    ["fill=\"#fff\"" "fill=\"url(#codex-gradient)\""]
    ["fill=\"none\"" "fill=\"${colors.base0D}\""]
    (builtins.readFile ./assets/codex.svg)
  );
  quickshellAssets = pkgs.linkFarm "quickshell-assets" [
    {
      name = "codex.svg";
      path = codexIcon;
    }
    {
      name = "codex-accent.svg";
      path = codexIconAccent;
    }
  ];
  quickshellConfig = pkgs.linkFarm "quickshell-config" [
    {
      name = "shell.qml";
      path = shellConfig;
    }
    {
      name = "Theme.qml";
      path = themeConfig;
    }
    {
      name = "AudioWidget.qml";
      path = ./AudioWidget.qml;
    }
    {
      name = "Bar.qml";
      path = ./Bar.qml;
    }
    {
      name = "NotificationHistoryWindow.qml";
      path = ./NotificationHistoryWindow.qml;
    }
    {
      name = "NotificationPopup.qml";
      path = ./NotificationPopup.qml;
    }
    {
      name = "OsdWindow.qml";
      path = ./OsdWindow.qml;
    }
    {
      name = "ToolStatusWindow.qml";
      path = ./ToolStatusWindow.qml;
    }
    {
      name = "WidgetWindow.qml";
      path = ./WidgetWindow.qml;
    }
    {
      name = "BarWorkspaceList.qml";
      path = ./BarWorkspaceList.qml;
    }
    {
      name = "NightLightWidget.qml";
      path = ./NightLightWidget.qml;
    }
    {
      name = "BatteryWidget.qml";
      path = ./BatteryWidget.qml;
    }
    {
      name = "CalendarWidget.qml";
      path = ./CalendarWidget.qml;
    }
    {
      name = "ClipboardWidget.qml";
      path = ./ClipboardWidget.qml;
    }
    {
      name = "CodexUsageWindow.qml";
      path = ./CodexUsageWindow.qml;
    }
    {
      name = "KeybindHelpWindow.qml";
      path = ./KeybindHelpWindow.qml;
    }
    {
      name = "LauncherWindow.qml";
      path = launcherWindowConfig;
    }
    {
      name = "MediaWidget.qml";
      path = mediaWidgetConfig;
    }
    {
      name = "NotificationCenter.qml";
      path = ./NotificationCenter.qml;
    }
    {
      name = "PanelSkin.qml";
      path = ./PanelSkin.qml;
    }
    {
      name = "ScreenFrame.qml";
      path = ./ScreenFrame.qml;
    }
    {
      name = "PowerMenuWindow.qml";
      path = ./PowerMenuWindow.qml;
    }
    {
      name = "ShutdownWidget.qml";
      path = ./ShutdownWidget.qml;
    }
    {
      name = "ToolsWidget.qml";
      path = ./ToolsWidget.qml;
    }
    {
      name = "TrayWidget.qml";
      path = ./TrayWidget.qml;
    }
    {
      name = "WeatherWidget.qml";
      path = ./WeatherWidget.qml;
    }
    {
      name = "WorkspaceState.qml";
      path = workspaceStateConfig;
    }
    {
      name = "assets";
      path = quickshellAssets;
    }
    {
      name = "qmldir";
      path = qmldirConfig;
    }
  ];
in {
  home.packages =
    [
      pkgs.quickshell
      quickshellIpc
    ]
    ++ lib.optionals (!lean) [
      spotifyLauncher
      spotifyPickerTool
    ];

  xdg.desktopEntries.spotify = lib.mkIf (!lean) {
    name = "Spotify";
    genericName = "Music Player";
    comment = "Listen to music and podcasts";
    exec = "${spotifyLauncher}/bin/spotify %U";
    icon = "spotify-client";
    terminal = false;
    type = "Application";
    categories = ["Audio" "Music" "Player" "AudioVideo"];
    mimeType = ["x-scheme-handler/spotify"];
    settings.StartupWMClass = "spotify";
  };

  xdg.configFile = {
    "quickshell/shell.qml".source = shellConfig;
    "quickshell/Theme.qml".source = themeConfig;
    "quickshell/AudioWidget.qml".source = ./AudioWidget.qml;
    "quickshell/BarWorkspaceList.qml".source = ./BarWorkspaceList.qml;
    "quickshell/BatteryWidget.qml".source = ./BatteryWidget.qml;
    "quickshell/CalendarWidget.qml".source = ./CalendarWidget.qml;
    "quickshell/ClipboardWidget.qml".source = ./ClipboardWidget.qml;
    "quickshell/CodexUsageWindow.qml".source = ./CodexUsageWindow.qml;
    "quickshell/KeybindHelpWindow.qml".source = ./KeybindHelpWindow.qml;
    "quickshell/LauncherWindow.qml".source = launcherWindowConfig;
    "quickshell/MediaWidget.qml".source = mediaWidgetConfig;
    "quickshell/NightLightWidget.qml".source = ./NightLightWidget.qml;
    "quickshell/NotificationCenter.qml".source = ./NotificationCenter.qml;
    "quickshell/PanelSkin.qml".source = ./PanelSkin.qml;
    "quickshell/ScreenFrame.qml".source = ./ScreenFrame.qml;
    "quickshell/PowerMenuWindow.qml".source = ./PowerMenuWindow.qml;
    "quickshell/ShutdownWidget.qml".source = ./ShutdownWidget.qml;
    "quickshell/ToolsWidget.qml".source = ./ToolsWidget.qml;
    "quickshell/TrayWidget.qml".source = ./TrayWidget.qml;
    "quickshell/WeatherWidget.qml".source = ./WeatherWidget.qml;
    "quickshell/WorkspaceState.qml".source = workspaceStateConfig;
    "quickshell/assets".source = quickshellAssets;
    "quickshell/qmldir".source = qmldirConfig;
  };

  # Drives hyprsunset directly via IPC so slider changes apply without restarts
  # or wlr-gamma-control lock conflicts.
  systemd.user.services.hyprsunset = {
    Unit.StartLimitIntervalSec = 0;
    Service = {
      ExecStart = lib.mkForce (
        "${lib.getExe nightLightTool} run ${toString fleet.nightLight.day} ${toString fleet.nightLight.night} 52 21"
        + lib.optionalString (look ? nightWallpaper) " ${look.wallpaper} ${look.nightWallpaper}"
      );
      Restart = lib.mkForce "on-failure";
      RestartSec = lib.mkForce 5;
    };
  };

  systemd.user.services.quickshell = {
    Unit = {
      Description = "Quickshell desktop shell";
      After = ["graphical-session.target"];
      PartOf = ["graphical-session.target"];
    };
    Service = {
      ExecStart = "${pkgs.quickshell}/bin/qs -p ${quickshellConfig}";
      Restart = "on-failure";
      RestartSec = 2;
      Environment = ["QS_NO_RELOAD_POPUP=1"];
      # dell gives this slice more CPU and protects its memory (hosts/dell).
      Slice = lib.mkIf fleet.laptop "session.slice";
    };
    Install.WantedBy = ["graphical-session.target"];
  };
}
