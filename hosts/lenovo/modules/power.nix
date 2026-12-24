{
  lib,
  pkgs,
  ...
}: let
  backlightDir = "/sys/class/backlight/intel_backlight";

  # Args: closed|off and open|on.
  #
  # Saves the exact level on close and restores it on open. bl_power is also gated, because that is what
  # actually cuts the backlight on i915: 0 is on, 4 is off.
  # writeShellScriptBin, not writeShellScript: the latter puts the script at
  # the root of its store path, so "${x}/bin/name" would not resolve.
  lidBacklight = pkgs.writeShellScriptBin "lid-backlight" ''
    set -eu
    dir=${backlightDir}
    state=/var/lib/server-state/backlight

    [ -d "$dir" ] || exit 0
    mkdir -p "$(dirname "$state")"

    case "''${1:-}" in
      closed | off)
        # Remember the current level exactly once per close.
        if [ ! -s "$state" ]; then
          cat "$dir/actual_brightness" > "$state" 2>/dev/null || true
        fi
        echo 0 > "$dir/brightness" 2>/dev/null || true
        echo 4 > "$dir/bl_power" 2>/dev/null || true
        ;;
      open | on)
        if [ -s "$state" ]; then
          level=$(cat "$state")
        else
          level=$(( $(cat "$dir/max_brightness") / 2 ))
        fi
        echo 0 > "$dir/bl_power" 2>/dev/null || true
        echo "$level" > "$dir/brightness" 2>/dev/null || true
        rm -f "$state"
        ;;
    esac
  '';
  blankIfClosed = pkgs.writeShellScriptBin "blank-if-lid-closed" ''
    set -eu
    state=$(${pkgs.gawk}/bin/awk '{print $2}' /proc/acpi/button/lid/*/state 2>/dev/null | head -n1)
    if [ "$state" = "closed" ]; then
      ${lidBacklight}/bin/lid-backlight closed
    fi
  '';
in {
  # ===========================================================================
  # OPTIONS
  # ===========================================================================

  # ---------------------------------------------------------------------------
  # CPU mitigations: THE security/perf trade-off on this box.
  #
  # The kernel's defences against Spectre, Meltdown and friends cost power and
  # clock on this Haswell. On by default; hosts/lenovo/configuration.nix turns
  # them off and says what that costs.
  # ---------------------------------------------------------------------------
  options.power.cpuMitigations = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to keep kernel CPU vulnerability mitigations enabled.
      Set to false to boot with `mitigations=off` (lower power draw, no
      speculative-execution hardening).
    '';
  };

  config = {
    # ===========================================================================
    # POWER, THERMALS, LID
    # ===========================================================================

    services = {
      # ---------------------------------------------------------------------------
      # Lid / suspend policy: the lid is expected to stay closed indefinitely.
      # ---------------------------------------------------------------------------
      logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandleLidSwitchExternalPower = "ignore";
        HandleLidSwitchDocked = "ignore";
        LidSwitchIgnoreInhibited = "no";
      };

      # ---------------------------------------------------------------------------
      # Backlight
      # ---------------------------------------------------------------------------
      acpid = {
        enable = true;
        handlers.lid = {
          event = "button/lid.*";
          action = "${lidBacklight}/bin/lid-backlight $(${pkgs.gawk}/bin/awk '{print $2}' /proc/acpi/button/lid/*/state 2>/dev/null | head -n1)";
        };
      };

      # ---------------------------------------------------------------------------
      # TLP
      #
      # The only power daemon. powertop --auto-tune would overwrite its AC profile
      # after every boot, so powerManagement.powertop stays off.
      # ---------------------------------------------------------------------------
      tlp = {
        enable = true;
        settings = {
          # This Haswell has no HWP. A kernel booted without `intel_pstate=active`
          # (modules/boot.nix) runs intel_pstate in passive mode (intel_cpufreq),
          # and there `powersave` is a fixed governor: the lowest clock, always.
          # On 2026-11-24 the box sat at 798 of 3100 MHz under full load, 59 days
          # after a boot that was older than the kernel param. TLP writes the
          # mode when it starts, so `powersave` below is the dynamic intel_pstate
          # governor once this config is switched in, not only after a reboot.
          CPU_DRIVER_OPMODE_ON_AC = "active";
          CPU_SCALING_GOVERNOR_ON_AC = "powersave";
          CPU_ENERGY_PERF_POLICY_ON_AC = "balance_power";
          PLATFORM_PROFILE_ON_AC = "balanced";

          PCIE_ASPM_ON_AC = "powersupersave";
          RUNTIME_PM_ON_AC = "on";
          SATA_LINKPWR_ON_AC = "med_power";
          WIFI_PWR_ON_AC = "on";
          USB_AUTOSUSPEND = 1;

          # Keep the battery between 50% and 80% while plugged in 24/7.
          # 50 is the floor TLP accepts for a start threshold; anything lower
          # makes it drop the battery and apply neither value.
          START_CHARGE_THRESH_BAT0 = 50;
          STOP_CHARGE_THRESH_BAT0 = 80;
        };
      };

      # If the CPU sticks at 800MHz under load, check the driver mode first (see
      # CPU_DRIVER_OPMODE_ON_AC above):
      #   cat /sys/devices/system/cpu/intel_pstate/status   ->  active
      # If it is `active` and the clock still sits near 220 MHz, the EC is
      # throttling because of a dead battery: on 2026-11-27 clearing BD PROCHOT
      # did nothing, pulling the battery plus a cold boot restored 2.8 GHz.
      thermald.enable = true;

      # power-profiles-daemon would fight TLP for the same knobs.
      power-profiles-daemon.enable = false;
    };

    systemd = {
      # Masking the targets is what actually prevents suspend; logind's lid handling
      # alone would not. Verified after every switch with:
      #   systemctl is-enabled sleep.target   ->  masked
      targets = {
        sleep.enable = false;
        suspend.enable = false;
        hibernate.enable = false;
        "hybrid-sleep".enable = false;
      };

      services = {
        # A stale saved level must not survive a power cut, or a lid that was closed
        # when the machine died would restore a value forever.
        lid-backlight-init = {
          description = "Clear stale saved backlight level at boot";
          wantedBy = ["multi-user.target"];
          before = ["multi-user.target"];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.coreutils}/bin/rm -f /var/lib/server-state/backlight";
          };
        };

        # If the lid is already closed at boot, blank immediately rather than waiting
        # for an ACPI event that may never arrive.
        blank-backlight-if-lid-closed = {
          description = "Blank the panel if the lid is closed at boot";
          wantedBy = ["multi-user.target"];
          after = ["lid-backlight-init.service"];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${blankIfClosed}/bin/blank-if-lid-closed";
          };
        };
      };
    };

    powerManagement = {
      enable = true;
      cpuFreqGovernor = "powersave";
    };
  };
}
