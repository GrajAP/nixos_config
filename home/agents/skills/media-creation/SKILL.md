---
name: media-creation
description: Create, animate, verify, and publish vertical short-form videos (TikTok, Instagram Reels) end-to-end on lenovo using the POCO phone over ADB. Use when making Bespotted or Wroclaw reels/TikToks, recording the live Bespotted app, rendering ffmpeg/SVG motion graphics, or uploading posts and pinning link comments via ADB on POCO.
---

# Media creation (Bespotted / TikTok / Instagram Reels via POCO)

End-to-end workflow for headless `lenovo` + USB-tethered **POCO X4 Pro 5G** (`5e2a2672b38f`, or `100.110.155.84:5555` via `connect-poco`, `1080x2400`, Gboard).

If running under T3 Code with device tools active (`device_list` / `device_open`), follow T3's device rules for interactive UI automation unless the user asks for plain `adb`, while using `adb` directly for `push`, `pull`, `screenrecord`, `reverse`, `am broadcast`, and read-only checks.

## Paths & tools on lenovo

- **Media library**: `~/media-kit/` (handheld Wroclaw B-roll `.mp4` clips, `fonts/InterBlack.ttf` & `InterBold.ttf`, CC BY-SA `photos/`, `bespotted-live-*.mp4` captures).
- **Fonts**: `~/media-kit/fonts/InterBlack.ttf` and `InterBold.ttf`, or system `fc-match "Inter:style=Black"` / `Inter:style=Bold`.
- **Skill scripts** (next to this file):
  - `scripts/contact_sheet.sh <video.mp4> [out.jpg]` - builds a timestamped verification grid.
  - `scripts/render_reel_template.py <spec.json>` - renders a `1080x1920`, `30fps`, silent-AAC Bespotted B-roll + map finale reel cleanly.
  - `scripts/poco_clipboard_load.py --serial 5e2a2672b38f <file1> [file2 ...]` - loads UTF-8 Polish text + emoji cleanly into POCO's Gboard clipboard via `adb reverse` + localhost browser page.
- **Required binaries**: `ffmpeg`, `ffprobe`, `rsvg-convert`, `python3` (with `PIL`; until next `nrb`, use `~/.local/state/nix/profiles/profile/bin/python3` if bare `python3` lacks `PIL`), `adb`, `yt-dlp`.

## Step 1: Verify real content first

Never invent dates, times, streets, or prices.

1. Query live spots/events on `https://app.be-spotted.org` (or web search `visitwroclaw.eu`, `wroclaw.pl`, `wydarzenia.wroclaw.pl` for exact weekend/day schedules).
2. Avoid weak hooks:
   - Never start frame 0 on a dark static map screenshot (reads as an ad, gets swiped immediately).
   - Avoid "0 zl" / "za darmo" spam unless specifically requested; lead with concrete places, atmosphere, and hours.
   - Localize Wroclaw / PWr in frame 0 (`y=440..660`) and end with `"wszystko na mapie Bespotted"` + `"link w komentarzu"`.

## Step 2: Visuals (3 proven formats)

### Format A: Handheld B-roll + OLED typography (highest retention)

- Pick 4 unused/fresh handheld clips (2.2s - 2.9s each, total 12s - 15s matched to chosen song tempo).
- Normalize every cut to `fps=30,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,eq=contrast=1.06:saturation=1.08,format=yuv420p`.
- Finish with a calm settled Bespotted map clip (~2.2s, subtle 2.5% drift via `scale=...:eval=frame` + `crop`, NEVER `zoompan` on 4K frames).
- Use `scripts/render_reel_template.py` or a custom script matching these specs.

### Format B: Animated vector / map route (SVG -> PNG -> ffmpeg)

- Render 30fps transparent PNG frames in Python (`ThreadPoolExecutor` + `rsvg-convert`) with cubic ease-out `1 - (1 - t)**3`, pulsing pins (`#b39fef`), dashed sequential route lines, and rounded OLED photo cards (`#13131b` @ 0.94, `#b39fef` stroke).
- Composite over a subtle map background with `overlay=0:0:shortest=1` + ~2.2s live Bespotted finale.

### Format C: Live Bespotted mobile capture on POCO

- Installed app package on POCO: `app.bespotted.mobile.performance`.
- Launch cleanly: `adb -s 5e2a2672b38f shell monkey -p app.bespotted.mobile.performance -c android.intent.category.LAUNCHER 1`.
- Record (`screenrecord` caps at 180s; keep `--time-limit 15`):
  ```bash
  adb -s 5e2a2672b38f shell screenrecord --bit-rate 12000000 --time-limit 15 /sdcard/Download/bespotted_rec.mp4
  ```
- Perform gentle map pans/taps strictly in center-screen (`y` between `350` and `2050`). NEVER swipe near `y < 150` while recording so the notification shade and private messages cannot open.
- Trim setup/tail frames with `ffmpeg -ss ... -t ...` and pull to `lenovo`.

## Step 3: Encoding & typography specs

- Output: `1080x1920`, `30 fps`, `libx264 -crf 17..18 -pix_fmt yuv420p -movflags +faststart`.
- **Always mux silent stereo AAC** (`anullsrc=channel_layout=stereo:sample_rate=48000`, `-c:a aac -b:a 128k`) even when adding official TikTok/IG music in-app; zero-audio MP4s glitch or lose audio controls in mobile uploaders.
- **Colors**: mist `#e8e9fa`, lavender `#b39fef`, white `#ffffff`, OLED border/shadow `#13131b` / `#0b0a12`.
- **Safe zones (`1080x1920`)**:
  - Top margin: keep text `y >= 300`.
  - Center/upper captions: `y = 440..660` or `y = 1000..1180`, width max ~`880px` (`x >= 100`, `x <= 910` to clear right-side action buttons).
  - Never put key text below `y = 1500` (covered by TikTok/IG caption & audio bar).
- **UTF-8 text rule**: ALWAYS pass captions to `ffmpeg drawtext` via `textfile=<path>` (never inline `text=`), so quotes, colons, `%`, and Polish diacritics render without escaping bugs.
- **Voiceover (when spoken)**: export clean mono/stereo `.wav` first (`highpass,adeclick,afftdn,acompressor,loudnorm=I=-18`) and optionally extract word timings with Whisper before muxing; never reuse one audio input across multiple filter branches in one ffmpeg graph.

## Step 4: Mandatory visual gate before upload

Always inspect the rendered video before pushing it to POCO:

```bash
bash <skill_dir>/scripts/contact_sheet.sh out.mp4 /tmp/check_sheet.jpg
```

Open `/tmp/check_sheet.jpg` visually (`read_file`) and verify:
- Polish diacritics render properly (no missing glyphs).
- Text fits inside safe zones (`x <= 910`, `300 <= y <= 1450`).
- Cuts match segment labels and no private notifications leaked into app captures.

## Step 5: Captions & link comment

- `opis-<slug>.txt`: concise hook + verified times/streets + `"link w przypiętym komentarzu"` + **max 5 hashtags** (both TikTok and Instagram cap/strip above 5).
- `komentarz-<slug>.txt`: `Wszystkie wydarzenia na mapie Wrocławia masz tutaj -> https://app.be-spotted.org`.

## Step 6: Publish on POCO over ADB

### Hard safety stops (abort immediately and tell the user)

1. Check focus & lockscreen first:
   `adb -s 5e2a2672b38f shell "dumpsys window | grep -E 'mCurrentFocus|mDreamingLockscreen'"`
   If `mDreamingLockscreen=true`, or screen is locked, STOP.
2. If any personal app, Messenger, SMS, phone call, or notification dialog pops up, STOP immediately without screenshotting personal content.
3. If login, 2FA, CAPTCHA, or human-verification gate appears, STOP and ask the user.
4. Check installed apps before starting:
   `adb -s 5e2a2672b38f shell "pm list packages | grep -E 'instagram|musically|trill'"`
   (`com.instagram.android`, `com.zhiliaoapp.musically`). If missing, report it instead of failing halfway.
5. Verify active account is Bespotted (`bespotted_app`), NEVER post to a personal account.
6. Capture and inspect a screenshot right BEFORE tapping **Share**, **Post**, or **Send**.

### Push video & load UTF-8 clipboard

```bash
adb -s 5e2a2672b38f push out.mp4 /sdcard/DCIM/Bespotted/out.mp4
adb -s 5e2a2672b38f shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/DCIM/Bespotted/out.mp4
python3 <skill_dir>/scripts/poco_clipboard_load.py --serial 5e2a2672b38f komentarz.txt opis.txt
```

- NEVER type Polish text or multiline strings with `adb shell input text` (it drops diacritics and breaks newlines).
- Tap each Copy button in the served browser page on POCO (or inspect with `uiautomator dump`) so both texts sit in Gboard's clipboard history (`📋` icon on Gboard toolbar).

### Locate UI controls cleanly (`1080x2400`)

Never guess coordinates from Pixel (`1080x2424`) onto POCO (`1080x2400`). Read live bounds:

```bash
adb -s 5e2a2672b38f shell "uiautomator dump /sdcard/ui.xml >/dev/null && cat /sdcard/ui.xml" | python3 -c "
import sys, xml.etree.ElementTree as ET
for el in ET.fromstring(sys.stdin.read()).iter('node'):
    lbl = el.attrib.get('content-desc','') or el.attrib.get('text','') or el.attrib.get('resource-id','')
    if lbl: print(lbl, el.attrib.get('bounds',''))
"
```

### Instagram Reels (`com.instagram.android`)

1. Verify profile = `bespotted_app`.
2. `+` -> Reel -> pick `out.mp4` -> Next -> Audio (`🎵`) -> search official track (e.g. `Dawid Podsiadło sezon`, pick `Music Only`) -> Next.
3. Focus caption -> open Gboard `📋` clipboard -> tap `opis` card -> verify caption via screenshot -> tap `OK` -> **Share**.
4. Wait until upload finishes: open Profile **Reels tab** (Posts grid count sometimes lags behind Reels tab; pull down to refresh and verify the new thumbnail + `0` views + track name).
5. Open the Reel -> Comment icon -> tap `"Comment as bespotted_app..."` -> Gboard `📋` -> paste `komentarz` -> check `uiautomator dump` for exact `Post` button bounds -> send -> long-press the posted comment row -> tap **Pin** -> verify `Author` + pin badge via screenshot.

### TikTok (`com.zhiliaoapp.musically`)

1. Verify profile = `bespotted_app`.
2. `+` -> Upload -> select `out.mp4` -> Next -> **Add sound** -> search official track -> select -> mute original silent slider if present -> Next.
3. Focus description -> Gboard `📋` -> paste `opis` -> verify via screenshot -> **Post** -> wait for `"Video posted"` toast / profile tile.
4. Open video -> Comment -> Gboard `📋` -> paste `komentarz` -> Send -> long-press comment row and tap **Pin** if available (TikTok hides Pin when only 1 comment exists; report honestly).
