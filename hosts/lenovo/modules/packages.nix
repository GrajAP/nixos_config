{pkgs, ...}: {
  # ===========================================================================
  # PACKAGES
  #
  # Split by who needs them, because the split is not cosmetic: everything in
  # environment.systemPackages is linked into /run/current-system/sw and becomes
  # part of every rebuild's closure, and everything in it is on $PATH for every
  # service and every systemd unit.
  #
  # Anything an operational script shells out to MUST stay in the system set,
  # even if only grajpap ever runs it. The HomeNest auto-updater
  # (/opt/homenest/scripts/auto-update.sh) is the specific case that matters
  # here: it sets its own PATH to
  #     /run/current-system/sw/bin:~/.nix-profile/bin:/usr/local/bin:/usr/bin:/bin
  # and calls git, node and npm. Those are system packages for that reason, not
  # because a human needs them at a root prompt.
  # ===========================================================================

  environment.systemPackages = with pkgs; [
    # --- required by services and operational scripts -------------------
    git # homenest auto-update.sh
    gitleaks # secret scanning in rebuild.sh
    nodejs_22 # homenest.service ExecStart, auto-update.sh
    sqlite # consistent database snapshot in the restic backup
    (python3.withPackages (ps: [ps.pillow])) # scripts, media creation, PIL rendering
    ffmpeg # video encoding, drawtext, overlays, audio filters
    librsvg # rsvg-convert for animated SVG media overlays
    restic # backup timers
    smartmontools # smartd, and manual smartctl
    curl
    wget
    gnused
    coreutils
    util-linux # ss, lsblk, flock used by scripts
    procps # pgrep in the GC timer

    # --- ssh / remote access -------------------------------------------
    # T3 Code connect tunnel; the service unit `t3 service install` wrote
    # points T3CODE_CLOUDFLARED_PATH at /run/current-system/sw/bin/cloudflared.
    (callPackage ../../../apps/t3code/cloudflared.nix {})
    openssh

    # --- diagnostics, cheap enough to keep system-wide -------------------
    vim
    neovim
    nano
    jq
    ripgrep
    fd
    htop
    btop
    tmux
    usbutils
    pciutils
    lm_sensors
    ethtool
    acpid
    powertop # manual diagnostics only; see modules/power.nix
    tree

    # --- containers -----------------------------------------------------
    docker-compose
    lazydocker
  ];

  # Interactive tooling for grajpap only. Reaches $PATH through
  # /etc/profiles/per-user/grajpap, which the profile chain adds for logged-in
  # sessions. Not available to services.
  users.users.grajpap.packages = with pkgs; [
    # shells and their integrations
    starship
    eza
    bat
    zoxide
    fzf
    skim
    dust
    procs
    zsh-autosuggestions
    zsh-syntax-highlighting
    starship

    # dev
    bun
    pnpm
    gcc
    gnumake
    yt-dlp
    fastfetch
    nvd
    nh

    # homelab / t3 workspace
    nix-output-monitor
  ];

  # Extras that are not worth putting in a system closure but are handy.
  environment.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    PAGER = "less -R";
  };

  # Typography for headless media-creation renders (drawtext / rsvg-convert).
  fonts.packages = [pkgs.inter];
}
