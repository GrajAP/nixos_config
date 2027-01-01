{
  lib,
  pkgs,
  ...
}: let
  # Every screen can hold a browser, and this box has 7.7 GB next to production.
  screens = 4;
  idleSeconds = 1800;

  screenServer = pkgs.writeShellApplication {
    name = "agent-screen-server";
    runtimeInputs = with pkgs; [coreutils openbox systemd tigervnc util-linux xauth];
    text = ''
      n="$1"
      dir="$XDG_RUNTIME_DIR/agent-screen"
      export DISPLAY=":$((90 + n))" XAUTHORITY="$dir/$n.xauth"

      rm -f "''${dir:?}/''${n:?}.xauth" "''${dir:?}/''${n:?}.vnc"
      rm -rf "/tmp/agent-screen-profile-''${n:?}"
      touch "$XAUTHORITY"
      xauth -q add "$DISPLAY" . "$(mcookie)"

      Xvnc "$DISPLAY" -geometry 1280x800 -depth 24 -auth "$XAUTHORITY" -nolisten tcp \
        -SecurityTypes None -rfbport -1 -rfbunixpath "$dir/$n.vnc" -rfbunixmode 0600 &
      xvnc=$!
      for _ in {1..100}; do
        if [[ -S "$dir/$n.vnc" ]]; then break; fi
        sleep 0.1
      done
      [[ -S "$dir/$n.vnc" ]]
      openbox &
      systemd-notify --ready

      while kill -0 "$xvnc" 2>/dev/null \
        && (($(date +%s) - $(stat -c %Y "$dir/$n.key") < ${toString idleSeconds})); do
        sleep 15
      done
      # The slice, so the programs on the screen stop with it.
      systemctl --user stop --no-block "agentscreen-$n.slice"
    '';
  };

  agentScreen = pkgs.writeShellApplication {
    name = "agent-screen";
    runtimeInputs = with pkgs; [coreutils imagemagick systemd util-linux wmctrl xclip xdotool];
    text = ''
      usage() {
        cat <<'HELP'
      A private 1280x800 X screen with its own mouse and keyboard for this agent session.

        agent-screen <command...>      run a command on it, the first call starts the screen
        agent-screen chrome [url]      open Chromium with an empty profile, returns at once
        agent-screen shot [file.png]   take a screenshot, print its path
        agent-screen list              screens in use
        agent-screen stop              close this session's screen and everything on it

      -n <name> before the command picks a screen by name instead of by session.
      xdotool, wmctrl, xclip and import work inside: agent-screen xdotool click 1
      A program that stays open goes in the background: agent-screen <command> &
      A screen closes after 30 minutes without a call. 1.5 GB RAM each, ${toString screens} at most.
      HELP
      }

      dir="$XDG_RUNTIME_DIR/agent-screen"
      mkdir -p "$dir"
      key="''${T3CODE_THREAD_ID:-''${CLAUDE_CODE_SESSION_ID:-''${CODEX_THREAD_ID:-}}}"
      if [[ "''${1:-}" == -n ]]; then
        key="''${2:?-n needs a name}"
        shift 2
      fi

      active() { systemctl --user --quiet is-active "agent-screen@$1"; }

      find_screen() {
        for ((n = 1; n <= ${toString screens}; n++)); do
          if active "$n" && [[ "$(<"$dir/$n.key")" == "$key" ]]; then return 0; fi
        done
        return 1
      }

      start_screen() {
        for ((n = 1; n <= ${toString screens}; n++)); do
          if ! active "$n"; then
            printf '%s\n' "$key" >"$dir/$n.key"
            systemctl --user start "agent-screen@$n"
            return 0
          fi
        done
        echo "agent-screen: all ${toString screens} screens are in use, see: agent-screen list" >&2
        return 1
      }

      case "''${1:-}" in
        "" | -h | --help)
          usage
          exit 0
          ;;
        list)
          for ((n = 1; n <= ${toString screens}; n++)); do
            if active "$n"; then
              printf '%s\tDISPLAY=:%s\t%s\tVNC socket %s\n' "$n" "$((90 + n))" "$(<"$dir/$n.key")" "$dir/$n.vnc"
            fi
          done
          exit 0
          ;;
      esac

      if [[ -z "$key" ]]; then
        echo "agent-screen: no session id here, pass -n <name>" >&2
        exit 1
      fi

      exec 9>"$dir/lock"
      flock 9
      if [[ "$1" == stop ]]; then
        if find_screen; then systemctl --user stop "agentscreen-$n.slice"; fi
        exit 0
      fi
      find_screen || start_screen
      touch "$dir/$n.key"
      exec 9>&-

      unset WAYLAND_DISPLAY
      export DISPLAY=":$((90 + n))" XAUTHORITY="$dir/$n.xauth"
      export XDG_SESSION_TYPE=x11 GDK_BACKEND=x11 LIBGL_ALWAYS_SOFTWARE=1

      if [[ "$1" == shot ]]; then
        file="$(realpath -m "''${2:-''${TMPDIR:-/tmp}/agent-screen-$n.png}")"
        import -window root "$file"
        printf '%s\n' "$file"
        exit 0
      fi
      if [[ "$1" == chrome ]]; then
        shift
        chrome="$(printf '%s\n' "$HOME"/.cache/ms-playwright/chromium-*/chrome-linux*/chrome | sort -V | tail -n 1)"
        if [[ ! -x "$chrome" ]]; then
          echo "agent-screen: no Chromium here yet, run: npx playwright install chromium" >&2
          exit 1
        fi
        exec systemd-run --user --quiet --collect --slice="agentscreen-$n.slice" \
          --setenv=DISPLAY --setenv=XAUTHORITY --setenv=XDG_SESSION_TYPE --setenv=LIBGL_ALWAYS_SOFTWARE \
          --setenv=NIX_LD --setenv=NIX_LD_LIBRARY_PATH -- \
          "$chrome" --ozone-platform=x11 --enable-unsafe-swiftshader --user-data-dir="/tmp/agent-screen-profile-$n" --no-first-run \
          --no-default-browser-check --password-store=basic --window-position=0,0 --window-size=1280,780 "$@"
      fi
      exec systemd-run --user --scope --quiet --collect --slice="agentscreen-$n.slice" -- "$@"
    '';
  };
in {
  environment.systemPackages = [agentScreen];

  systemd.user = {
    services."agent-screen@" = {
      description = "Private screen %i for one agent session";
      unitConfig.ConditionUser = "grajpap";
      serviceConfig = {
        Type = "notify";
        NotifyAccess = "all";
        ExecStart = "${lib.getExe screenServer} %i";
        Slice = "agentscreen-%i.slice";
        TimeoutStopSec = 10;
      };
    };

    slices =
      {
        agentscreen.sliceConfig.MemoryMax = "3500M";
      }
      // lib.genAttrs (map (n: "agentscreen-${toString n}") (lib.range 1 screens)) (_: {
        sliceConfig = {
          MemoryMax = "1500M";
          MemorySwapMax = "512M";
        };
      });
  };
}
