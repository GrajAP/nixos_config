#!/usr/bin/env python3
"""Serve UTF-8 text files to an Android phone over adb reverse so Gboard gets clean Polish text."""

import argparse
import functools
import html
import http.server
import os
import signal
import subprocess
import sys
import threading


def adb(serial: str, *args: str) -> subprocess.CompletedProcess:
    cmd = ["adb"]
    if serial:
        cmd.extend(["-s", serial])
    cmd.extend(args)
    return subprocess.run(cmd, check=True, text=True, capture_output=True)


class ClipboardHandler(http.server.BaseHTTPRequestHandler):
    def __init__(self, items, done_event, *args, **kwargs):
        self.items = items
        self.done_event = done_event
        super().__init__(*args, **kwargs)

    def log_message(self, format, *args):
        return

    def do_GET(self):
        if self.path == "/done":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"OK\n")
            self.done_event.set()
            return

        cards = []
        for idx, (label, content) in enumerate(self.items):
            escaped_label = html.escape(label)
            escaped_body = html.escape(content)
            cards.append(
                f"""
                <div class="card">
                  <div class="lbl">{escaped_label}</div>
                  <pre id="txt_{idx}">{escaped_body}</pre>
                  <button onclick="copyItem({idx}, this)">Copy {escaped_label}</button>
                </div>
                """
            )

        page = f"""<!doctype html>
<html lang="pl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Bespotted Clipboard Loader</title>
<style>
  body {{ font-family: system-ui, sans-serif; background: #13131b; color: #e8e9fa; margin: 16px; }}
  .card {{ background: #1e1d2b; border: 2px solid #b39fef; border-radius: 14px; padding: 14px; margin-bottom: 16px; }}
  .lbl {{ color: #b39fef; font-weight: 700; margin-bottom: 8px; }}
  pre {{ white-space: pre-wrap; word-break: break-word; font-size: 13px; margin: 0 0 12px 0; }}
  button {{ width: 100%; padding: 14px; font-size: 16px; font-weight: 700; border: 0; border-radius: 10px; background: #b39fef; color: #13131b; }}
  button.ok {{ background: #7ee787; }}
</style>
</head>
<body>
  {''.join(cards)}
  <button onclick="fetch('/done').then(() => window.close())" style="background:#2f2c44;color:#e8e9fa">Done</button>
<script>
async function copyItem(idx, btn) {{
  const text = document.getElementById('txt_' + idx).textContent;
  try {{
    await navigator.clipboard.writeText(text);
    btn.classList.add('ok');
    btn.textContent = 'Copied!';
  }} catch (err) {{
    const range = document.createRange();
    range.selectNodeContents(document.getElementById('txt_' + idx));
    const sel = window.getSelection();
    sel.removeAllRanges();
    sel.addRange(range);
    document.execCommand('copy');
    btn.classList.add('ok');
    btn.textContent = 'Copied (fallback)!';
  }}
}}
</script>
</body>
</html>"""
        data = page.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def main() -> int:
    parser = argparse.ArgumentParser(description="Load UTF-8 files into Android clipboard via browser + adb reverse.")
    parser.add_argument("--serial", default="", help="ADB device serial (e.g. 5e2a2672b38f)")
    parser.add_argument("--port", type=int, default=18765, help="Local TCP port for adb reverse")
    parser.add_argument("--timeout", type=int, default=120, help="Seconds before exiting")
    parser.add_argument("--no-open", action="store_true", help="Do not launch browser VIEW intent automatically")
    parser.add_argument("files", nargs="+", help="UTF-8 text files to serve")
    args = parser.parse_args()

    items = []
    for path in args.files:
        with open(path, "r", encoding="utf-8") as f:
            items.append((os.path.basename(path), f.read().rstrip("\n")))

    done = threading.Event()
    handler = functools.partial(ClipboardHandler, items, done)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), handler)

    adb(args.serial, "reverse", f"tcp:{args.port}", f"tcp:{args.port}")
    try:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f"http://127.0.0.1:{args.port}/"
        print(f"Serving {len(items)} clipboard item(s) at {url}", flush=True)
        if not args.no_open:
            adb(args.serial, "shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", url)

        def stop_handler(_signum, _frame):
            done.set()

        signal.signal(signal.SIGINT, stop_handler)
        signal.signal(signal.SIGTERM, stop_handler)
        done.wait(timeout=args.timeout)
    finally:
        server.shutdown()
        server.server_close()
        subprocess.run(
            (["adb", "-s", args.serial] if args.serial else ["adb"]) + ["reverse", "--remove", f"tcp:{args.port}"],
            check=False,
            capture_output=True,
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
