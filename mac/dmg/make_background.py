#!/usr/bin/env python3
"""Draws the background of the Screensun disk image (#55): background.png (640x480) and background@2x.png.

The window is laid out in settings.py: the app on the left, the Applications folder on the right, an arrow between
them and the two "How to open" notes below. Run from the repo root after changing the text or the layout:

    python3 mac/dmg/make_background.py

Needs Pillow and the Inter font (SIL Open Font License); pass another .otf/.ttf folder with --fonts if Inter isn't
in /usr/share/fonts/opentype/inter.
"""
import argparse
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 640, 480
PAPER = (246, 236, 224)   # --paper on the web page
INK = (42, 28, 21)        # --ink
DIM = (93, 69, 55)        # --dim
RUST = (180, 70, 26)      # --rust
SUN = (255, 179, 71)      # --sun

# Keep these in step with icon_locations in settings.py.
APP, APPS = (170, 180), (470, 180)
NOTES_Y = 372


def draw(scale, fonts):
    s = lambda v: int(round(v * scale))
    img = Image.new("RGB", (s(W), s(H)), PAPER)

    # A soft patch of afternoon sun behind the two icons, like light on a wall.
    glow = Image.new("L", img.size, 0)
    g = ImageDraw.Draw(glow)
    g.ellipse([s(110), s(70), s(530), s(290)], fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(s(60)))
    img = Image.composite(Image.new("RGB", img.size, SUN), img, glow.point(lambda v: int(v * 0.55)))
    d = ImageDraw.Draw(img)

    bold = ImageFont.truetype(os.path.join(fonts, "Inter-Bold.otf"), s(22))
    regular = ImageFont.truetype(os.path.join(fonts, "Inter-Medium.otf"), s(15))
    small = ImageFont.truetype(os.path.join(fonts, "Inter-Medium.otf"), s(13))

    def centered(text, y, font, fill):
        w = d.textlength(text, font=font)
        d.text(((s(W) - w) / 2, s(y)), text, font=font, fill=fill)

    centered("Drag Screensun to Applications", 34, bold, INK)
    centered("Arrastrá Screensun a Aplicaciones", 66, regular, DIM)

    # The arrow from the app to the folder.
    x0, x1, y = APP[0] + 74, APPS[0] - 78, APP[1] - 6
    d.line([s(x0), s(y), s(x1 - 10), s(y)], fill=RUST, width=s(5))
    head = [(x1, y), (x1 - 18, y - 12), (x1 - 18, y + 12)]
    d.polygon([(s(px), s(py)) for px, py in head], fill=RUST)

    # The first-open step, right above the two notes that explain it.
    centered("The first time, macOS asks for one extra step. These notes show how:", NOTES_Y - 88, small, DIM)
    centered("La primera vez, macOS pide un paso extra. Estas notas te muestran cómo:", NOTES_Y - 70, small, DIM)
    return img


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--fonts", default="/usr/share/fonts/opentype/inter")
    p.add_argument("--out", default=os.path.dirname(os.path.abspath(__file__)))
    a = p.parse_args()
    draw(1, a.fonts).save(os.path.join(a.out, "background.png"), dpi=(72, 72), optimize=True)
    draw(2, a.fonts).save(os.path.join(a.out, "background@2x.png"), dpi=(144, 144), optimize=True)


if __name__ == "__main__":
    main()
