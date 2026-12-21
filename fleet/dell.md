# dell: laptop, uni notes

- What: same desktop as `grajpap`, minus `fleet.heavy` extras, battery-first, Android tooling included
- Config: `hosts/dell/`, same unstable nixpkgs as the PC
- IP: `192.168.1.126` LAN, `100.65.73.64` tailnet
- SSH in: `ssh dell` (tailnet) / `ssh dell-lan`, user `grajpap`
- Rebuild: `./rebuild.sh`

## Notes

- systemd-boot, single boot: `fleet.bootloader = "systemd-boot"`, do not copy the PC's GRUB setup here.
- Campus eduroam: run `eduroam` (home/scripts/eduroam) once, it owns the NetworkManager profile outside Nix.
- Per-host `fleet.*` settings are declared in `hosts/dell/default.nix`, see that file, not a doc table.

## Role: thin client (plan, 2026-12-17)

Weak hardware (i5-7200U 2c/4t, 7.6 GB RAM, battery at ~45% of design), no money for upgrades. Real work (Bespotted builds, agents) runs on `grajpap` and `lenovo` through T3 Code; dell is the keyboard and screen.

Done:

- Whisper dictation (`home/features/voice.nix`) and ollama are `fleet.heavy` only. Dictation from dell goes through T3 Code on another host.
- VA-API (`intel-media-driver`) plus VA-API flags for Ardia and Helium, so video decodes on the GPU, not the CPU.
- Hyprland blur and shadows off on dell only (`home/rice/hyprland/config.nix`); grajpap keeps them.
- TLP stays as is: `balance_power` with turbo on battery is the right speed/battery trade-off here.
- SSH dell → grajpap: key `~/.ssh/id_ed25519_dell_to_grajpap` (outside Nix, like the lenovo key), `Host grajpap` in `~/.ssh/config` (port 2222), public key in `system/desktop/default.nix`. Works once the PC has rebuilt with it.

Todo:
- Once grajpap is on 24/7 as a server: make it the remote builder for dell (`nix.distributedBuilds` + `nix.buildMachines`), so dell rebuilds only download.
- Link grajpap and lenovo as T3 Code environments on dell.

