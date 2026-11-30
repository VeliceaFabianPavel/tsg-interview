#!/usr/bin/env python3
"""Draws the Dispatch app icon at every size the platforms need.

The icon is a serif "D" in ink over the burnt-orange accent rule,
on the warm paper colour of the app. Run from app/:  python3 tool/make_icons.py
Needs Pillow. Writes web, Android and iOS icons in place.
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PAPER = (246, 244, 239)
INK = (26, 25, 22)
ACCENT = (178, 58, 10)
FONT = Path("assets/fonts/IBMPlexSerif-SemiBold.ttf")


def draw(size: int, safe: float = 1.0) -> Image.Image:
    """Renders the icon at `size` px. `safe` shrinks the motif into the
    central area for maskable/adaptive icons, which platforms crop."""
    scale = 4  # draw large, then downsample for smooth edges
    s = size * scale
    image = Image.new("RGB", (s, s), PAPER)
    d = ImageDraw.Draw(image)
    motif = s * safe
    origin = (s - motif) / 2
    font = ImageFont.truetype(str(FONT), int(motif * 0.6))
    box = d.textbbox((0, 0), "D", font=font)
    glyph_w, glyph_h = box[2] - box[0], box[3] - box[1]
    rule_h = motif * 0.06
    gap = motif * 0.07
    total_h = glyph_h + gap + rule_h
    x = origin + (motif - glyph_w) / 2
    y = origin + (motif - total_h) / 2
    d.text((x - box[0], y - box[1]), "D", font=font, fill=INK)
    rule_y = y + glyph_h + gap
    d.rectangle([x, rule_y, x + glyph_w, rule_y + rule_h], fill=ACCENT)
    return image.resize((size, size), Image.LANCZOS)


def main() -> None:
    web = Path("web")
    draw(32).save(web / "favicon.png")
    for size in (192, 512):
        draw(size, safe=0.86).save(web / f"icons/Icon-{size}.png")
        draw(size, safe=0.66).save(web / f"icons/Icon-maskable-{size}.png")

    for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        draw(size, safe=0.86).save(Path(f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png"))

    iconset = Path("ios/Runner/Assets.xcassets/AppIcon.appiconset")
    for entry in json.loads((iconset / "Contents.json").read_text())["images"]:
        points = float(entry["size"].split("x")[0])
        pixels = round(points * int(entry["scale"].rstrip("x")))
        draw(pixels, safe=0.86).save(iconset / entry["filename"])  # RGB: no alpha, as the App Store requires


if __name__ == "__main__":
    main()
