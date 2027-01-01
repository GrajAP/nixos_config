# dell: laptop, uni notes

- What: same desktop as `grajpap`, minus `fleet.heavy` extras, battery-first, no Android SDK
- Config: `hosts/dell/`, same unstable nixpkgs as the PC
- IP: `192.168.1.126` LAN, `100.65.73.64` tailnet
- SSH in: `ssh dell` (tailnet) / `ssh dell-lan`, user `grajpap`
- Rebuild: `./rebuild.sh`

## Notes

- systemd-boot, single boot: `fleet.bootloader = "systemd-boot"`, do not copy the PC's GRUB setup here.
- The boot menu is skipped. Hold Space at power-on to pick an older generation.
- Login is the lock screen drawn by Quickshell in cage (`system/wayland/greeter.nix`). If it fails to start, tuigreet takes over.
- Boot, measured 2027-01-01: 26 s, of which the BIOS takes 6.5 s. `/boot` is an automount, Home Manager no longer holds back the login screen, and greetd no longer waits for the other boot jobs.
- Campus eduroam: run `eduroam` (home/scripts/eduroam) once, it owns the NetworkManager profile outside Nix.
- Per-host `fleet.*` settings are declared in `hosts/dell/default.nix`, see that file, not a doc table.

## Role: thin client (plan, 2026-12-17)

Weak hardware (i5-7200U 2c/4t, 7.6 GB RAM, battery at ~45% of design), no money for upgrades. Real work (Bespotted builds, agents) runs on `grajpap` and `lenovo` through T3 Code; dell is the keyboard and screen.

Done:

- Whisper dictation (`home/features/voice.nix`) and ollama are `fleet.heavy` only. Dictation from dell goes through T3 Code on another host.
- VA-API (`intel-media-driver`) plus VA-API flags for Ardia, so video decodes on the GPU, not the CPU.
- Ardia (nightly) is the only browser. Its frame color is not in Nix, it belongs to the browser profile: `ardia call profiles.setLook`, now a solid `#060c0f` like the bar.
- Hyprland blur and shadows off (`fleet.laptop`); grajpap keeps them.
- Smooth first, battery second. CPU on battery: `balance_performance` capped at 80% (no turbo). On the charger: `performance` with turbo.
- Hyprland and Quickshell get 10x the CPU weight of apps and 512 MB protected from swap (`session.slice`), so a busy browser does not drop their frames.
- TLP on battery: PCIe runtime PM on (`RUNTIME_PM_ON_BAT = "auto"`). On the charger wifi power saving is off, for lower latency to grajpap and lenovo.
- On battery the screen turns off after 5 minutes idle (`IdleMonitor` in `home/rice/quickshell/shell.qml`), unless a video is playing.
- Store GC, store optimise and fstrim run only on the charger. T3 Code looks for updates every 12 h, not every 30 min.
- Ardia follows the nightly channel here only: plain `./rebuild.sh` on dell pulls the newest upstream pin into `apps/ardia/nightly.json`. `ARDIA_HOLD=1 ./rebuild.sh` keeps the current pin, for a broken nightly.
- T3 Code starts with the session, nothing else does (`fleet.autostart = false`).
- Agents run on grajpap and lenovo: both are linked as T3 Code environments. Pick one of them for a new thread, not dell.
- `./rebuild.sh` builds on grajpap when it answers over SSH (`grajpap-builder` in `hosts/dell/default.nix`), otherwise here. It needs no trust change on the PC: the PC builds the whole system and root on dell copies it back.
- Lid closed on battery: suspend, then hibernate to the disk swap after 2 h.
- No VS Code, Zed, LibreOffice, Krita, Postman, Antigravity, Google Cloud SDK, Wine or Android emulator: all `fleet.heavy`. No Android SDK either (only adb and scrcpy), `EDITOR` is nvim.
- Wispr Flow starts by hand only: its autostart unit is masked with `fleet.autostart = false`.
- `fleet.lean = true`: no Spotify, Kanata or auto-shutdown timer (nor their bar buttons), no OBS, Audacity, EasyEffects, Guitarix, Crosspipe, Calf or Solaar, no Docker, Java, aider or speech synthesis, and Vesktop instead of Ferdium (Super+D). The power button opens the power menu, Caps Lock is Esc.
- Night light is 5500 K, not 3000 K: the panel is too dim even at full backlight. The moon button in the bar has a slider that overrides it (`~/.local/state/night-light/temperature`), on every desktop.
- Measured on battery 2026-12-23: 48 Hz instead of 60 Hz saves nothing. The CPU package takes 1-1.5 W of about 7 W.
- zram swap is 100% of RAM: it compresses about 4:1, and at 50% it overflowed to the SATA disk.
- SSH dell → grajpap: key `~/.ssh/id_ed25519_dell_to_grajpap` (outside Nix, like the lenovo key), `Host grajpap` in `~/.ssh/config` (port 2222), public key in `system/desktop/default.nix`. Works once the PC has rebuilt with it.

Todo:
- The 50/80% charge thresholds do nothing: the BIOS has an admin password and refuses them. Clear the password, or set the limit in the BIOS.

