{
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "dell";

  # C and C++ coursework. The PC gets these with the Android toolchain.
  environment.systemPackages = [pkgs.cmake pkgs.gcc];

  # Same desktop as the PC minus fleet.heavy. The reasons for each switch are
  # in the option descriptions in configuration.nix.
  fleet = {
    dualBoot = false;
    # Installed with systemd-boot. Swapping a live machine's bootloader is not
    # something a rebuild can undo.
    bootloader = "systemd-boot";
    heavy.enable = false;
    breaks = false;
    calendarHeader = false;
    autostart = false;
    lean = true;
    wifiRandomMac = false;
    displayScale = 125;
    laptop = true;
    theme = "porsche-mist";
    ardiaChannel = "nightly";
    t3codeAutostart = true;
    t3GateRemotes = ["lenovo-user-ts" "grajpap"];
    # hyprsunset CTM keeps about 88% luminance at 4500 K (vs 94% at 5500 K,
    # which barely looks warm on this panel) and 74% at 3000 K.
    nightLight = {
      day = 6500;
      night = 4500;
    };
  };

  powerManagement = {
    enable = true;
    cpuFreqGovernor = "powersave";
  };

  # TLP picks wifi power saving by power source. NetworkManager would turn it
  # back on at every connect.
  networking.networkmanager.wifi.powersave = lib.mkForce null;

  boot = {
    # Where the lid close below hibernates to. zram cannot hold an image.
    resumeDevice = "/dev/disk/by-uuid/496e2c39-9840-4168-a29f-d684ed5951e1";
    loader = {
      # No pause in the boot menu. Hold Space at power-on to get it.
      timeout = lib.mkForce 0;
      # Keep /boot scanning fast and tidy, and skip UEFI mode switching.
      systemd-boot = {
        configurationLimit = 10;
        consoleMode = "keep";
      };
    };
  };

  # Only rebuilds read /boot. Checking and mounting it took 1.5 s of every boot.
  fileSystems."/boot".options = ["x-systemd.automount"];

  # rebuild.sh builds on the PC when it is reachable. The switch runs as root,
  # which does not read ~/.ssh/config.
  programs.ssh = {
    extraConfig = ''
      Host grajpap-builder
        HostName grajpap.tail138448.ts.net
        Port 2222
        User grajpap
        IdentityFile /home/grajpap/.ssh/id_ed25519_dell_to_grajpap
        IdentitiesOnly yes
        BatchMode yes
        ConnectTimeout 4
        ServerAliveInterval 15
    '';
    knownHosts.grajpap-builder = {
      hostNames = ["[grajpap.tail138448.ts.net]:2222"];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIaNvZzqhGnHMXL6tWvqaA+rR4/MQZHG9VsmcxlcSf5J";
    };
  };

  # Swap compresses about 4:1 here, and at 50% zram fills up and the rest goes
  # to the SATA disk. Takes effect after a reboot.
  zramSwap.memoryPercent = lib.mkForce 100;

  # The shared limits allow 4 jobs with 6 cores each: too much for 4 threads and
  # 8 GB of RAM.
  nix.settings = {
    max-jobs = lib.mkForce 2;
    cores = lib.mkForce 2;
  };

  # Store cleanup and trim keep the disk busy for minutes, so they wait for the
  # charger and yield to everything else: a running cleanup caused 130 ms
  # freezes. A skipped run comes back at the next timer.
  systemd = {
    sleep.settings.Sleep.HibernateDelaySec = "2h";

    services =
      lib.genAttrs ["nix-gc" "nix-optimise" "fstrim"] (_: {
        unitConfig.ConditionACPower = true;
        serviceConfig = {
          IOSchedulingClass = "idle";
          CPUSchedulingPolicy = "idle";
          Nice = 19;
        };
      })
      // {
        # The PC needs time-wait-sync for its dead RTC; on dell it held
        # time-sync.target for 15 s and restarted dnscrypt-proxy mid-boot.
        systemd-time-wait-sync.wantedBy = lib.mkForce [];
        dnscrypt-proxy-timesync-restart.enable = lib.mkForce false;
        # Home Manager takes 2.5 s at boot. The login screen does not need it,
        # only the session does, so the wait moves behind the password.
        home-manager-grajpap.before = lib.mkForce [];
        # Would mount /boot early again. systemd-boot refreshes its seed itself.
        systemd-boot-random-seed.enable = false;
        "user@1000" = {
          overrideStrategy = "asDropin";
          after = ["home-manager-grajpap.service"];
        };
      };

    # Hyprland and Quickshell live in session.slice, the apps in app.slice. With
    # all 4 threads busy the desktop dropped 2.4% of frames at equal weights and
    # none at 1000. MemoryLow keeps the desktop out of swap; it has to be set on
    # user.slice too, or there is nothing to hand down.
    slices.user.sliceConfig.MemoryLow = "512M";
    user.slices.session.sliceConfig = {
      CPUWeight = 1000;
      MemoryLow = "512M";
    };
  };

  services = {
    # One power daemon, like lenovo. power-profiles-daemon would fight TLP over
    # the same knobs and, being AC/battery-blind about ASPM, undo the settings
    # that matter most here.
    tlp = {
      enable = true;
      settings = {
        CPU_SCALING_GOVERNOR_ON_AC = "powersave";
        # Smooth first, battery second. On battery balance_performance finishes
        # short bursts about 30% sooner than balance_power, and the 80% cap (no
        # turbo) keeps it from costing twice the power, as it does with turbo.
        CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";
        CPU_MAX_PERF_ON_AC = 100;
        CPU_MAX_PERF_ON_BAT = 80;
        PLATFORM_PROFILE_ON_AC = "balanced";

        # The single biggest battery win on a PCIe laptop: let the link drop to
        # a low power state when idle instead of staying at full speed. These
        # are exactly the knobs the PC pins off for its dual-boot NVMe quirk.
        PCIE_ASPM_ON_AC = "powersupersave";
        PCIE_ASPM_ON_BAT = "powersupersave";
        # These two read opposite ways: RUNTIME_PM "auto" lets idle PCIe devices
        # sleep and "on" keeps them awake, while WIFI_PWR "on" saves power and
        # "off" is the fast one.
        RUNTIME_PM_ON_AC = "on";
        RUNTIME_PM_ON_BAT = "auto";
        WIFI_PWR_ON_AC = "off";
        WIFI_PWR_ON_BAT = "on";
        USB_AUTOSUSPEND = 1;

        # Preserve a full charge for a portable machine: only top up to 80%
        # while plugged in. A laptop that spends the day in a bag otherwise
        # sits at 100% SoC, which is the worst case for cell ageing.
        # 50, not 40: TLP rejects a start threshold below 50 and then skips the
        # whole battery, which leaves both thresholds unset without an error the
        # user would notice.
        # The BIOS refuses both while it has an admin password ("Battery skipped"
        # in the tlp journal), so today they do nothing.
        START_CHARGE_THRESH_BAT0 = 50;
        STOP_CHARGE_THRESH_BAT0 = 80;
      };
    };
    power-profiles-daemon.enable = false;
    thermald.enable = true;

    # The shared 32-64 s polling is for the PC's broken RTC. Here it would wake
    # the wifi card every minute, so go back to the systemd defaults.
    timesyncd.settings.Time = {
      PollIntervalMinSec = lib.mkForce 32;
      PollIntervalMaxSec = lib.mkForce 2048;
    };

    # Its resync failed every 10 minutes here with
    # "cannot create directory /var/empty/.config".
    psd.enable = lib.mkForce false;

    # On battery a closed lid suspends, then hibernates after HibernateDelaySec.
    # On the charger the shared config only locks.
    logind.settings.Login = {
      HandleLidSwitch = lib.mkForce "suspend-then-hibernate";
      HandleLidSwitchDocked = "ignore";
    };

    upower.enable = true;

    fprintd.enable = true;
  };

  hardware = {
    bluetooth.enable = true;
    # No enable32Bit: the PC needs it for Steam/Wine, and here it would be
    # 32-bit library surface for nothing.
    graphics = {
      enable = true;
      # VA-API for the Kaby Lake HD 620. Without it vainfo fails and video
      # decodes on the 2-core CPU, which costs battery.
      extraPackages = [pkgs.intel-media-driver];
    };
  };

  environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";
}
