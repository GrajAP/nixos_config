#!/usr/bin/env python3
"""Render a 1080x1920 30fps Bespotted vertical video (silent stereo AAC) from a JSON spec.

Spec JSON schema:
{
  "out": "/tmp/out.mp4",
  "work": "/tmp/build_work",
  "font_black": "Inter Black",
  "font_bold": "Inter Bold",
  "cuts": [
    {
      "src": "/path/to/clip.mp4",
      "ss": 0.2,
      "dur": 2.6,
      "grade": "eq=contrast=1.06:saturation=1.08",
      "lines": [
        {"text": "Mikołajki we Wrocławiu,", "y": 455, "size": 58, "weight": "bold", "color": "0xe8e9fa", "bw": 7},
        {"text": "3 klimaty na niedzielę", "y": 542, "size": 72, "weight": "black", "color": "0xb39fef", "bw": 8}
      ]
    }
  ],
  "finale": {
    "src": "/path/to/map.mp4",
    "ss": 1.25,
    "dur": 2.20,
    "still": true,
    "lines": [
      {"text": "wszystko na mapie Bespotted", "y": 1030, "size": 50, "weight": "bold", "color": "0xe8e9fa", "bw": 7},
      {"text": "link w komentarzu", "y": 1118, "size": 66, "weight": "black", "color": "0xb39fef", "bw": 8}
    ]
  }
}
"""

import json
import os
import subprocess
import sys

FPS = 30
W, H = 1080, 1920
OLED_BG = "0x13131b"


def run(*args: str) -> None:
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def font_expr(font_spec: str) -> str:
    if os.path.exists(font_spec):
        return f"fontfile={font_spec}"
    return f"font='{font_spec}'"


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <spec.json>", file=sys.stderr)
        return 2

    with open(sys.argv[1], "r", encoding="utf-8") as f:
        spec = json.load(f)

    out_path = spec["out"]
    work = spec["work"]
    os.makedirs(work, exist_ok=True)
    font_black = spec.get("font_black", "Inter Black")
    font_bold = spec.get("font_bold", "Inter Bold")

    segments = []
    all_lines = []

    for idx, cut in enumerate(spec["cuts"], start=1):
        seg = os.path.join(work, f"c{idx}.mp4")
        dur = float(cut["dur"])
        grade = cut.get("grade", "eq=contrast=1.06:saturation=1.08")
        vf = (
            f"fps={FPS},scale={W}:{H}:force_original_aspect_ratio=increase,"
            f"crop={W}:{H},setsar=1,{grade},format=yuv420p"
        )
        run(
            "-ss", f"{float(cut.get('ss', 0.0)):.2f}",
            "-t", f"{dur:.2f}",
            "-i", cut["src"],
            "-vf", vf,
            "-an", "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p",
            seg,
        )
        segments.append((seg, dur))
        all_lines.append(cut.get("lines", []))

    finale = spec.get("finale")
    if finale:
        seg_f = os.path.join(work, "finale.mp4")
        dur_f = float(finale.get("dur", 2.2))
        ss_f = float(finale.get("ss", 0.0))
        if finale.get("still", True):
            still_png = os.path.join(work, "finale_still.png")
            run("-ss", f"{ss_f:.2f}", "-i", finale["src"], "-frames:v", "1", still_png)
            n_frames = int(dur_f * FPS) + 2
            run(
                "-loop", "1", "-framerate", str(FPS), "-t", f"{dur_f:.2f}", "-i", still_png,
                "-vf",
                f"scale=w='trunc(1080*(1.00+0.025*n/{n_frames})/2)*2':h=-2:eval=frame:flags=bicubic,"
                f"crop={W}:{H}:(iw-ow)/2:(ih-oh)/2,setsar=1,format=yuv420p",
                "-t", f"{dur_f:.2f}", "-c:v", "libx264", "-crf", "17", seg_f,
            )
        else:
            run(
                "-ss", f"{ss_f:.2f}", "-t", f"{dur_f:.2f}", "-i", finale["src"],
                "-vf", f"fps={FPS},scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},setsar=1,format=yuv420p",
                "-an", "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p", seg_f,
            )
        segments.append((seg_f, dur_f))
        all_lines.append(finale.get("lines", []))

    list_path = os.path.join(work, "list.txt")
    with open(list_path, "w", encoding="utf-8") as f:
        for seg, _ in segments:
            f.write(f"file '{seg}'\n")

    vid_raw = os.path.join(work, "vid_raw.mp4")
    run("-f", "concat", "-safe", "0", "-i", list_path, "-c", "copy", vid_raw)

    boundaries = [0.0]
    for _, dur in segments:
        boundaries.append(round(boundaries[-1] + dur, 3))

    draw_filters = []
    txt_idx = 0
    for seg_i, lines in enumerate(all_lines):
        t0, t1 = boundaries[seg_i], boundaries[seg_i + 1]
        for line in lines:
            txt_idx += 1
            txt_path = os.path.join(work, f"t{txt_idx}.txt")
            with open(txt_path, "w", encoding="utf-8") as tf:
                tf.write(line["text"])
            f_spec = font_black if line.get("weight", "black") == "black" else font_bold
            color = line.get("color", "white")
            bw = int(line.get("bw", 7))
            size = int(line["size"])
            y = int(line["y"])
            draw_filters.append(
                f"drawtext={font_expr(f_spec)}:textfile={txt_path}:fontsize={size}:fontcolor={color}:"
                f"borderw={bw}:bordercolor={OLED_BG}@0.95:shadowx=0:shadowy=4:shadowcolor=0x0b0a12@0.55:"
                f"x=(w-text_w)/2:y={y}-text_h/2:enable='between(t\\,{t0}\\,{t1})'"
            )

    total = boundaries[-1]
    vf_chain = ",".join(draw_filters + ["format=yuv420p"])
    run(
        "-i", vid_raw,
        "-f", "lavfi", "-i", f"anullsrc=channel_layout=stereo:sample_rate=48000:d={total:.3f}",
        "-filter_complex", f"[0:v]{vf_chain}[v]",
        "-map", "[v]", "-map", "1:a",
        "-t", f"{total:.3f}",
        "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart",
        out_path,
    )
    print(f"Built {out_path} ({total:.2f}s, cuts={boundaries})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
