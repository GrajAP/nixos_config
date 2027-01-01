{
  lib,
  unstablePkgs,
  ...
}: {
  # ===========================================================================
  # NETWORK: TAILSCALE, MDNS, CADDY, FIREWALL
  # ===========================================================================

  # ---------------------------------------------------------------------------
  # Tailscale: the primary way this box is reached.
  #
  # `client` mode only -- this host consumes an exit node, it does not route for
  # the tailnet. The package comes from unstable, like on the desktops.
  # ---------------------------------------------------------------------------
  services = {
    tailscale = {
      enable = true;
      package = unstablePkgs.tailscale;
      useRoutingFeatures = "client";
    };

    # ---------------------------------------------------------------------------
    # mDNS: lenovo.local on the home LAN
    # ---------------------------------------------------------------------------
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = false; # UDP 5353 is allowed explicitly below
      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
        publish-workstation = true;
      };
    };

    # ---------------------------------------------------------------------------
    # Caddy
    #
    # Plain HTTP by design: tailscale-serve below terminates TLS.
    # ---------------------------------------------------------------------------
    caddy = {
      enable = true;
      virtualHosts = {
        "http://" = {
          extraConfig = ''
            @plans path /plans/*
            handle @plans {
              root * /var/lib/html-plans
              file_server browse
            }
          '';
        };
      };
    };
  };

  # ---------------------------------------------------------------------------
  # HTML plan uploads: scp targets land in /var/lib/html-plans and are served
  # under https://lenovo.tail138448.ts.net/plans/<name>.html through the
  # catch-all vhost above.
  # Owned by grajpap so `scp lenovo-user-ts:...` writes directly; caddy only
  # needs read (755). Same upload folder as desktop agents use fleetwide.
  # ---------------------------------------------------------------------------
  systemd.tmpfiles.rules = [
    "d /var/lib/html-plans 0755 grajpap users"
  ];

  # ---------------------------------------------------------------------------
  # Real HTTPS on the tailnet
  #
  # Caddy cannot obtain a certificate for a `*.ts.net` name on its own, but the
  # tailnet can, and `tailscale serve` can publish Caddy's listener with a valid
  # certificate. This is what makes
  #     https://lenovo.tail138448.ts.net/
  # work from any enrolled device, with no port 443 opened on the LAN.
  #
  # It is published on 8444, not 443: nginx holds 443 for the Bespotted operator
  # panel and passes this name through untouched (services.bespotted.admin), so
  # the URL above still has no port in it.
  #
  # Verified working: returns 200 with a valid LE certificate.
  #
  # Requires HTTPS enabled for the tailnet in the Tailscale admin console. If it
  # is not, this unit fails once at boot and logs the reason; nothing else is
  # affected.
  # ---------------------------------------------------------------------------
  systemd.services.tailscale-serve = {
    description = "Publish Caddy over HTTPS on the tailnet (MagicDNS + real cert)";
    wantedBy = ["multi-user.target"];
    after = [
      "network-online.target"
      "tailscaled.service"
      "caddy.service"
    ];
    wants = ["network-online.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # A switch restarts tailscaled and this unit together, and `serve` fails
      # with "unexpected state: NoState" until the daemon has reconnected.
      ExecStartPre = "${lib.getExe' unstablePkgs.tailscale "tailscale"} wait";
      ExecStart = "${lib.getExe' unstablePkgs.tailscale "tailscale"} serve --bg --https=8444 http://127.0.0.1:80";
      ExecStop = "${lib.getExe' unstablePkgs.tailscale "tailscale"} serve --https=8444 off";
      # Without working IPv4 tailscaled took 2.5 minutes to connect after a boot.
      TimeoutStartSec = 300;
    };
  };

  # ---------------------------------------------------------------------------
  # Firewall
  #
  # Reachability, in full:
  #   tailscale0  trusted -- every port, by design (it is the admin path)
  #   LAN         TCP 22 (key-only)
  #   everything else on the LAN is refused and logged
  #
  # docker0 is not trusted: a container that must reach the *host* needs a port
  # opened here explicitly. Caddy is reached through tailscale-serve above.
  # ---------------------------------------------------------------------------
  networking.firewall = {
    enable = true;
    trustedInterfaces = ["tailscale0"];
    checkReversePath = "loose"; # required for Docker's NAT to work
    # Refused connections are already logged by the firewall's own log-refuse
    # rule (chain nixos-fw-log-refuse); there is no option to turn that on.
    allowedTCPPorts = [
      22 # SSH, key-only
    ];
    allowedUDPPorts = [
      5353 # mDNS
    ];
  };

  # Tailscale's own UDP port is added automatically by the tailscale module.
}
