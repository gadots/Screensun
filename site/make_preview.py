#!/usr/bin/env python3
"""Draws site/preview.png, the 1200x630 picture that chats and social networks show
for a link to the page (#47). It reuses the app icon's drawing (mac/brand/make_icons.py):
sunlight through an arched window on a warm wall, with the page's title beside it.

    python3 site/make_preview.py [path/to/a/bold/font.otf]

It needs Pillow and NumPy. The font only draws the title into the picture; the page itself
doesn't load it. Without a path it looks for Inter Bold, then DejaVu Sans Bold.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "mac", "brand"))
from make_icons import lit_wall  # noqa: E402

FONTS = [
    "/usr/share/fonts/opentype/inter/Inter-Bold.otf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/Library/Fonts/Arial Bold.ttf",
]


def font(size, path=None):
    for p in ([path] if path else []) + FONTS:
        if p and os.path.exists(p):
            return ImageFont.truetype(p, size)
    raise SystemExit("No bold font found; pass one as the first argument.")


def main():
    w, h = 1200, 630
    pic = lit_wall(w, h, box=(700, 60, 960, 560), skew=170, blur=4).convert("RGBA")
    # Darken the left side so the title reads on any part of the wall.
    # Strongest at the left edge, gone by the window.
    shade = Image.new("L", (w, h))
    shade.putdata([max(0, int(150 * (1 - x / (w * 0.62)))) for y in range(h) for x in range(w)])
    dark = Image.new("RGBA", (w, h), (42, 28, 21, 255))
    dark.putalpha(shade)
    pic = Image.alpha_composite(pic, dark)
    d = ImageDraw.Draw(pic)
    path = sys.argv[1] if len(sys.argv) > 1 else None
    d.text((72, 70), "Screensun", font=font(40, path), fill=(255, 236, 200))
    title = font(76, path)
    y = 250
    for line in ("Sunlight from", "your window, on", "your desktop"):
        d.text((72, y), line, font=title, fill=(255, 247, 238))
        y += 88
    d.text((72, 540), "A live wallpaper for Mac", font=font(32, path), fill=(243, 227, 211))
    pic.convert("RGB").save(os.path.join(HERE, "preview.png"), optimize=True)
    print("wrote", os.path.join(HERE, "preview.png"))


if __name__ == "__main__":
    main()
