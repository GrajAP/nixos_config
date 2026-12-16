# lenovo: 24/7 headless server

- What: Bespotted production (Docker), Nextcloud under `/nextcloud`, restic backups, HTML plan uploads at `/plans`
- Config: `hosts/lenovo/`, nixpkgs 25.11 stable + `unstablePkgs`, no home-manager
- IP: `192.168.1.11` LAN (DHCP reservation on the Funbox, MAC 68:f7:28:47:1a:b7), `100.110.204.8` tailnet
- SSH: `ssh lenovo-user-ts` (or `lenovo-user` on the LAN), user `grajpap`: T3 and dev, no sudo, rootless Docker.
- Admin: `ssh lenovo-admin-ts` (`ssh -l fleetadmin lenovo-user-ts`), the only account with NOPASSWD sudo and the production Docker socket.
- Deploy fleet changes: `ssh lenovo-admin-ts 'git -C /etc/nixos pull --ff-only && nrb'`. The nightly rebuild does not pull.
- Rebuild: `./rebuild.sh` (switches `#lenovo`)
- T3 devices: `hosts/lenovo/modules/t3-devices.nix` keeps a read-only Android
  SDK symlinked at `/home/grajpap/Android/Sdk` so T3's device panel on lenovo
  sees Android (and the USB POCO) with no ANDROID_HOME in the service env.

## Notes

- WiFi is eduroam via `hosts/lenovo/modules/wifi.nix`; credentials go to
  `/var/lib/eduroam/eduroam.env`, never in the repo.
- Health audit details live in this file's history; the box has no battery, dies
  instantly on power loss once a minute passes.
- CPU clock: `cat /sys/devices/system/cpu/intel_pstate/status` must say `active`.
  In `passive` mode the `powersave` governor pins every core at 800 MHz. TLP
  sets the mode at boot and when its config changes
  (`hosts/lenovo/modules/power.nix`); to force it: `sudo systemctl restart tlp`.
  Kernel params and a new kernel still need a reboot: compare
  `/run/booted-system/kernel-params` with `/run/current-system/kernel-params`.
- HTTPS: `https://lenovo.tail138448.ts.net/` via `tailscale serve` + Caddy.
- DNS: systemd-resolved asks 1.1.1.1 and 9.9.9.9 itself, plus the router. Tailscale
  only answers `ts.net`. Check with `resolvectl status`: `tailscale0` must list
  `~ts.net` and must not be a default route. A container started before a DNS
  change keeps its old upstreams until it is restarted.
