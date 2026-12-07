#!/usr/bin/env bash
set -euo pipefail

if (($# < 1 || $# > 2)); then
  printf 'Usage: %s <video.mp4> [out.jpg]\n' "$0" >&2
  exit 2
fi

video="$1"
out="${2:-${video%.*}_sheet.jpg}"

dur="$(ffprobe -v error -show_entries format=duration -of default=nk=1:nw=1 "$video")"
step="$(awk -v d="$dur" 'BEGIN { s = d / 8.0; if (s < 0.2) s = 0.2; printf "%.3f", s }')"

ffmpeg -hide_banner -loglevel error -y \
  -i "$video" \
  -vf "fps=1/$step,scale=360:-2,drawtext=text='%{pts\\:hms}':x=10:y=10:fontsize=24:fontcolor=white:box=1:boxcolor=black@0.7,tile=4x2:padding=6:color=0x13131b" \
  -frames:v 1 -q:v 2 "$out"

printf 'Contact sheet: %s\n' "$out"
