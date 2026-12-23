# The night temperature picked in the bar overrides the Nix default. The file
# outlives reboots and rebuilds; "reset" goes back to the default.
state_file="${XDG_STATE_HOME:-$HOME/.local/state}/night-light/temperature"

valid() {
  [[ "$1" =~ ^[0-9]{4}$ ]] && ((10#$1 >= 2500 && 10#$1 <= 6500))
}

restart() {
  systemctl --user restart wlsunset.service
}

case "${1:-}" in
  run)
    day="$2"
    night="$3"
    shift 3
    saved="$(cat "$state_file" 2>/dev/null || true)"
    if valid "$saved"; then
      night="$saved"
    fi
    # wlsunset refuses to start unless the day value is the higher one.
    if ((day <= night)); then
      day=$((night + 1))
    fi
    exec wlsunset -T "$day" -t "$night" "$@"
    ;;
  set)
    if ! valid "${2:-}"; then
      printf 'night-light: expected a temperature from 2500 to 6500\n' >&2
      exit 2
    fi
    mkdir -p "$(dirname "$state_file")"
    printf '%s\n' "$2" >"$state_file"
    restart
    ;;
  reset)
    rm -f "$state_file"
    restart
    ;;
  *)
    printf 'Usage: night-light run DAY NIGHT [wlsunset options] | set KELVIN | reset\n' >&2
    exit 2
    ;;
esac
