"""Recolor the Catppuccin userstyles bundle.

Every style takes its palette from a library it imports over the network. This
puts a copy with another palette into each style and turns updates off, since an
update would bring the original import back.

Usage: userstyles-recolor.py <bundle.json> <v1.less> <palette.json> <accent> <out.json>
"""

import json
import random
import re
import sys

LIBRARY = re.compile(r'@import\s+(?:url\()?["\']https://userstyles\.catppuccin\.com/lib/(?:std/v1|lib)\.less["\']\)?;')

# Pages made of links use blue, a wall of accent-colored text is tiring.
BLUE_LINKS = {
    "Arch Wiki Catppuccin",
    "DuckDuckGo Catppuccin",
    "Google Catppuccin",
    "Hacker News Catppuccin",
    "NixOS Wiki Catppuccin",
    "Stack Overflow Catppuccin",
    "Wikipedia Catppuccin",
    "Wikiwand Catppuccin",
}


def clamp(value):
    return max(0.0, min(255.0, value))


def matrix(rgb, m):
    r, g, b = rgb
    return [clamp(r * m[i] + g * m[i + 1] + b * m[i + 2]) for i in (0, 3, 6)]


def apply_filter(params):
    """What the browser paints for black pixels under the CSS filter."""
    from math import cos, pi, sin

    invert, sepia, saturate, hue, brightness, contrast = (p / 100 for p in params)
    rgb = [clamp(255 * invert)] * 3
    k = 1 - sepia
    rgb = matrix(rgb, [
        0.393 + 0.607 * k, 0.769 - 0.769 * k, 0.189 - 0.189 * k,
        0.349 - 0.349 * k, 0.686 + 0.314 * k, 0.168 - 0.168 * k,
        0.272 - 0.272 * k, 0.534 - 0.534 * k, 0.131 + 0.869 * k,
    ])
    s = saturate
    rgb = matrix(rgb, [
        0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s,
        0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s,
        0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s,
    ])
    angle = hue * 2 * pi
    c, n = cos(angle), sin(angle)
    rgb = matrix(rgb, [
        0.213 + c * 0.787 - n * 0.213, 0.715 - c * 0.715 - n * 0.715, 0.072 - c * 0.072 + n * 0.928,
        0.213 - c * 0.213 + n * 0.143, 0.715 + c * 0.285 + n * 0.140, 0.072 - c * 0.072 - n * 0.283,
        0.213 - c * 0.213 - n * 0.787, 0.715 - c * 0.715 + n * 0.715, 0.072 + c * 0.928 + n * 0.072,
    ])
    rgb = [clamp(v * brightness) for v in rgb]
    return [clamp((v / 255 - 0.5) * contrast * 255 + 127.5) for v in rgb]


def css_filter(color):
    """Find a filter that turns a black icon into `color` (icons in <img>)."""
    target = [int(color[i:i + 2], 16) for i in (1, 3, 5)]
    limits = [(0, 100), (0, 100), (0, 3000), (0, 100), (60, 140), (60, 140)]
    rng = random.Random(color)

    def loss(params):
        return sum(abs(a - b) for a, b in zip(apply_filter(params), target))

    best, best_loss = None, 1e9
    for _ in range(12):
        params = [rng.uniform(lo, hi) for lo, hi in limits]
        current, step = loss(params), 0.3
        while step > 0.0005:
            improved = False
            for _ in range(60):
                trial = [
                    min(hi, max(lo, p + rng.gauss(0, step) * (hi - lo)))
                    for p, (lo, hi) in zip(params, limits)
                ]
                value = loss(trial)
                if value < current:
                    params, current, improved = trial, value, True
            if not improved:
                step /= 2
        if current < best_loss:
            best, best_loss = params, current
        if best_loss < 3:
            break
    assert best_loss < 12, f"no filter found for {color}: off by {best_loss:.1f}"
    invert, sepia, saturate, hue, brightness, contrast = best
    return (
        f"brightness(0) saturate(100%) invert({invert:.1f}%) sepia({sepia:.1f}%) "
        f"saturate({saturate:.0f}%) hue-rotate({hue * 3.6:.1f}deg) "
        f"brightness({brightness:.1f}%) contrast({contrast:.1f}%)"
    )


def main(bundle, library, palette, accent, out):
    with open(palette, encoding="utf-8") as f:
        colors = json.load(f)
    with open(library, encoding="utf-8") as f:
        less = f.read()

    filters = {name: css_filter(color) for name, color in colors.items()}
    for values in (colors, filters):
        # The first remaining original line is the palette, the second the filters.
        body = " ".join(f"@{name}: {value};" for name, value in values.items())
        less, count = re.subn(r"@mocha:\s*\{ (?!/\*)[^}]*\}", f"@mocha: {{ /**/ {body} }}", less, count=1)
        assert count == 1, "the Catppuccin library changed its palette layout"

    with open(bundle, encoding="utf-8") as f:
        data = json.load(f)
    data[0]["settings"]["updateInterval"] = 0
    missing = BLUE_LINKS - {style["name"] for style in data[1:]}
    assert not missing, f"not in the bundle: {missing}"
    for style in data[1:]:
        source = style["sourceCode"]
        source, count = LIBRARY.subn(lambda _: less, source, count=1)
        assert count == 1, f"{style['name']} no longer imports the library"
        style["sourceCode"] = re.sub(r"(?m)^@updateURL .*\n", "", source)
        style["updateUrl"] = None
        style["updatable"] = False
        style["usercssData"].pop("updateURL", None)
        style["usercssData"]["vars"]["accentColor"]["value"] = "blue" if style["name"] in BLUE_LINKS else accent

    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f)


if __name__ == "__main__":
    main(*sys.argv[1:])
