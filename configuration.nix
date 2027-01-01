{
  inputs,
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./system
    ./theme
    # t3-running-count on every desktop host; the browser gate fans out to it.
    ./apps/t3-gate/modules/nixos.nix
  ];

  options.fleet = {
    heavy.enable = lib.mkEnableOption "PC-only heavy extras (gaming, Android Studio, hosting, desktop editors and office)";

    breaks = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether the quickshell break timer runs and is offered in the shutdown
        widget.

        On by default: the timer arms itself on every shell start and rings a
        notification every 30 minutes. That is fine on a gaming PC and nagging on
        a laptop, so dell turns it off.
      '';
    };

    calendarHeader = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether the quickshell calendar page keeps its title bar and date line.

        On by default. dell's panel is 864 logical px tall, where those two rows
        come straight out of the month grid's height and the sixth week row ends
        up below the panel edge.
      '';
    };

    autostart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether the session autostarts any application.

        The applications (signal, ferdium, ardia, kdeconnect, t3code, the
        NetworkManager applet) are delayed systemd user units wanted by
        graphical-session.target. T3 Code has its own switch, t3codeAutostart.
      '';
    };

    lean = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to leave out Spotify, Kanata and the auto-shutdown timer,
        together with their bar buttons, the audio and recording tools (OBS,
        Audacity, EasyEffects, Guitarix, Crosspipe, Calf and Solaar), Docker,
        Java, aider and speech synthesis. Vesktop takes the place of Ferdium.

        dell is a browser and T3 Code terminal, where they only cost memory and
        wakeups. The power button in the bar then opens the power menu.
      '';
    };

    wifiRandomMac = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether NetworkManager sets a random MAC on wifi scans.

        Fine for home wifi, fatal for eduroam: EAP-TTLS authenticates the
        station's hardware address, and a randomized one is rejected before
        any credential is even looked at. dell carries the `eduroam` script
        (home/scripts/eduroam), so it turns this off.
      '';
    };

    laptop = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this desktop is a weak machine on a battery.

        Turns off Hyprland blur and shadows, leaves the backlight alone at login,
        decodes browser video on the GPU, runs Quickshell in session.slice (whose
        weights hosts/dell sets) and looks for T3 Code updates every 12 h.
      '';
    };

    x11Electron = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether Chromium and Electron apps run through XWayland.

        For GPUs whose Wayland path crashes them, see system/wayland.
      '';
    };

    ardiaChannel = lib.mkOption {
      type = lib.types.enum ["stable" "nightly"];
      default = "stable";
      description = "Which pin in apps/ardia this host installs.";
    };

    t3codeAutostart = lib.mkOption {
      type = lib.types.bool;
      default = config.fleet.autostart;
      defaultText = lib.literalExpression "config.fleet.autostart";
      description = "Whether T3 Code starts with the session, also when autostart is off.";
    };

    t3GateRemotes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "SSH hosts that T3 Gate asks for running agents: the other machines of the fleet.";
    };

    nightLight = {
      day = lib.mkOption {
        type = lib.types.ints.positive;
        default = 6200;
        description = "Colour temperature by day, in kelvin.";
      };
      night = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3000;
        description = "Colour temperature by night, in kelvin.";
      };
    };

    monitors = {
      primary = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "DP-1";
        description = "Output of the fixed main monitor. Null on a host without fixed monitors.";
      };
      side = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "DP-2";
        description = "Output of the portrait monitor left of the main one. Special workspaces open there.";
      };
      sideFallback = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "HDMI-A-1";
        description = "Second cable to the same side monitor, used when `side` is not detected.";
      };
    };

    displayScale = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 100;
      description = ''
        Hyprland scale for outputs not matched by an explicit monitor rule,
        as a percentage.

        The PC keeps its two 2560x1440 panels at scale 100 and names them
        explicitly, so this only governs the catch-all fallback. A 14" 1920x1080
        laptop panel is about 141 PPI at scale 100, which is far too dense to
        read, so dell sets a higher value.
      '';
    };

    theme = lib.mkOption {
      type = lib.types.enum ["catppuccin-mocha" "porsche-mist"];
      default = "catppuccin-mocha";
      description = "Desktop color scheme. Lets one host try another theme without changing the rest of the fleet.";
    };
  };

  config = {
    stylix.enableReleaseChecks = false;

    fleet.t3Gate.enable = true;

    home-manager = {
      backupFileExtension = "hm-backup";
      extraSpecialArgs = {
        inherit inputs;
        heavy = config.fleet.heavy.enable;
        inherit (config) fleet;
        look = (import ./theme/looks.nix {inherit pkgs;}).${config.fleet.theme};
        inherit (config.fleet) displayScale breaks calendarHeader autostart lean;
      };
      useGlobalPkgs = true;
      useUserPackages = true;
      users.grajpap = {
        home.stateVersion = "24.11";
        home.enableNixpkgsReleaseCheck = false;
        imports = [
          ./home
        ];
      };
    };
  };
}
