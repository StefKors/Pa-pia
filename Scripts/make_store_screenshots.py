#!/usr/bin/env python3
"""Compose App Store screenshots: a caption above a capture, on Pápia green.

Reads the captures made by Scripts/screenshots/make_screenshots.sh and writes
Screenshots/store/<size>/. It uploads nothing.

Usage: python3 Scripts/make_store_screenshots.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

# Every caption, in store order: capture, appearance, title, subtitle.
CAPTIONS = [
    ("02-results", "light", "Find the missing letters", "Use ? for one letter and * for any number"),
    ("03-filter", "light", "Only words that count", "Filter by the word list of your game"),
    ("04-detail", "dark", "See what a word means", "With synonyms and related words"),
    ("01-empty", "light", "Pick up where you left off", "Your recent searches stay on your phone"),
]

# Output folder: width and height, then as fractions: title and subtitle centre, capture width,
# capture top and corner radius.
SIZES = {
    "iphone-6.9": (1320, 2868, 0.075, 0.127, 0.82, 0.185, 0.125),
}

ROOT = Path(__file__).resolve().parent.parent / "Screenshots"
FONT = "/System/Library/Fonts/SFNSRounded.ttf"
TOP, BOTTOM = (104, 176, 24), (58, 118, 0)
TITLE, SUBTITLE = (255, 255, 255), (236, 248, 222)


def font(size, weight):
    face = ImageFont.truetype(FONT, size)
    face.set_variation_by_axes([400, weight])  # grade, weight
    return face


def fit(draw, text, weight, width, size):
    while draw.textlength(text, font=font(size, weight)) > width:
        size -= 2
    return font(size, weight)


def compose(source, target, size, title, subtitle):
    w, h, title_y, subtitle_y, width, top, radius = SIZES[size]
    ramp = Image.new("RGB", (1, h))
    ramp.putdata([tuple(round(a + (b - a) * y / (h - 1)) for a, b in zip(TOP, BOTTOM)) for y in range(h)])
    page = ramp.resize((w, h))
    draw = ImageDraw.Draw(page)
    draw.text((w / 2, h * title_y), title, font=fit(draw, title, 800, w * 0.88, int(w * 0.092)), fill=TITLE, anchor="mm")
    draw.text((w / 2, h * subtitle_y), subtitle, font=fit(draw, subtitle, 500, w * 0.88, int(w * 0.046)), fill=SUBTITLE, anchor="mm")

    shot = Image.open(source).convert("RGB")
    sw = int(w * width)
    shot = shot.resize((sw, round(shot.height * sw / shot.width)), Image.LANCZOS)
    y = int(h * top)
    shot = shot.crop((0, 0, sw, min(shot.height, h - y)))
    # Rounded at the top only: the capture runs off the bottom of the page.
    scale = 4
    mask = Image.new("L", (sw * scale, shot.height * scale), 0)
    r = int(sw * radius) * scale
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw * scale - 1, shot.height * scale + r], r, fill=255)
    page.paste(shot, ((w - sw) // 2, y), mask.resize(shot.size, Image.LANCZOS))
    target.parent.mkdir(parents=True, exist_ok=True)
    page.save(target, optimize=True)


def main():
    for size in SIZES:
        for number, (name, appearance, title, subtitle) in enumerate(CAPTIONS, 1):
            source = ROOT / size / appearance / f"{name}.png"
            if not source.exists():
                raise SystemExit(f"{source} is missing; run Scripts/screenshots/make_screenshots.sh first")
            compose(source, ROOT / "store" / size / f"{number:02}-{name[3:]}.png", size, title, subtitle)
    print(f"Wrote {len(SIZES) * len(CAPTIONS)} images to {ROOT / 'store'}")


if __name__ == "__main__":
    main()
