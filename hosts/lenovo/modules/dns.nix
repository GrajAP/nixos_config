_: {
  # ===========================================================================
  # DNS: a local resolver that asks public resolvers itself
  #
  # systemd-resolved owns resolv.conf. It asks the servers below and the router's
  # DHCP one in parallel, and Tailscale only answers `ts.net`, so a broken
  # tailscaled costs tailnet names and nothing else. Docker reads the same
  # upstream list, so containers follow.
  # ===========================================================================
  networking.nameservers = [
    "1.1.1.1" # Cloudflare
    "9.9.9.9" # Quad9
  ];

  services.resolved = {
    enable = true;
    settings.Resolve = {
      FallbackDNS = [
        "1.0.0.1"
        "149.112.112.112"
      ];
      # avahi (network.nix) owns mDNS, and nothing here speaks LLMNR.
      LLMNR = "false";
      MulticastDNS = "no";
    };
  };

  # tailscaled picks its DNS mode once, at start. If resolved is not up yet it
  # falls back to rewriting /etc/resolv.conf itself.
  systemd.services.tailscaled = {
    after = ["systemd-resolved.service"];
    wants = ["systemd-resolved.service"];
  };
}
