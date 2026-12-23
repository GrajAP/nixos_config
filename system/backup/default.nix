# Backups for the PC.
#
# This used to cover three things: the Nextcloud database and datadir, a second
# copy of the same on the SSD, and /mnt/Storage. Now it is /mnt/Storage plus the
# home folders on SSD2.
#
# Nextcloud moved to lenovo (hosts/lenovo/modules/nextcloud.nix), which is
# always on and now owns calendar, tasks and notes. There is nothing at
# /var/lib/nextcloud here to back up, and the pg_dump dance went with it.
#
# The state directory and the repository path keep their old names on purpose.
# The restic password that opens the existing repository lives in the state
# directory, and renaming either would leave this machine unable to open
# /mnt/HDD/Backups/restic/grajpap-nextcloud, which holds the history of every
# snapshot so far. The names are stale; the data behind them is not.
{
  lib,
  pkgs,
  ...
}: let
  backupState = "/var/lib/restic-nextcloud";
  passwordFile = "${backupState}/password";
  storageStamp = "${backupState}/storage-backup.last-success";
  storageRepository = "/mnt/HDD/Backups/restic/grajpap-nextcloud";
  lenovoMirror = "/mnt/SSD2/backups/lenovo-restic";
  retention = [
    "--keep-daily 7"
    "--keep-weekly 5"
    "--keep-monthly 12"
    "--keep-yearly 3"
  ];

  recordStorageBackupSuccess = pkgs.writeShellApplication {
    name = "record-storage-backup-success";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      set -euo pipefail

      if [[ "''${SERVICE_RESULT:-}" != "success" ]]; then
        exit 0
      fi

      stamp_tmp="$(mktemp ${backupState}/.storage-backup.last-success.XXXXXX)"
      trap 'rm -f "$stamp_tmp"' EXIT
      date --iso-8601=seconds > "$stamp_tmp"
      chmod 0600 "$stamp_tmp"
      mv "$stamp_tmp" ${storageStamp}
    '';
  };
in {
  systemd = {
    # Second copy of lenovo's restic repository (Bespotted production and
    # HomeNest), with its password, so a dead lenovo can be restored. A user unit
    # because the SSH key for lenovo-admin-ts sits in gnome-keyring, unlocked at
    # login. No --delete: a wiped repository on lenovo cannot propagate. restic
    # forget then drops old Bespotted snapshots here too, because the privacy
    # policy promises the same limit. --keep-within counts from the newest
    # snapshot, so a dead lenovo does not age out the last copies. Midday, away
    # from lenovo's 03:00-05:30 backup and prune window.
    user = {
      services.lenovo-backup-mirror = {
        description = "Mirror lenovo's restic repository to SSD2";
        unitConfig.ConditionUser = "grajpap";
        startLimitIntervalSec = 7200;
        startLimitBurst = 4;
        path = [
          pkgs.coreutils
          pkgs.openssh
          pkgs.restic
          pkgs.rsync
          pkgs.util-linux
        ];
        environment.SSH_AUTH_SOCK = "%t/gcr/ssh";
        serviceConfig = {
          Type = "oneshot";
          UMask = "0077";
          Restart = "on-failure";
          RestartSec = "15min";
          ExecStart = pkgs.writeShellScript "lenovo-backup-mirror" ''
            set -eu
            mountpoint -q /mnt/SSD2
            mkdir -p ${lenovoMirror}
            rsync -a --exclude locks/ \
              --rsync-path="sudo rsync" \
              -e "ssh -o BatchMode=yes -o ConnectTimeout=20" \
              lenovo-admin-ts:/var/lib/restic/ ${lenovoMirror}/
            exec restic -r ${lenovoMirror}/homenest \
              --password-file ${lenovoMirror}/password \
              forget --tag bespotted --group-by "" --keep-within 30d --prune
          '';
        };
      };
      timers.lenovo-backup-mirror = {
        wantedBy = ["timers.target"];
        timerConfig = {
          OnCalendar = "*-*-* 12:00:00";
          Persistent = true;
          RandomizedDelaySec = "30min";
        };
      };
    };
    tmpfiles.rules = [
      "d ${backupState} 0700 root root - -"
    ];
    services = {
      # Kept under its old name for the same reason as the state directory: the
      # password it manages is the one that opens the existing repository.
      restic-nextcloud-password = {
        description = "Create the local Restic repository password";
        before = ["restic-backups-storage.service"];
        requiredBy = ["restic-backups-storage.service"];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          UMask = "0077";
        };
        path = [pkgs.coreutils pkgs.openssl];
        script = ''
          install -d -m 0700 ${backupState}
          if [ ! -s ${passwordFile} ]; then
            openssl rand -base64 48 > ${passwordFile}
          fi
          chmod 0600 ${passwordFile}
        '';
      };

      restic-backups-storage = {
        restartIfChanged = lib.mkForce true;
        after = [
          "mnt-HDD.mount"
          "mnt-Storage.mount"
          "mnt-SSD2.mount"
        ];
        requires = [
          "mnt-HDD.mount"
          "mnt-Storage.mount"
          "mnt-SSD2.mount"
        ];
        serviceConfig.ExecStopPost = lib.mkAfter [
          "+${lib.getExe recordStorageBackupSuccess}"
        ];
      };
    };
  };

  services.restic.backups.storage = {
    repository = storageRepository;
    inherit passwordFile;
    initialize = true;
    inhibitsSleep = true;
    # The ~/documents, ~/pics etc. symlinks point at SSD2, which has no other
    # copy. Windows games on Storage are reinstallable, so they stay out.
    paths = [
      "/mnt/Storage"
      "/mnt/SSD2/documents"
      "/mnt/SSD2/pics"
      "/mnt/SSD2/vids"
      "/mnt/SSD2/music"
      "/mnt/SSD2/other"
      "/mnt/SSD2/download"
      "/mnt/SSD2/dev"
    ];
    exclude = [
      "/mnt/Storage/Riot"
      "/mnt/Storage/Epic Games"
      "/mnt/Storage/SteamLibrary"
      "/mnt/Storage/Overwatch"
      "/mnt/Storage/Program Files"
      "/mnt/Storage/$RECYCLE.BIN"
      "/mnt/Storage/System Volume Information"
      "node_modules"
      "target"
      ".gradle"
      ".cxx"
      ".venv"
      "venv"
      "__pycache__"
      ".next"
      ".expo"
      ".direnv"
      ".cache"
      ".turbo"
      "Pods"
      "/mnt/SSD2/dev/**/build"
      "/mnt/SSD2/dev/**/dist"
    ];
    timerConfig = {
      OnCalendar = "*-*-* 04:15:00";
      Persistent = true;
      RandomizedDelaySec = "20min";
    };
    pruneOpts = retention ++ ["--group-by host"];
    checkOpts = ["--read-data-subset=1%"];
  };
}
