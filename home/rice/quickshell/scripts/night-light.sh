# The night temperature picked in the bar overrides the Nix default. The file
# outlives reboots and rebuilds; "reset" goes back to the default.
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/night-light"
state_file="${state_dir}/temperature"
mode_file="${state_dir}/mode"

valid() {
  [[ "$1" =~ ^[0-9]{4}$ ]] && ((10#$1 >= 2500 && 10#$1 <= 6500))
}

notify() {
  systemctl --user kill --kill-who=main -s USR1 hyprsunset.service 2>/dev/null || true
}

read_night() {
  local default_night="$1"
  local saved
  saved="$(cat "$state_file" 2>/dev/null || true)"
  if valid "$saved"; then
    printf '%s\n' "$saved"
  else
    printf '%s\n' "$default_night"
  fi
}

target_state() {
  local day="$1"
  local night="$2"
  local lat="$3"
  local lon="$4"
  python3 - "$day" "$night" "$lat" "$lon" <<'PY'
import datetime, math, sys

day = int(sys.argv[1])
night = int(sys.argv[2])
lat = float(sys.argv[3])
lon = float(sys.argv[4])

now = datetime.datetime.now(datetime.timezone.utc)
doy = now.timetuple().tm_yday
hour = now.hour + now.minute / 60.0 + now.second / 3600.0
gamma = 2 * math.pi / 365 * (doy - 1 + (hour - 12) / 24)
eqtime = 229.18 * (
    0.000075
    + 0.001868 * math.cos(gamma)
    - 0.032077 * math.sin(gamma)
    - 0.014615 * math.cos(2 * gamma)
    - 0.040849 * math.sin(2 * gamma)
)
decl = (
    0.006918
    - 0.399912 * math.cos(gamma)
    + 0.070257 * math.sin(gamma)
    - 0.006758 * math.cos(2 * gamma)
    + 0.000907 * math.sin(2 * gamma)
    - 0.002697 * math.cos(3 * gamma)
    + 0.00148 * math.sin(3 * gamma)
)
tst = hour * 60 + eqtime + 4 * lon
ha = math.radians(tst / 4 - 180)
lat_r = math.radians(lat)
cos_z = max(-1.0, min(1.0, math.sin(lat_r) * math.sin(decl) + math.cos(lat_r) * math.cos(decl) * math.cos(ha)))
elev = 90.0 - math.degrees(math.acos(cos_z))

if elev >= 3.0:
    temp = day
elif elev <= -6.0:
    temp = night
else:
    frac = (elev + 6.0) / 9.0
    temp = round(night + (day - night) * frac)
mode = "day" if elev > 0.0 else "night"
print(f"{temp} {mode}")
PY
}

apply_temp() {
  local temp="$1"
  if ((temp >= 6500)); then
    hyprctl hyprsunset identity >/dev/null
  else
    hyprctl hyprsunset temperature "$temp" >/dev/null
  fi
}

apply_foot_mode() {
  local mode="$1"
  mkdir -p "$state_dir"
  local tmp_file="${mode_file}.tmp.$$"
  printf '%s\n' "$mode" >"$tmp_file"
  mv -f "$tmp_file" "$mode_file"
  if [[ "$mode" == night ]]; then
    pkill -USR1 -x foot 2>/dev/null || true
  else
    pkill -USR2 -x foot 2>/dev/null || true
  fi
}

apply_wallpaper() {
  local wall="$1"
  hyprctl hyprpaper wallpaper ",${wall},cover" >/dev/null
}

case "${1:-}" in
  run)
    day="${2:?missing day temperature}"
    default_night="${3:?missing night temperature}"
    lat="${4:?missing latitude}"
    lon="${5:?missing longitude}"
    wall_day="${6:-}"
    wall_night="${7:-}"

    night="$(read_night "$default_night")"
    read -r initial _ <<<"$(target_state "$day" "$night" "$lat" "$lon")"
    if ((initial >= 6500)); then
      hyprsunset --identity &
    else
      hyprsunset --temperature "$initial" &
    fi
    child_pid=$!
    sleep_pid=""
    reload_requested=0
    last_temp="$initial"
    last_mode=""
    last_wall_mode=""
    wall_retries=0

    cleanup() {
      if [[ -n "$sleep_pid" ]]; then
        kill "$sleep_pid" 2>/dev/null || true
      fi
      kill "$child_pid" 2>/dev/null || true
      wait "$child_pid" 2>/dev/null || true
    }
    on_reload() {
      reload_requested=1
      if [[ -n "$sleep_pid" ]]; then
        kill "$sleep_pid" 2>/dev/null || true
      fi
    }
    trap cleanup EXIT INT TERM
    trap on_reload USR1

    while kill -0 "$child_pid" 2>/dev/null; do
      reload_requested=0
      sleep_secs=60
      night="$(read_night "$default_night")"
      read -r current current_mode <<<"$(target_state "$day" "$night" "$lat" "$lon")"
      if [[ "$current" != "$last_temp" ]]; then
        if apply_temp "$current"; then
          last_temp="$current"
        else
          sleep 0.2
          continue
        fi
      fi
      if [[ -n "$wall_day" && -n "$wall_night" ]]; then
        if [[ "$current_mode" != "$last_mode" ]]; then
          apply_foot_mode "$current_mode"
          last_mode="$current_mode"
          wall_retries=0
        fi
        if [[ "$current_mode" != "$last_wall_mode" ]]; then
          wall="$wall_day"
          if [[ "$current_mode" == night ]]; then
            wall="$wall_night"
          fi
          if apply_wallpaper "$wall"; then
            last_wall_mode="$current_mode"
            wall_retries=0
          elif ((wall_retries < 30)); then
            wall_retries=$((wall_retries + 1))
            sleep_secs=1
          fi
        fi
      fi
      if ((reload_requested)); then
        continue
      fi
      sleep "$sleep_secs" &
      sleep_pid=$!
      wait "$sleep_pid" 2>/dev/null || true
      sleep_pid=""
    done
    wait "$child_pid"
    ;;
  set)
    if ! valid "${2:-}"; then
      printf 'night-light: expected a temperature from 2500 to 6500\n' >&2
      exit 2
    fi
    mkdir -p "$(dirname "$state_file")"
    tmp_file="${state_file}.tmp.$$"
    printf '%s\n' "$2" >"$tmp_file"
    mv -f "$tmp_file" "$state_file"
    notify
    ;;
  reset)
    rm -f "$state_file"
    notify
    ;;
  *)
    printf 'Usage: night-light run DAY NIGHT LAT LON [WALL_DAY WALL_NIGHT] | set KELVIN | reset\n' >&2
    exit 2
    ;;
esac
