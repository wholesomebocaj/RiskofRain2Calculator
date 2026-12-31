"""Draws the app icon in every colour theme. One drawing, so only the colours differ. Original artwork.

Needs macOS (Quick Look renders the SVG) and Pillow. The theme names must match AppIcon in SettingsView.swift.
"""
import json, math, shutil, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image

#            body       bezel      screen     digits     keys       key text   = key      = text
THEMES = {
    "Classic":   ("#d9d2bf", "#2b2a28", "#a9b798", "#1b2317", "#45433f", "#f4f1e8", "#d8432b", "#f4f1e8"),
    "Midnight":  ("#232a3b", "#0f131c", "#1a2130", "#c9d6f2", "#3a4560", "#e6ecfa", "#f0b429", "#232a3b"),
    "Ember":     ("#2a2525", "#0f0c0c", "#3b0508", "#ff3426", "#4a4141", "#f3e6e2", "#d92a1c", "#fff1ec"),
    "Amber":     ("#4a3a2c", "#1f1711", "#f39a1e", "#241303", "#6d5642", "#fbeeda", "#f39a1e", "#2d1c0c"),
    "Gold":      ("#f2bd1d", "#33290c", "#c9cf9a", "#23230f", "#3d3420", "#fff4cf", "#d8432b", "#fff4e4"),
    "Cherry":    ("#c9202c", "#3f070c", "#b9c2a2", "#1f1a14", "#f3e3d3", "#5a0d14", "#2b1a1a", "#f3e3d3"),
    "Bubblegum": ("#f5a9c4", "#7c2c4c", "#fbe3ea", "#5a1433", "#fff2f6", "#a53a66", "#e23b7a", "#fff2f6"),
    "Grape":     ("#6d4bb8", "#2a1a52", "#cbd98f", "#231a3d", "#8f70d6", "#f6f0ff", "#f4c430", "#2a1a52"),
    "Void":      ("#2b1238", "#12061a", "#4a1450", "#ff7ae0", "#4d2463", "#f3d9ff", "#e0399f", "#fff0fb"),
    "Ocean":     ("#1f5fbf", "#0b2450", "#a9d8e6", "#0d2740", "#f0f5fb", "#1b4a94", "#ff7a45", "#fff6ee"),
    "Ice":       ("#cfe6f2", "#2f5570", "#eaf6fb", "#1b3d55", "#7fb2cc", "#0f3247", "#2f6fd0", "#f2f9ff"),
    "Mint":      ("#a8dcc4", "#1f5744", "#e3f2d8", "#17392d", "#f3fbf5", "#256650", "#f0764f", "#fff5ee"),
    "Acid":      ("#a4c639", "#2c3a0a", "#dff08a", "#25300c", "#3c4a16", "#f0f8d0", "#7a3fb0", "#f8edff"),
    "Terminal":  ("#17211a", "#060b07", "#0b1a10", "#48e07a", "#26382c", "#b9f2c9", "#48e07a", "#0b1a10"),
    "Graphite":  ("#8b9096", "#2a2d31", "#c5cac8", "#1f2225", "#4a4e54", "#f2f4f5", "#1f2225", "#f2f4f5"),
    "Snow":      ("#f7f7f5", "#c9cbcc", "#dfe5dc", "#2b2f2b", "#dcdedf", "#3b3f42", "#ff6a3d", "#ffffff"),
}
SEGMENTS = {"r": "eg", "0": "abcdef", "2": "abged"}


def mix(a, b, t):
    pair = [[int(c[k:k + 2], 16) for k in (1, 3, 5)] for c in (a, b)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(*pair))


def rect(fill, x, y, w, h, r=0, more=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {more}/>'


def segments(x, y, w, h, t, g=5):
    """The seven segments of a digit, mitred where they meet at the corners."""
    q, m, X, Y, j = t / 2, y + h / 2, x + w, y + h, g * .7
    shapes = dict(
        a=((x + g, y), (X - g, y), (X - t - g, y + t), (x + t + g, y + t)),
        d=((x + g, Y), (X - g, Y), (X - t - g, Y - t), (x + t + g, Y - t)),
        f=((x, y + g), (x + t, y + t + g), (x + t, m - q - j), (x + q, m - j), (x, m - j)),
        e=((x, Y - g), (x + t, Y - t - g), (x + t, m + q + j), (x + q, m + j), (x, m + j)),
        b=((X, y + g), (X - t, y + t + g), (X - t, m - q - j), (X - q, m - j), (X, m - j)),
        c=((X, Y - g), (X - t, Y - t - g), (X - t, m + q + j), (X - q, m + j), (X, m + j)),
        g=((x + q + j, m), (x + t + j, m - q), (X - t - j, m - q), (X - q - j, m), (X - t - j, m + q), (x + t + j, m + q)))
    return {k: "M" + " L".join(f"{a:.1f},{b:.1f}" for a, b in p) + "Z" for k, p in shapes.items()}


def display(text, digits, unlit, shadow, x=212, y=182, w=128, h=264, t=38, gap=32, slant=6):
    lit, off = "", ""
    for n, ch in enumerate(text):
        for k, p in segments(x + n * (w + gap), y, w, h, t).items():
            if k in SEGMENTS[ch]: lit += f'<path d="{p}"/>'
            else: off += f'<path d="{p}"/>'
    shift = (y + h / 2) * math.tan(math.radians(slant))
    return (f'<g transform="translate({shift:.1f},0) skewX(-{slant})"><g transform="translate(12,16)" fill="{shadow}">{lit}</g>'
            f'<g fill="{unlit}">{off}</g><g fill="{digits}">{lit}</g></g>')


def key(x, y, fill, label, ink):
    text = f'<text x="{x + 98}" y="{y + 112}" font-size="116" font-family="Helvetica Neue" font-weight="500" text-anchor="middle" fill="{ink}">{label}</text>'
    return rect("#000000", x, y + 14, 196, 150, 26, 'opacity="0.19"') + rect(fill, x, y, 196, 150, 26) + text


def icon(body, bezel, screen, digits, keys, ink, equals, equals_ink):
    # On a dark screen the unlit segments are lighter than the panel and there is no shadow to cast.
    dark = sum(int(screen[k:k + 2], 16) for k in (1, 3, 5)) < 300
    art = rect(body, 0, 0, 1024, 1024) + rect(bezel, 70, 84, 884, 452, 34) + rect(screen, 112, 126, 800, 368, 10)
    art += display("r0r2", digits, mix(screen, digits, .08), screen if dark else mix(screen, digits, .2))
    for n, label in enumerate("789×456=    "):
        special = label == "="
        art += key(70 + n % 4 * 229, 600 + n // 4 * 196, equals if special else keys, label, equals_ink if special else ink)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{art}</svg>'


assets = Path(__file__).parents[1] / "ios/RoR2Calculator/Resources/Assets.xcassets"


def write(folder, image, entry):
    shutil.rmtree(assets / folder, ignore_errors=True)
    (assets / folder).mkdir(parents=True)
    image.save(assets / folder / "icon.png", optimize=True)
    (assets / folder / "Contents.json").write_text(json.dumps({"images": [{"filename": "icon.png", "idiom": "universal", **entry}], "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


def draw(name):
    with tempfile.TemporaryDirectory() as tmp:
        svg = Path(tmp) / "icon.svg"
        svg.write_text(icon(*THEMES[name]))
        subprocess.run(["qlmanage", "-t", "-s", "1024", "-o", tmp, str(svg)], capture_output=True, check=True, timeout=60)
        image = Image.open(f"{svg}.png").convert("RGB")
    assert image.size == (1024, 1024), name
    write("AppIcon.appiconset" if name == "Classic" else f"AppIcon-{name}.appiconset", image, {"platform": "ios", "size": "1024x1024"})
    write(f"IconPreview-{name}.imageset", image.resize((264, 264), Image.LANCZOS), {})   # apps can't load their own icons as images


if __name__ == "__main__":
    with ThreadPoolExecutor(4) as pool: list(pool.map(draw, THEMES))
