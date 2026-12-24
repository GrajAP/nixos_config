{
  pkgs,
  config,
  lib,
  ...
}: let
  kanataCs2Guard = pkgs.writeShellApplication {
    name = "kanata-cs2-guard";
    runtimeInputs = with pkgs; [coreutils procps systemd];
    text = ''
      service="kanata-internalKeyboard.service"
      restart_marker="/run/kanata-cs2-guard/restart-kanata"

      game_running() {
        pgrep -x -i 'cs2|cs2_linux64|cs2\.exe|rocketleague(\.exe?)?' >/dev/null
      }

      restore_keyboard() {
        if [[ -e "$restart_marker" ]] && ! game_running; then
          systemctl start "$service"
          rm -f "$restart_marker"
        fi
      }

      trap restore_keyboard EXIT INT TERM

      while true; do
        if game_running; then
          if systemctl is-active --quiet "$service"; then
            touch "$restart_marker"
            systemctl stop "$service"
          fi
        else
          restore_keyboard
        fi

        sleep 1
      done
    '';
  };
in {
  imports = [
    ./hardware-configuration.nix

    # PC-only: data disks, Android dev, backups, health, KDE Connect.
    ../../system/core/storage.nix
    ../../system/mobile
    ../../system/desktop
    ../../system/backup
    ../../system/monitoring
    ../../system/ci
    ./moderation-judge.nix
  ];

  # Keep user services (ollama, whisprflow) running after logout.
  users.users.grajpap.linger = true;

  # Agents run as grajpap and need sudo unattended. The NOPASSWD list in
  # system/core/system.nix (nix, systemctl, nixos-rebuild) is already
  # root-equivalent, so a password here only blocked agents, not attackers.
  security.sudo.extraRules = [
    {
      users = ["grajpap"];
      commands = [
        {
          command = "ALL";
          options = ["NOPASSWD"];
        }
      ];
    }
  ];

  fleet = {
    # The PC dual-boots Windows and has always been on GRUB. The fleet-wide
    # bootloader module defaults this to false, so without it here a switch
    # would quietly drop the Windows entry and NTFS support on this machine.
    # See system/core/bootloader.nix.
    dualBoot = true;
    heavy.enable = true;
    x11Electron = true;
    t3GateRemotes = ["lenovo-user-ts" "dellap"];
    monitors = {
      primary = "DP-1";
      side = "DP-2";
      sideFallback = "HDMI-A-1";
    };
    autoRebuild = {
      enable = true;
      # The PC sleeps, so the wall clock is a suggestion: Persistent=true below
      # catches the run on the next boot if it was missed.
      onCalendar = "*-*-* 05:20:00";
      randomizedDelaySec = "2h";
      # The session is practically never closed, so `skip` meant this host never
      # updated. Switching under a running compositor restarts user services
      # (t3code, quickshell) out from under it, so stage the update for the next
      # boot instead.
      whenUserSessionActive = "boot";
      # The PC builds the heaviest closure, so it owns the shared flake.lock.
      updateInputs = true;
      # A desktop is not a server: the nightly update is a convenience, so a
      # failed switch is rolled back and the previous system is left running.
      # Only checked after a live switch, not when the update is only staged.
      criticalUnits = [
        "tailscaled"
        "sshd"
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    acpi
    powertop
    libnotify
    corectrl
    mangohud
  ];

  programs = {
    steam = {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
    };
    gamemode.enable = true;
  };

  systemd.services = {
    kanata-cs2-guard = {
      description = "Disable Kanata home-row mods while Counter-Strike 2 or Rocket League is running";
      wantedBy = ["multi-user.target"];
      after = ["kanata-internalKeyboard.service"];
      serviceConfig = {
        ExecStart = lib.getExe kanataCs2Guard;
        Restart = "always";
        RestartSec = 1;
        RuntimeDirectory = "kanata-cs2-guard";
        RuntimeDirectoryPreserve = "yes";
      };
    };

    # Roblox has no native Linux client and Sober ships only on Flathub.
    sober-install = {
      description = "Install Sober (Roblox) from Flathub";
      wantedBy = ["multi-user.target"];
      wants = ["network-online.target"];
      after = ["network-online.target"];
      path = [pkgs.flatpak];
      serviceConfig.Type = "oneshot";
      script = ''
        flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        flatpak install --system --noninteractive --or-update flathub org.vinegarhq.Sober
        # The session exports CA bundle paths under /nix/store, which the
        # sandbox cannot see, so every HTTPS request inside it fails.
        flatpak override --system \
          --unset-env=SSL_CERT_FILE \
          --unset-env=NIX_SSL_CERT_FILE \
          --unset-env=CURL_CA_BUNDLE \
          --unset-env=REQUESTS_CA_BUNDLE \
          --unset-env=NODE_EXTRA_CA_CERTS
      '';
    };

    teamviewerd = {
      serviceConfig = {
        Restart = lib.mkForce "always";
        RestartSec = 2;
        ExecStartPost = "${pkgs.writeShellScript "fix-teamviewer-perms" ''
          ${pkgs.coreutils}/bin/chmod 644 /var/lib/teamviewer/global.conf || true
        ''}";
      };
    };
  };

  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl try-restart teamviewerd.service
  '';

  networking = {
    hostName = "grajpap";
    # Orange dropped IPv4 on 2026-12-17, and GitHub has no IPv6, so the CI runners
    # went offline. These public DNS64 servers answer IPv4-only names with an address
    # of their NAT64 gateway. No other server may stay in the list: tailscaled asks
    # them all and could take an answer without IPv6. Remove this when IPv4 is back.
    nameservers = lib.mkForce [
      "2a00:1098:2b::1"
      "2a00:1098:2c::1"
      "2a01:4f8:c2c:123f::1"
    ];
    # IPv6-capable servers first: with the dead RTC the clock starts in the past,
    # and on 2026-12-17 Orange dropped IPv4, so the IPv4-only pool entries timed out.
    timeServers = [
      "time.cloudflare.com"
      "2.nixos.pool.ntp.org"
      "0.nixos.pool.ntp.org"
      "1.nixos.pool.ntp.org"
    ];
  };
  powerManagement.cpuFreqGovernor = "performance";
  services = {
    kanata.keyboards.internalKeyboard.devices = [
      "/dev/input/by-id/usb-Cooler_Master_Technology_Inc._MK730-event-kbd"
      "/dev/input/by-id/usb-Cooler_Master_Technology_Inc._MK730-if02-event-kbd"
    ];
    fprintd.enable = true;
    flatpak.enable = true;
    xserver.videoDrivers = ["amdgpu"];
    teamviewer = {
      enable = true;
      package = pkgs.teamviewer.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or []) ++ [pkgs.makeWrapper];
        postFixup =
          (old.postFixup or "")
          + ''
            wrapProgram $out/bin/teamviewer --set QT_QPA_PLATFORM xcb
            wrapProgram $out/share/teamviewer/tv_bin/script/teamviewer --set QT_QPA_PLATFORM xcb
          '';
      });
    };
  };

  fileSystems."/".options = ["noatime"];

  boot = {
    resumeDevice = "/dev/disk/by-uuid/03bff03d-086e-42ea-89a8-f921c2eabcd1";
    kernelPackages = lib.mkForce pkgs.linuxPackages_zen;
    kernelModules = ["acpi_call" "v4l2loopback"];
    extraModulePackages = with config.boot.kernelPackages; [acpi_call v4l2loopback];
    # The CMOS battery holder is broken, so the RTC reads 2020-01-01 after power
    # loss. rtc_cmos sets the clock from it when it loads, after timesyncd has
    # already restored the last known time. Without it the clock only moves forward.
    blacklistedKernelModules = ["rtc_cmos"];
    extraModprobeConfig = ''
      options v4l2loopback devices=1 video_nr=10 card_label="Pixel" exclusive_caps=1
    '';
    kernelParams = [
      "processor.max_cstate=5"
      "amd_pstate=guided"
      "amdgpu.dpm=1"
      "amdgpu.gpu_recovery=1"
    ];
  };
  hardware = {
    bluetooth = {
      enable = true;
      powerOnBoot = true;
      package = pkgs.bluez5-experimental;
    };
    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        libva
        libvdpau-va-gl
        mesa.opencl
        ocl-icd
      ];
      extraPackages32 = with pkgs.pkgsi686Linux; [
        libvdpau-va-gl
      ];
    };
  };
}
