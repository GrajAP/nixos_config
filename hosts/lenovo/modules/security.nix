{pkgs, ...}: {
  # ===========================================================================
  # USERS, SUDO, SSH
  # ===========================================================================

  users = {
    users = {
      grajpap = {
        isNormalUser = true;
        description = "grajpap";
        shell = pkgs.zsh;

        # wheel: agents administer this box themselves, so anything that runs as
        # grajpap can become root next to production.
        # adbusers: USB access to the tethered POCO (system/mobile/adb.nix)
        extraGroups = [
          "wheel"
          "networkmanager"
          "adbusers"
        ];
        # For the rootless dev Docker (docker.nix).
        autoSubUidGidRange = true;

        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHNE9YV3UXWgYdYsNlF8pxBqF9DWSXeGyAM7rzzFElEm lenovo-auto"
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJvg6c2WU5T613n8uRr8PxteoOcX+79X70k1scYgiCyO adampisarczyk2006@gmail.com"
        ];
      };

      root.openssh.authorizedKeys.keys = [];
    };
  };

  # ---------------------------------------------------------------------------
  # sudo
  #
  # Passwordless: agents, rebuilds and the PC's backup mirror call sudo with
  # nobody there to type a password. Every call is logged instead.
  # ---------------------------------------------------------------------------
  security.sudo = {
    wheelNeedsPassword = false;
    extraConfig = ''
      Defaults log_output
      Defaults logfile=/var/log/sudo.log
      Defaults timestamp_timeout=15
    '';
  };

  # ---------------------------------------------------------------------------
  # OpenSSH
  #
  # Key-only, root login refused, no X11 forwarding, and a hard cap on auth
  # attempts. AllowTcpForwarding is "local" so `ssh -L` still works but the box
  # cannot be used as a reverse tunnel pivot.
  # ---------------------------------------------------------------------------
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PubkeyAuthentication = true;
      PermitEmptyPasswords = false;
      X11Forwarding = false;
      AllowAgentForwarding = false;
      AllowTcpForwarding = "local";
      MaxAuthTries = 3;
      MaxSessions = 5;
      LoginGraceTime = 30;
      LogLevel = "VERBOSE";

      # Reap connections whose client has stopped answering. This does not drop
      # idle-but-healthy sessions, because the client answers the probe locally.
      ClientAliveInterval = 120;
      ClientAliveCountMax = 3;
    };
  };

  # ---------------------------------------------------------------------------
  # Kernel
  # ---------------------------------------------------------------------------
  # NixOS exposes sysctls under boot.kernel.sysctl (freeform), not under
  # security.*. boot.nix sets vm.swappiness in the same place.
  boot.kernel.sysctl = {
    # Randomise the stack layout.
    "kernel.randomize_va_space" = 2;

    # Only root may load BPF programs.
    "kernel.unprivileged_bpf_disabled" = 1;

    # Do not let processes inspect other users' /proc entries.
    "kernel.yama.ptrace_scope" = 1;

    # Hide kernel logs and addresses, and harden the BPF JIT.
    "kernel.dmesg_restrict" = 1;
    "kernel.kptr_restrict" = 2;
    "net.core.bpf_jit_harden" = 2;

    # No links to files the user does not own in shared directories.
    "fs.protected_hardlinks" = 1;
    "fs.protected_symlinks" = 1;
  };

  # ---------------------------------------------------------------------------
  # fail2ban
  #
  # Low value while PasswordAuthentication is off -- there is no password to
  # brute force -- but it still shortens the window for anything key-shaped and
  # it silences the constant scanner noise in the log.
  #
  # The NixOS module already provides an `sshd` jail whenever services.openssh
  # is enabled, with backend=systemd (so it reads the journal, not a file that
  # does not exist here) and LogLevel=VERBOSE, which is what makes the jail
  # match anything.
  # ---------------------------------------------------------------------------
  services.fail2ban = {
    enable = true;
    bantime = "1h";
    maxretry = 3;

    # findtime is not a top-level option here; it is set per jail below.

    # Never ban the tailnet, and never ban the local machine. Getting this
    # wrong locks you out of a headless box.
    ignoreIP = [
      "127.0.0.1/8"
      "::1"
      "100.64.0.0/10" # Tailscale CGNAT range
      "192.168.0.0/16" # home LAN
      "10.0.0.0/8"
      "172.16.0.0/12"
    ];

    jails.sshd.settings.findtime = "10m";
  };
}
