"""Draws the app icons and the previews «أيقونة التطبيق» shows in الإعدادات.

    python3 tools/app-icons.py

The word بكرة in two typefaces, each in light, dark and tinted versions (iOS 18 picks one from the home
screen's appearance; iOS 17 shows the light one). The letters are ink and the dots are the accent.

- AppIcon, the default: Amiri Bold, which stays readable at home-screen size.
- AppIconLetter, an alternate copy of AppIcon. «الأميري» in الإعدادات switches to it instead of back to the
  primary icon: from iOS 26.1, and still on 26.6, `setAlternateIconName(nil)` can leave the alternate icon on
  the home screen (https://developer.apple.com/forums/thread/809474).
- AppIconHorizon, the alternate «العثماني»: KFGQPC Uthman Taha Naskh.

The two alternates keep the names they had up to 1.28, when they were the letter ب and a horizon: iOS stores
the chosen name, so whoever picked one gets its new drawing with the update instead of a missing icon.

The outlines are in tools/app-icon-words.json: each word shaped with HarfBuzz, fitted to 720 x 600 px and
centered on the 1024 px tile, with its dots apart from its letters so each takes its own color.

The PWA's icons (icons/icon.svg, icon-192.png, icon-512.png) are the light AppIcon. Its word sits inside
the middle 80% circle, so the same files serve as maskable icons.

The colours are the palette's (ios/Athkar/Design/Palette.swift). The light icon is ink on paper.
The dark and tinted icons have no background, so iOS draws its own behind them: the dark one in
the dark palette's ink and accent, the tinted one in greys that iOS tints. Each preview is 60 pt
at 3x, light and dark.

Needs Pillow and resvg (RESVG, or resvg on PATH). It rewrites the PNGs and Contents.json files
under ios/Athkar/Assets.xcassets and the PWA's icons. A new PWA icon also needs the ?v= of its URLs
raised in index.html, manifest.webmanifest and sw.js, and sw.js's CACHE_NAME bumped.
"""

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parent.parent
WORDS = REPO / "tools" / "app-icon-words.json"
CATALOG = REPO / "ios" / "Athkar" / "Assets.xcassets"
PWA_ICONS = REPO / "icons"
SIDE = 1024
PREVIEW = 180

# Each appearance: background (None for none), the letters, the dots.
LIGHT = ("#f5f1e8", "#1e1c17", "#8f3424")
DARK = (None, "#ece6d9", "#db8f71")
TINTED = (None, "#ffffff", "#9a9a9a")
# Behind the dark preview, the dark palette's raised surface, since the app draws it in a list.
DARK_PREVIEW_BACKGROUND = "#26241f"


def word(colours: tuple, outlines: dict) -> str:
    background, ink, accent = colours
    return svg(background, f'<path d="{outlines["letters"]}" fill="{ink}"/><path d="{outlines["dots"]}" fill="{accent}"/>')


def svg(background, shapes: str) -> str:
    fill = f'<rect width="1024" height="1024" fill="{background}"/>' if background else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {SIDE} {SIDE}">{fill}{shapes}</svg>'


def render(source: str, png: Path, width: int, work: Path) -> None:
    resvg = os.environ.get("RESVG") or shutil.which("resvg")
    if not resvg:
        raise SystemExit("resvg is missing; install it or set RESVG")
    svg_path = work / (png.stem + ".svg")
    svg_path.write_text(source, encoding="utf-8")
    subprocess.run([resvg, "-w", str(width), str(svg_path), str(png)], check=True)


def write_json(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def icon_set(name: str, drawings: dict, work: Path) -> None:
    folder = CATALOG / f"{name}.appiconset"
    folder.mkdir(exist_ok=True)
    images = []
    for appearance, source in drawings.items():
        filename = f"{name}-1024{'' if appearance == 'any' else '-' + appearance}.png"
        render(source, folder / filename, SIDE, work)
        if appearance == "any":
            # App Store validation rejects a marketing icon with an alpha channel (ITMS-90717), even an opaque one.
            Image.open(folder / filename).convert("RGB").save(folder / filename)
        image = {"idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": filename}
        if appearance != "any":
            image["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        images.append(image)
    write_json(folder / "Contents.json", {"images": images, "info": {"author": "xcode", "version": 1}})


def preview_set(name: str, light: str, dark: str, work: Path) -> None:
    folder = CATALOG / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    render(light, folder / f"{name}.png", PREVIEW, work)
    render(dark, folder / f"{name}-dark.png", PREVIEW, work)
    write_json(folder / "Contents.json", {
        "images": [
            {"idiom": "universal", "scale": "3x", "filename": f"{name}.png"},
            {"idiom": "universal", "scale": "3x", "filename": f"{name}-dark.png",
             "appearances": [{"appearance": "luminosity", "value": "dark"}]},
        ],
        "info": {"author": "xcode", "version": 1},
    })


def pwa_icons(source: str, work: Path) -> None:
    (PWA_ICONS / "icon.svg").write_text(source + "\n", encoding="utf-8")
    for width in (192, 512):
        render(source, PWA_ICONS / f"icon-{width}.png", width, work)


def main() -> None:
    words = json.loads(WORDS.read_text(encoding="utf-8"))
    dark_preview = (DARK_PREVIEW_BACKGROUND, *DARK[1:])
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for key, sets, preview in (("amiri", ("AppIcon", "AppIconLetter"), "IconChoiceAmiri"),
                                   ("uthmani", ("AppIconHorizon",), "IconChoiceUthmani")):
            drawings = {"any": word(LIGHT, words[key]), "dark": word(DARK, words[key]),
                        "tinted": word(TINTED, words[key])}
            for name in sets:
                icon_set(name, drawings, work)
            preview_set(preview, word(LIGHT, words[key]), word(dark_preview, words[key]), work)
        pwa_icons(word(LIGHT, words["amiri"]), work)


if __name__ == "__main__":
    main()
