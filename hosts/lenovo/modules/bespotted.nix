{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.bespotted;
  secretsDir = "${cfg.stateDir}/secrets";
  stageDir = "${cfg.stateDir}/backup-stage";
  mediaMirrorDir = "${cfg.stateDir}/backup-media";
  offsiteEnvFile = "${secretsDir}/offsite-r2.env";
  envFile = "${secretsDir}/production.env";
  docker = lib.getExe config.virtualisation.docker.package;

  # compose.production.yml was sized for the PC (8 CPUs, 4 GiB per service).
  # Docker refuses `cpus` above the host's core count, so this box needs its own
  # limits. The guard keeps the 2-CPU/2-GiB budget its benchmark passed with.
  composeOverride = pkgs.writeText "bespotted-compose.lenovo.yml" (builtins.toJSON {
    services = {
      postgres = {
        cpus = 2.0;
        mem_limit = "1g";
      };
      api = {
        cpus = 3.0;
        mem_limit = "2g";
        networks.egress6 = {};
      };
      moderation-pl = {
        cpus = 2.0;
        mem_limit = "2g";
      };
    };
    # An extra IPv6 egress network keeps Clerk, R2 and push reachable when the
    # ISP drops IPv4 (Orange did on 2026-12-17). Docker NATs the ULA range out.
    networks.egress6 = {
      driver = "bridge";
      enable_ipv6 = true;
    };
  });

  compose = lib.concatStringsSep " " [
    docker
    "compose"
    "--project-directory ${cfg.appDir}"
    "--env-file ${envFile}"
    "--file ${cfg.appDir}/compose.production.yml"
    "--file ${composeOverride}"
  ];

  tunnelConfig = pkgs.writeText "bespotted-cloudflared.yml" (builtins.toJSON {
    tunnel = cfg.tunnelId;
    credentials-file = "/run/credentials/bespotted-tunnel.service/tunnel.json";
    no-autoupdate = true;
    ingress =
      [
        {
          inherit (cfg) hostname;
          path = "^/metrics(?:/.*)?$";
          service = "http_status:404";
        }
        {
          inherit (cfg) hostname;
          service = "http://127.0.0.1:${toString cfg.originPort}";
        }
      ]
      ++ lib.optional cfg.web.enable {
        inherit (cfg.web) hostname;
        service = "http://127.0.0.1:${toString cfg.web.port}";
      }
      ++ [
        {service = "http_status:404";}
      ];
  });

  healthCheck = pkgs.writeShellScriptBin "bespotted-health" ''
    set -eu
    ${lib.optionalString (!cfg.standby) ''
      ${lib.getExe pkgs.curl} -fsS -m 10 -o /dev/null http://127.0.0.1:${toString cfg.originPort}/health/ready
    ''}
    ${lib.getExe pkgs.curl} -fsS -m 15 -o /dev/null https://${cfg.hostname}/health/ready
    ${config.serverAlerts.posthogEvent}/bin/server-posthog-event server_heartbeat bespotted || true
    # After the heartbeat, so a web outage still alerts but never hides a
    # healthy API from the heartbeat.
    ${lib.optionalString cfg.web.enable ''
      ${lib.getExe pkgs.curl} -fsS -m 10 -o /dev/null http://127.0.0.1:${toString cfg.web.port}/
      ${lib.getExe pkgs.curl} -fsS -m 15 -o /dev/null https://${cfg.web.hostname}/
    ''}
  '';

  # R2 is the only copy of the media and the API's own token can delete from it,
  # so it is pulled into restic, whose snapshots a later deletion cannot touch.
  # The secret goes through the environment, never the command line. A failure
  # must not cost the database dump, so it is reported after restic has run.
  mediaMirror = pkgs.writeShellScript "bespotted-media-mirror" ''
    set -eu
    install -d -m 0700 ${mediaMirrorDir}
    value() { sed -n "s/^$1=//p" ${envFile} | tail -n 1; }
    [ "$(value MEDIA_STORAGE_BACKEND)" = r2 ] || exit 0
    RCLONE_CONFIG_R2_TYPE=s3 \
      RCLONE_CONFIG_R2_PROVIDER=Cloudflare \
      RCLONE_CONFIG_R2_ENDPOINT="$(value R2_ENDPOINT)" \
      RCLONE_CONFIG_R2_ACCESS_KEY_ID="$(value R2_ACCESS_KEY_ID)" \
      RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$(cat "$(value R2_SECRET_ACCESS_KEY_FILE_HOST)")" \
      ${lib.getExe pkgs.rclone} sync "r2:$(value R2_BUCKET)" ${mediaMirrorDir} \
      --config /dev/null --s3-no-check-bucket --fast-list --transfers 4
  '';

  # pg_dump through the running container, then prove the archive is readable
  # before restic stores it.
  backupRun = pkgs.writeShellScriptBin "bespotted-backup" ''
    set -eu
    umask 0077
    install -d -m 0700 ${stageDir}
    media_status=0
    ${pkgs.coreutils}/bin/timeout 90m ${mediaMirror} || media_status=$?
    dump=${stageDir}/bespotted.dump
    rm -f "$dump"
    # The privacy policy promises that the day's guest key is gone after the day,
    # so no backup may keep it.
    ${compose} exec -T postgres pg_dump -U bespotted -d bespotted -Fc \
      --exclude-table-data='*.guest_view_salts' > "$dump"
    ${compose} exec -T postgres pg_restore --list < "$dump" > /dev/null
    ${lib.getExe pkgs.restic} -r ${lib.escapeShellArg config.backup.resticRepository} backup \
      ${stageDir} \
      ${secretsDir} \
      ${mediaMirrorDir} \
      /var/lib/docker/volumes/bespotted_uploads_prod/_data \
      --tag bespotted \
      --tag "$(hostname)"
    if [ "$media_status" -ne 0 ]; then
      echo "bespotted-backup: copying the R2 media failed, status $media_status" >&2
      exit "$media_status"
    fi
  '';

  # lenovo and its mirror on the PC share a house, so a fire or a burglary takes
  # both. restic already encrypts this repository, and its files never change
  # once written, so --immutable can only add to the copy. A sync would carry a
  # wiped repository offsite. Old Bespotted snapshots are instead forgotten on
  # each side by restic, because the privacy policy promises 30 days. The local
  # forget runs first, or the copy would bring expired data back.
  # --group-by "" matters: by default each set of paths keeps its own newest
  # snapshot, so snapshots from an older layout would never expire.
  bespottedForget = "forget --tag bespotted --group-by '' --keep-within 30d --prune --retry-lock 15m --no-cache";
  offsiteCopy = pkgs.writeShellScript "bespotted-offsite-copy" ''
    set -eu
    set -a
    . ${offsiteEnvFile}
    set +a
    # Drops only locks whose process is gone. A leftover one blocks every prune.
    ${lib.getExe pkgs.restic} -r ${lib.escapeShellArg config.backup.resticRepository} unlock --no-cache
    ${lib.getExe pkgs.restic} -r ${lib.escapeShellArg config.backup.resticRepository} ${bespottedForget}
    ${lib.getExe pkgs.rclone} copy ${lib.escapeShellArg config.backup.resticRepository} \
      "offsite:$OFFSITE_BUCKET/restic" \
      --config /dev/null --s3-no-check-bucket --immutable --exclude "locks/**" --transfers 4
    export AWS_ACCESS_KEY_ID="$RCLONE_CONFIG_OFFSITE_ACCESS_KEY_ID"
    export AWS_SECRET_ACCESS_KEY="$RCLONE_CONFIG_OFFSITE_SECRET_ACCESS_KEY"
    offsite="s3:$RCLONE_CONFIG_OFFSITE_ENDPOINT/$OFFSITE_BUCKET/restic"
    ${lib.getExe pkgs.restic} -r "$offsite" unlock --no-cache
    exec ${lib.getExe pkgs.restic} -r "$offsite" ${bespottedForget}
  '';

  # Sent on every location: add_header in a location replaces inherited ones.
  # Content-Security-Policy stays Report-Only until a logged-in session shows no
  # violations; web.enforceCsp then turns it on. The map loads OpenFreeMap first
  # and falls back to the API. Media comes through the API, which redirects to
  # signed R2 URLs. PostHog EU receives web analytics only after opt-in.
  webCsp = lib.concatStringsSep "; " [
    "default-src 'self'"
    "script-src 'self' https://clerk.be-spotted.org https://challenges.cloudflare.com"
    "style-src 'self' 'unsafe-inline'"
    "img-src 'self' data: blob: https://api.be-spotted.org https://*.eu.r2.cloudflarestorage.com https://img.clerk.com https://images.clerk.dev"
    "media-src 'self' blob: https://api.be-spotted.org https://*.eu.r2.cloudflarestorage.com"
    "connect-src 'self' https://api.be-spotted.org https://tiles.openfreemap.org https://clerk.be-spotted.org https://photon.komoot.io https://*.eu.r2.cloudflarestorage.com https://eu.i.posthog.com"
    "worker-src 'self' blob:"
    "frame-src https://clerk.be-spotted.org https://challenges.cloudflare.com"
    "font-src 'self' data:"
    "manifest-src 'self'"
    "object-src 'none'"
    "base-uri 'self'"
    "form-action 'self' https://clerk.be-spotted.org"
    "frame-ancestors 'none'"
  ];
  webSecurityHeaders = ''
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "DENY" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header Permissions-Policy "camera=(self), geolocation=(self), microphone=()" always;
    add_header ${
      if cfg.web.enforceCsp
      then "Content-Security-Policy"
      else "Content-Security-Policy-Report-Only"
    } "${webCsp}" always;
  '';

  alertOnFailure = name: ["server-alert@${name}.service"];

  # A nightly job that needs the network runs once a day, so one bad minute
  # (the router reconnecting, a DNS outage) would cost the whole day's copy.
  # Three more tries, 20 minutes apart, then it stays failed until the next
  # night. Every failed try still alerts.
  retryLater = {
    startLimitBurst = 4;
    startLimitIntervalSec = 6 * 60 * 60;
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "20min";
    };
  };
in {
  options.services.bespotted = {
    enable = lib.mkEnableOption "the Bespotted production API, database, moderation guard and tunnel";

    standby = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        The API, database and guard run on another host for now (bespotted_codex
        docs/CAMPAIGN_HOSTING.md). The compose stack stays down here: nothing
        starts it, not the boot, a rebuild or the backup. The tunnel, the web
        app and the panel stay up. Two APIs with the production secrets must
        never run at once: the one with the older database would delete the
        other's new media from R2 as orphans.
        Switching this on stops a running stack at the next rebuild, so take
        the database dump first.
      '';
    };

    appDir = lib.mkOption {
      type = lib.types.path;
      default = "/opt/bespotted";
      description = ''
        `git archive` of the deployed bespotted_codex commit. Only
        compose.production.yml and backend/ are read; the API image itself is
        loaded beforehand as bespotted-api:production.
      '';
    };

    stateDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/bespotted";
      description = "Root-only state: secrets/ (env file, Clerk, R2, tunnel), models/, backup-stage/.";
    };

    originPort = lib.mkOption {
      type = lib.types.port;
      default = 8790;
      description = ''
        Loopback port of the API. Must match BESPOTTED_ORIGIN_PORT in the env
        file. 8788/8789 are taken by development backends on this box.
      '';
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = "api.be-spotted.org";
    };

    tunnelId = lib.mkOption {
      type = lib.types.str;
      description = "Cloudflare Tunnel UUID; its credentials JSON lives at secrets/cloudflared-tunnel.json.";
    };

    web = {
      enable = lib.mkEnableOption "the static Bespotted web app behind the same tunnel";

      hostname = lib.mkOption {
        type = lib.types.str;
        default = "app.be-spotted.org";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 8791;
        description = "Loopback port of the nginx site that serves the web build.";
      };

      enforceCsp = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enforce the Content-Security-Policy instead of only reporting violations in the browser console.";
      };

      root = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/bespotted-web/current";
        description = ''
          `npm run build:production` output of bespotted_codex/webapp, copied
          here by hand (see webapp/README.md in that repo). Not built by Nix:
          the build bakes in the public Clerk key and API URL.
        '';
      };
    };

    admin = {
      enable = lib.mkEnableOption "the operator panel, reachable only inside the tailnet";

      hostname = lib.mkOption {
        type = lib.types.str;
        default = "admin.be-spotted.org";
        description = "Its DNS record points at this host's Tailscale address, so the name resolves for everyone but answers only tailnet devices.";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 9443;
        description = "Loopback HTTPS port of the panel's nginx site. People reach it on 443 through the SNI switch below.";
      };

      tailnetHttps = lib.mkOption {
        type = lib.types.str;
        example = "100.110.204.8:8444";
        description = ''
          Where `tailscale serve` publishes this host's own `*.ts.net` HTTPS
          site. Production Clerk refuses an origin with a port, so the panel
          needs 443. nginx owns 443, reads the
          TLS server name without decrypting and passes every name but the
          panel's on to this address, so the `*.ts.net` URLs stay as they were.
        '';
      };

      root = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/bespotted-admin/current";
        description = "`npm run build:production` output of bespotted_codex/admin, copied here by hand like the web build.";
      };

      acmeEmail = lib.mkOption {
        type = lib.types.str;
        default = "kontakt@be-spotted.org";
        description = "Contact address for the Let's Encrypt account.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    systemd = {
      tmpfiles.rules =
        [
          "d ${cfg.stateDir} 0700 root root -"
          "d ${secretsDir} 0700 root root -"
          "d ${stageDir} 0700 root root -"
          "d ${mediaMirrorDir} 0700 root root -"
          "d ${dirOf config.serverAlerts.posthogKeyFile} 0700 root root -"
        ]
        ++ lib.optional cfg.web.enable "d ${dirOf cfg.web.root} 0755 root root -"
        ++ lib.optional cfg.admin.enable "d ${dirOf cfg.admin.root} 0755 root root -";

      services = {
        bespotted-production = {
          description = "Bespotted production API, PostgreSQL and Polish moderation guard";
          wantedBy = lib.optional (!cfg.standby) "multi-user.target";
          # A path that never exists: in standby every start is skipped, also
          # one pulled in by another unit or typed by hand.
          unitConfig = lib.mkIf cfg.standby {ConditionPathExists = "/var/empty/bespotted-standby-off";};
          requires = ["docker.service"];
          after = [
            "docker.service"
            "network-online.target"
          ];
          wants = ["network-online.target"];
          onFailure = alertOnFailure "bespotted-production";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStartPre = "${compose} config --quiet";
            ExecStart = "${compose} up --detach --wait --wait-timeout 600";
            ExecReload = "${compose} up --detach --wait --wait-timeout 600";
            ExecStop = "${compose} stop --timeout 30";
            TimeoutStartSec = "15min";
            TimeoutStopSec = "90s";
          };
        };

        bespotted-tunnel = {
          description = "Cloudflare Tunnel for ${cfg.hostname}";
          wantedBy = ["multi-user.target"];
          after = [
            "network-online.target"
            "bespotted-production.service"
          ];
          wants = ["network-online.target"];
          onFailure = alertOnFailure "bespotted-tunnel";
          startLimitIntervalSec = 0;
          serviceConfig = {
            ExecStart = "${lib.getExe pkgs.cloudflared} tunnel --edge-ip-version auto --config ${tunnelConfig} run";
            LoadCredential = "tunnel.json:${secretsDir}/cloudflared-tunnel.json";
            DynamicUser = true;
            Restart = "always";
            RestartSec = "5s";
            NoNewPrivileges = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
          };
        };

        bespotted-health = {
          description = "Probe the Bespotted API locally and through the public tunnel";
          after = ["bespotted-tunnel.service"];
          onFailure = alertOnFailure "bespotted-health";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${healthCheck}/bin/bespotted-health";
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectHome = true;
            ProtectSystem = "strict";
          };
        };

        bespotted-backup = {
          description = "restic backup of the Bespotted database, uploads and secrets";
          after = [
            "bespotted-production.service"
            "restic-repository.service"
          ];
          requires = lib.optional (!cfg.standby) "bespotted-production.service";
          onFailure = alertOnFailure "bespotted-backup";
          path = [
            pkgs.coreutils
            pkgs.inetutils
          ];
          environment.RESTIC_PASSWORD_FILE = "/var/lib/restic/password";
          inherit (retryLater) startLimitBurst startLimitIntervalSec;
          serviceConfig =
            {
              Type = "oneshot";
              User = "root"; # sets HOME, restic fails without a cache directory
              ExecStart = "${backupRun}/bin/bespotted-backup";
              ExecStopPost = "${pkgs.coreutils}/bin/rm -f ${stageDir}/bespotted.dump";
            }
            // retryLater.serviceConfig;
        };

        bespotted-offsite = {
          description = "Copy the encrypted restic repository outside the house";
          after = ["bespotted-backup.service" "network-online.target"];
          wants = ["network-online.target"];
          unitConfig.ConditionPathExists = offsiteEnvFile;
          onFailure = alertOnFailure "bespotted-offsite";
          environment.RESTIC_PASSWORD_FILE = "/var/lib/restic/password";
          inherit (retryLater) startLimitBurst startLimitIntervalSec;
          serviceConfig =
            {
              Type = "oneshot";
              ExecStart = offsiteCopy;
            }
            // retryLater.serviceConfig;
        };
      };

      timers = {
        bespotted-health = {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnBootSec = "10min";
            OnUnitActiveSec = "5min";
          };
        };

        # In standby the database is on the other host, which takes its own
        # dumps; a run here would have nothing to dump.
        bespotted-backup = {
          wantedBy = lib.optional (!cfg.standby) "timers.target";
          timerConfig = {
            OnCalendar = "*-*-* 03:10:00";
            RandomizedDelaySec = "10m";
            Persistent = true;
          };
        };

        # After restic's 03:00-05:30 backup and prune window.
        bespotted-offsite = {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnCalendar = "*-*-* 06:00:00";
            RandomizedDelaySec = "20m";
            Persistent = true;
          };
        };
      };
    };

    # A single-page app: unknown paths (/sso-callback, /spots/<id>) fall back to
    # index.html, hashed assets are cached for a year, index.html never.
    services.nginx = lib.mkMerge [
      (lib.mkIf cfg.web.enable {
        enable = true;
        additionalModules = [pkgs.nginxModules.brotli];
        virtualHosts.bespotted-web = {
          serverName = cfg.web.hostname;
          listen = [
            {
              addr = "127.0.0.1";
              inherit (cfg.web) port;
              ssl = false;
            }
          ];
          inherit (cfg.web) root;
          # Cloudflare reports how the visitor connected. A plain HTTP page could be
          # rewritten by anyone on the network, for example on campus Wi-Fi.
          extraConfig = ''
            if ($http_x_forwarded_proto = "http") {
              return 308 https://${cfg.web.hostname}$request_uri;
            }
            # The web build ships a .br and a .gz next to every text file.
            brotli_static on;
            gzip_static on;
            gzip_vary on;
          '';
          locations = {
            "/" = {
              tryFiles = "$uri /index.html";
              extraConfig = ''
                add_header Cache-Control "no-cache";
                ${webSecurityHeaders}
              '';
            };
            "/assets/".extraConfig = ''
              add_header Cache-Control "public, max-age=31536000, immutable";
              ${webSecurityHeaders}
            '';
            # A shared post link: link-preview crawlers get the API's small page
            # with that post's Open Graph tags, people get the app as before.
            # proxy_pass is not allowed inside "if", hence the 418 hop.
            "~ ^/spots/[A-Za-z0-9_-]+$".extraConfig = ''
              error_page 418 = @bespotted_spot_preview;
              if ($bespotted_preview_bot) {
                return 418;
              }
              add_header Cache-Control "no-cache";
              ${webSecurityHeaders}
              try_files /index.html =404;
            '';
            # With the API down a crawler gets the app's generic preview, not a 502.
            "@bespotted_spot_preview".extraConfig = ''
              rewrite ^/spots/([A-Za-z0-9_-]+)$ /share/spots/$1 break;
              proxy_pass http://127.0.0.1:${toString cfg.originPort};
              proxy_intercept_errors on;
              error_page 500 502 503 504 = /index.html;
            '';
          };
        };
        appendHttpConfig = ''
          map $http_user_agent $bespotted_preview_bot {
            default 0;
            "~*(facebookexternalhit|Facebot|Twitterbot|Slackbot|Discordbot|WhatsApp|TelegramBot|LinkedInBot|Applebot|Signal|Mastodon|redditbot|SkypeUriPreview|Embedly|vkShare)" 1;
          }
        '';
      })
      (lib.mkIf cfg.admin.enable {
        enable = true;
        # The firewall trusts only tailscale0 and does not open 443, and this
        # server refuses sources outside the tailnet ranges as well. It listens
        # on every address, not the Tailscale one: a bind to an address that is
        # not up yet at boot would stop nginx and take the public web app down.
        streamConfig = ''
          map $ssl_preread_server_name $bespotted_tailnet_tls {
            ${cfg.admin.hostname} 127.0.0.1:${toString cfg.admin.port};
            default ${cfg.admin.tailnetHttps};
          }
          server {
            listen 0.0.0.0:443;
            listen [::]:443;
            allow 100.64.0.0/10;
            allow fd7a:115c:a1e0::/48;
            allow 127.0.0.1;
            allow ::1;
            deny all;
            ssl_preread on;
            proxy_pass $bespotted_tailnet_tls;
          }
        '';
        virtualHosts.bespotted-admin = let
          # nginx drops inherited add_header lines in a block that sets its own,
          # so every location repeats them.
          headers = ''
            add_header Strict-Transport-Security "max-age=31536000" always;
            add_header X-Content-Type-Options "nosniff" always;
            add_header X-Frame-Options "DENY" always;
            add_header Referrer-Policy "no-referrer" always;
            add_header X-Robots-Tag "noindex, nofollow" always;
          '';
          api = ''
            proxy_pass http://127.0.0.1:${toString cfg.originPort};
            proxy_set_header Host $host;
            proxy_set_header X-Forwarded-For $remote_addr;
            proxy_set_header X-Forwarded-Proto https;
          '';
        in {
          serverName = cfg.admin.hostname;
          listen = [
            {
              addr = "127.0.0.1";
              inherit (cfg.admin) port;
              ssl = true;
            }
          ];
          useACMEHost = cfg.admin.hostname;
          onlySSL = true;
          inherit (cfg.admin) root;
          # The panel's build ships a .gz next to every text asset. Nothing was
          # compressed before: nginx compresses only HTML by default.
          extraConfig = ''
            gzip_static on;
            gzip on;
            gzip_vary on;
            gzip_types text/css application/javascript text/javascript application/json image/svg+xml;
            # The lab's image tester uploads pictures up to 10 MB, which is
            # nginx's default limit before the request body's own overhead.
            client_max_body_size 12m;
          '';
          locations = {
            "/" = {
              tryFiles = "$uri /index.html";
              extraConfig = ''
                add_header Cache-Control "no-cache";
                ${headers}
              '';
            };
            "/assets/".extraConfig = ''
              add_header Cache-Control "public, max-age=31536000, immutable";
              ${headers}
            '';
            "/api/".extraConfig = api;
            "/uploads/".extraConfig = api;
          };
        };
      })
    ];

    # The operator panel can ban people and read private data, so it gets two
    # gates: the network (tailnet only, enforced where nginx accepts 443) and the
    # operator's Clerk login, which the API checks against ADMIN_USER_IDS.
    security.acme = lib.mkIf cfg.admin.enable {
      acceptTerms = true;
      certs.${cfg.admin.hostname} = {
        email = cfg.admin.acmeEmail;
        # DNS-01: the name points at a private address, so HTTP-01 cannot work.
        dnsProvider = "cloudflare";
        credentialFiles.CF_DNS_API_TOKEN_FILE = "${secretsDir}/cloudflare-dns-token";
        group = config.services.nginx.group;
      };
    };
  };
}
