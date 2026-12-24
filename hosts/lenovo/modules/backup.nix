{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (pkgs) restic;
  repo = lib.escapeShellArg config.backup.resticRepository;
  stage = config.backup.stageDir;
  resticPasswordFile = "/var/lib/restic/password";

  # restic needs a password and an initialised repository before the first
  # backup. Both are created once and kept.
  resticRepository = pkgs.writeShellScript "restic-repository" ''
    set -eu
    umask 0077
    mkdir -p /var/lib/restic
    if [ ! -s ${resticPasswordFile} ]; then
      openssl rand -hex 32 > ${resticPasswordFile}
      echo "restic-repository: generated repository password"
    fi
    chmod 0600 ${resticPasswordFile}
    if [ ! -d ${repo} ]; then
      echo "restic-repository: initialising ${repo}"
      restic -r ${repo} init
    fi
  '';

  nc = config.services.nextcloud;
  ncDump = "${stage}/nextcloud.sql";

  nextcloudBackupRun = pkgs.writeShellScriptBin "nextcloud-backup-run" ''
    set -eu
    umask 0077

    if [ "$(nextcloud-occ config:system:get maintenance || true)" != true ]; then
      trap 'nextcloud-occ maintenance:mode --off' EXIT
      nextcloud-occ maintenance:mode --on
    fi

    rm -f ${ncDump}
    ${lib.getExe' pkgs.util-linux "runuser"} -u postgres -- \
      ${config.services.postgresql.package}/bin/pg_dump ${nc.config.dbname} > ${ncDump}
    tail -n 5 ${ncDump} | grep -q 'PostgreSQL database dump complete' || {
      echo "nextcloud-backup: pg_dump output is incomplete, aborting" >&2
      exit 1
    }

    ${lib.getExe restic} -r ${repo} backup \
      ${nc.home} \
      ${ncDump} \
      --tag nextcloud \
      --tag "$(hostname)" \
      --exclude '${nc.datadir}/data/appdata_*/preview'
  '';
in {
  # ===========================================================================
  # BACKUP
  #
  # One restic repository for Nextcloud (here) and Bespotted (bespotted.nix).
  # The PC mirrors it daily (system/backup), and bespotted-offsite copies it out
  # of the house. Restore steps: docs/recovery.md.
  # ===========================================================================

  options.backup = {
    resticRepository = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/restic/homenest";
      description = ''
        restic repository shared by every backup on this host.

        The directory keeps the name of an app that is gone. The PC's mirror
        uses the same name and never deletes, so a rename would leave a second
        full copy there.
      '';
    };

    stageDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/backup-stage";
      description = "Scratch space for the database dump.";
    };
  };

  config = {
    systemd = {
      tmpfiles.rules = [
        "d ${stage} 0700 root root -"
      ];

      services = {
        restic-repository = {
          description = "Ensure the restic repository and its password exist";
          wantedBy = ["multi-user.target"];
          path = [
            pkgs.coreutils
            pkgs.openssl
            restic
          ];
          environment.RESTIC_PASSWORD_FILE = resticPasswordFile;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = resticRepository;
          };
        };

        # Calendars and tasks live in PostgreSQL, notes are files in the datadir.
        # Maintenance mode holds both still between pg_dump and the file copy.
        # The whole instance is a few MB, so the 503 window is seconds.
        nextcloud-backup = lib.mkIf nc.enable {
          description = "restic backup of Nextcloud: datadir, config and database dump";
          after = [
            "postgresql.service"
            "nextcloud-setup.service"
            "restic-repository.service"
          ];
          requires = ["postgresql.service"];
          onFailure = ["server-alert@nextcloud-backup.service"];
          path = [
            pkgs.coreutils
            pkgs.gnugrep
            pkgs.inetutils
            nc.occ
            restic
          ];
          environment.RESTIC_PASSWORD_FILE = resticPasswordFile;
          serviceConfig = {
            Type = "oneshot";
            User = "root";
            ExecStart = "${nextcloudBackupRun}/bin/nextcloud-backup-run";
            ExecStopPost = "${pkgs.coreutils}/bin/rm -f ${ncDump}";
          };
        };

        restic-prune = {
          description = "restic forget/prune and repository check";
          after = [
            "nextcloud-backup.service"
            "restic-repository.service"
          ];
          onFailure = ["server-alert@restic-prune.service"];
          path = [
            pkgs.coreutils
            restic
          ];
          environment.RESTIC_PASSWORD_FILE = resticPasswordFile;
          serviceConfig = {
            Type = "oneshot";
            User = "root";
            # --group-by host,tags: by default each set of paths keeps its own
            # newest snapshots, so a moved dump would stop old ones from expiring.
            ExecStart = pkgs.writeShellScript "restic-prune" ''
              set -eu
              # Drops only locks whose process is gone.
              ${lib.getExe restic} -r ${repo} unlock
              ${lib.getExe restic} -r ${repo} \
                forget --tag nextcloud --group-by host,tags \
                --keep-daily 7 --keep-weekly 4 --keep-monthly 6
              ${lib.getExe restic} -r ${repo} \
                forget --tag bespotted --group-by "" --keep-within 30d --prune
              ${lib.getExe restic} -r ${repo} check --read-data-subset=5%
            '';
          };
        };
      };

      timers = {
        nextcloud-backup = lib.mkIf nc.enable {
          description = "Nightly Nextcloud backup";
          wantedBy = ["timers.target"];
          timerConfig = {
            OnCalendar = "*-*-* 03:50:00";
            RandomizedDelaySec = "10m";
            Persistent = true;
            AccuracySec = "1m";
          };
        };

        restic-prune = {
          description = "Weekly restic retention and verification";
          wantedBy = ["timers.target"];
          timerConfig = {
            OnCalendar = "Sun *-*-* 05:00:00";
            RandomizedDelaySec = "30m";
            Persistent = true;
          };
        };
      };
    };
  };
}
