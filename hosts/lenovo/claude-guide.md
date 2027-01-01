# This machine: lenovo

- NixOS 26.11, headless, 4 cores, 7.7 GB RAM. Production (Bespotted, Nextcloud) runs here too, don't slow it down.
- Missing command: `nix shell nixpkgs#<package> -c <command>`. No apt, no `npm -g`, no `pip install` outside a venv.
- Before a big build, emulator or several browsers run `free -m`. Under 2 GB available: one thing at a time.
- Clicking in a GUI or a headed browser: `agent-screen chrome <url>` or `agent-screen <command>`, your own screen with its own mouse. Details: `agent-screen --help`.
- Scratch files go in your session's scratch folder. Session folders in `/tmp/claude-1000` untouched for 2 days are deleted every night.
- `sudo` needs no password. Production containers are under `sudo docker`, plain `docker` is the dev daemon.
- This box restarts itself after a kernel panic or a hang. `last -x reboot` tells you if it happened.
