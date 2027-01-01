{...}: {
  imports = [
    ./hardware-configuration.nix

    # Shared with the desktops, unlike everything else in here: the unattended
    # fleet update has to be the same code on every host or they drift.
    ../../system/maintenance
    ../../system/agents # agent instructions + skills, without home-manager
    ../../system/mobile/adb.nix # adb + udev for the POCO test phone

    # One concern per file, so a rebuild diff is reviewable at a glance.
    ./modules/boot.nix # kernel, swap, zram, loader, locale
    ./modules/server.nix # headless baseline, journald, oomd
    ./modules/power.nix # TLP, thermald, lid/backlight, CPU mitigations
    ./modules/security.nix # users, sudo, sshd
    ./modules/network.nix # tailscale, avahi, caddy, firewall
    ./modules/dns.nix # systemd-resolved, public upstreams, Tailscale for ts.net only
    ./modules/wifi.nix # BCM43142 driver + PWr eduroam profile
    ./modules/docker.nix # container engine
    ./modules/bespotted.nix # Bespotted API, database, moderation guard, tunnel
    ./modules/nextcloud.nix # calendar, tasks, notes
    ./modules/backup.nix # restic + sqlite-safe snapshotting
    ./modules/monitoring.nix # smartd, alerting
    ./modules/maintenance.nix # nix GC, patch awareness

    ./modules/packages.nix # system + per-user package sets
    ./modules/shell.nix # zsh, starship, aliases
    ./modules/poco-adb.nix # restore POCO ADB TCP after phone reboot
    ./modules/t3-devices.nix # Android SDK tree for T3's device panel (POCO testing)
    ./modules/ardia.nix # headless Ardia browser for agents
    ./modules/agent-screen.nix # private screen per agent session

    # Shared with grajpap: t3 CLI, T3 Connect environment, theme publishing
    ../../apps/t3code/modules/nixos.nix

    # Answers the desktops' T3 Gate over SSH: is a T3 agent running here?
    ../../apps/t3-gate/modules/nixos.nix
  ];

  nix.settings.allowed-users = ["@wheel"];

  services.bespotted = {
    enable = true;
    tunnelId = "c6db6e1a-59ac-4f27-814a-fa796011a85d";
    # app.be-spotted.org, the web app, through the same tunnel.
    web.enable = true;
    web.enforceCsp = true;
    # admin.be-spotted.org, the operator panel, tailnet only.
    admin.enable = true;
    admin.tailnetHttps = "100.110.204.8:8444";
  };

  # Boot with mitigations=off to save watts and clock on this Haswell. The cost:
  # code that runs here, containers included, can read other processes' memory
  # through CPU bugs, on a box with public services. Needs a reboot to apply.
  power.cpuMitigations = false;

  # No home-manager here, so home/agents never gets deployed. Same skills, same
  # AGENTS.md, linked into the home by a oneshot instead.
  #
  # t3Gate is the headless half of T3 Gate: `t3-running-count`, so the desktops
  # can ask this box over SSH whether an agent is running here.
  fleet = {
    agents = {
      enable = true;
      # Agents write Bash. The login shell stays zsh.
      claudeEnv.CLAUDE_CODE_SHELL = "/run/current-system/sw/bin/bash";
    };
    t3Gate.enable = true;
  };

  # Managed memory: Claude Code loads it for every model, also Opus 5.6, which
  # runs without ~/.claude/CLAUDE.md.
  environment.etc."claude-code/CLAUDE.md".source = ./claude-guide.md;

  # Headless T3 Code host: `t3 serve`, `t3 theme` and `t3 connect` for T3
  # Connect. The service env comes from the drop-in `t3 service install` writes
  # under ~/.config/systemd/user; the module's /etc drop-in stays off because
  # /etc/systemd/user is a symlink into the store and environment.etc cannot
  # create anything beneath it.
  t3code = {
    enable = true;
    serviceDropIn = false;
  };

  # Daily rebuild of what is checked out. Headless, so there is nobody's session to
  # protect and the update is switched in rather than left for the next boot.
  fleet.autoRebuild = {
    enable = true;
    onCalendar = "*-*-* 04:40:00";
    randomizedDelaySec = "20min";
    mode = "switch";
    # Not pulled here: grajpap holds a GitHub token, so a pull at night would turn
    # any push to main into root on this box. Deploy with:
    #   ssh lenovo-user-ts 'cd /etc/nixos && git pull --ff-only && sudo nixos-rebuild switch --flake path:/etc/nixos#lenovo'
    pull = false;
    # The PC updates the other inputs, but it is not always on.
    updateTstack = true;
    # This box is the tailnet's only always-on path to the others. If tailscaled
    # is not back after a switch, the run rolls the switch back by itself.
    criticalUnits = [
      "tailscaled"
      "sshd"
      "caddy"
      "bespotted-production"
      "bespotted-tunnel"
    ];
  };

  # The release this host was installed with. Never bump it on upgrades.
  system.stateVersion = "25.11";
}
