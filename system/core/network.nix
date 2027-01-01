{
  pkgs,
  lib,
  config,
  ...
}: let
  dnscrypt = config.services.dnscrypt-proxy.enable;
  tailnetInterface = config.services.tailscale.interfaceName;
  inherit (lib) mkIf;
in {
  environment.systemPackages = with pkgs; [speedtest-cli bandwhich];
  networking = {
    nameservers = ["1.1.1.1" "1.0.0.1"];
    dhcpcd.extraConfig = mkIf dnscrypt "nohook resolv.conf";
    networkmanager = {
      enable = true;
      unmanaged = ["docker0" "rndis0"];
      dns = mkIf dnscrypt "none";
      wifi = {
        # EAP-TTLS (eduroam) rejects a randomized MAC address, so hosts that
        # join campus wifi set fleet.wifiRandomMac to false.
        macAddress =
          if config.fleet.wifiRandomMac
          then "random"
          else "preserve";
        powersave = true;
      };
    };
    firewall = {
      enable = true;
      allowPing = false;
      logReversePathDrops = true;
      interfaces.${tailnetInterface}.allowedTCPPorts = [22 8081];
    };
  };

  # encrypted dns
  services.dnscrypt-proxy = {
    enable = true;
    settings = {
      ipv6_servers = true;
      require_dnssec = true;

      sources.public-resolvers = {
        urls = [
          "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md"
          "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
        ];
        cache_file = "/var/lib/dnscrypt-proxy2/public-resolvers.md";
        minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
      };
    };
  };

  # The GitHub runners' service containers leave orphaned volumes and build cache
  # behind, enough to fill the root disk. Cap the cache here; the volumes are
  # swept by docker-prune-orphans below.
  virtualisation.docker = {
    enable = !config.fleet.lean;
    enableOnBoot = false;
    daemon.settings.builder.gc = {
      enabled = true;
      defaultKeepStorage = "20GB";
    };
  };

  services.tailscale.enable = true;

  systemd = {
    services = {
      dnscrypt-proxy-timesync-restart = mkIf dnscrypt {
        description = "Restart dnscrypt-proxy after clock synchronization";
        wantedBy = ["time-sync.target"];
        after = ["time-sync.target"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.systemd}/bin/systemctl try-restart dnscrypt-proxy.service";
        };
      };

      # Not virtualisation.docker.autoPrune: that runs `docker system prune`,
      # which also deletes stopped containers, and with them the anonymous
      # volumes a stopped compose stack still needs. `volume prune` only takes
      # anonymous volumes that no container, running or stopped, refers to.
      docker-prune-orphans = mkIf config.virtualisation.docker.enable {
        description = "Remove orphaned anonymous Docker volumes and dangling images";
        after = ["docker.service"];
        serviceConfig = {
          Type = "oneshot";
          # Docker is socket-activated; do not start it on a laptop just to prune.
          ExecCondition = "${pkgs.systemd}/bin/systemctl is-active --quiet docker.service";
          ExecStart = [
            "${config.virtualisation.docker.package}/bin/docker volume prune -f"
            "${config.virtualisation.docker.package}/bin/docker image prune -f"
          ];
        };
      };

      # slows down boot time
      NetworkManager-wait-online.enable = false;
    };

    timers.docker-prune-orphans = mkIf config.virtualisation.docker.enable {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "weekly";
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
    };
  };
}
