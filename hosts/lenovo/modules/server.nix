_: {
  # ===========================================================================
  # HEADLESS SERVER BASELINE
  #
  # No compositor, no display manager, no audio stack. Anything that only exists
  # to serve a GUI is actively disabled so it cannot be pulled in as a
  # dependency later.
  # ===========================================================================

  services = {
    # GUI stack: off
    xserver.enable = false;
    displayManager.gdm.enable = false;
    desktopManager.gnome.enable = false;
    greetd.enable = false;
    pulseaudio.enable = false;
    pipewire.enable = false;
    printing.enable = false;

    # ---------------------------------------------------------------------------
    # journald
    #
    # Bounded in size and age, so the journal cannot fill the disk.
    # ---------------------------------------------------------------------------
    journald.settings.Journal = {
      Storage = "persistent";
      ForwardToSyslog = false; # otherwise every message is stored twice

      # Tighter than the 10000/30s default. A log-spamming service should be
      # throttled, not allowed to write gigabytes between collections.
      RateLimitIntervalSec = "30s";
      RateLimitBurst = 2000;

      # Without a cap, SystemMaxUse defaults to 10% of the filesystem, up to 4 GB.
      SystemMaxUse = "2G";
      SystemKeepFree = "10G";
      SystemMaxFileSize = "128M";
      MaxRetentionSec = "30day";
    };
  };

  programs = {
    hyprland.enable = false;

    # Enable nix-ld so dynamically linked generic Linux binaries (such as
    # npm/bun packages, language servers, and T3 Code providers like OpenCode)
    # can run seamlessly on NixOS instead of failing with stub-ld.
    nix-ld.enable = true;
  };

  xdg.portal.enable = false;

  hardware = {
    bluetooth.enable = false;

    # i915 + VAAPI. Containers that want hardware transcoding need
    # devices = [ "/dev/dri/renderD128" ] and membership of the `render` group;
    # see modules/docker.nix.
    graphics.enable = true;
  };

  # ---------------------------------------------------------------------------
  # systemd-oomd
  #
  # NixOS enables this by default with an 80% memory-pressure limit on
  # system.slice, user.slice and -.slice. On a 4-core box that also runs gradle
  # daemons and tsc, the defaults are tight enough to kill the wrong process.
  # Loosened globally; the production containers have their own memory limits.
  # ---------------------------------------------------------------------------
  systemd = {
    oomd = {
      enable = true;
      enableRootSlice = true;
      enableSystemSlice = true;
      enableUserSlices = true;
      settings.OOM = {
        DefaultMemoryPressureLimit = "90%";
        DefaultMemoryPressureDurationSec = "120s";
      };
    };

    slices = {
      # Production is in system.slice, T3 and every agent in user.slice.
      system.sliceConfig = {
        ManagedOOMMemoryPressureLimit = "90%";
        MemoryLow = "2G";
        CPUWeight = 400;
      };
      user.sliceConfig = {
        ManagedOOMMemoryPressureLimit = "90%";
        MemoryHigh = "5G";
        MemoryMax = "5500M";
      };
      "-".sliceConfig.ManagedOOMMemoryPressureLimit = "90%";
    };
  };
}
