#!/usr/bin/env python3
"""Draws Screensun's brand images (#8): the app icon, the menu bar icon and the
screen saver thumbnail. Run it again after changing a colour or a shape:

    python3 mac/brand/make_icons.py

It needs Pillow and NumPy, and writes into mac/Screensun/Assets.xcassets and mac/Saver.
The picture is the app's idea: sunlight through an arched window, falling on a warm wall.
"""
import json
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Screensun", "Assets.xcassets")
SAVER = os.path.join(ROOT, "Saver")

WALL_LIGHT = (236, 196, 156)   # top left of the wall
WALL_DARK = (168, 92, 58)     # bottom right
SUN = (255, 236, 180)          # the light patch
SUN_HOT = (255, 248, 222)      # its brightest middle


def gradient(w, h, a, b):
    """Diagonal gradient from colour a (top left) to b (bottom right)."""
    y, x = np.mgrid[0:h, 0:w]
    t = ((x / max(w - 1, 1)) * 0.45 + (y / max(h - 1, 1)) * 0.55)[..., None]
    rgb = np.array(a) * (1 - t) + np.array(b) * t
    return Image.fromarray(rgb.astype(np.uint8), "RGB")


def window_mask(w, h, box, skew, bar=0.07, blur=0.0):
    """An arched window of light (two tall panes under a half-round top), sheared like a
    patch of sun on a wall. box = (x0, y0, x1, y1) of the unsheared window, arch included;
    skew moves the top edge right by that many pixels."""
    s = 4   # draw larger, scale down for smooth edges
    m = Image.new("L", (w * s, h * s), 0)
    d = ImageDraw.Draw(m)
    x0, y0, x1, y1 = (v * s for v in box)
    pw = x1 - x0
    r = pw / 2
    d.rectangle([x0, y0 + r, x1, y1], fill=255)
    d.pieslice([x0, y0, x1, y0 + 2 * r], 180, 360, fill=255)
    gap = bar * pw
    cx = (x0 + x1) / 2
    d.rectangle([cx - gap / 2, y0, cx + gap / 2, y1], fill=0)                 # mullion
    d.rectangle([x0, y0 + r - gap / 2, x1, y0 + r + gap / 2], fill=0)         # transom under the arch
    m = m.resize((w, h), Image.LANCZOS)
    # Shear: a point at height y moves right by skew * (y1 - y) / height.
    bx0, by0, bx1, by1 = box
    k = skew / (by1 - by0)
    m = m.transform((w, h), Image.AFFINE, (1, k, -k * by1, 0, 1, 0), resample=Image.BICUBIC)
    if blur:
        m = m.filter(ImageFilter.GaussianBlur(blur))
    return m


def lit_wall(w, h, box, skew, blur):
    """The wall with the window of sun on it, as an RGB image."""
    wall = gradient(w, h, WALL_LIGHT, WALL_DARK)
    mask = window_mask(w, h, box, skew, blur=blur)
    glow = mask.filter(ImageFilter.GaussianBlur(min(w, h) * 0.08))
    sun = gradient(w, h, SUN_HOT, SUN)
    out = Image.composite(sun, wall, mask)
    # A soft warm halo around the patch, as light bounces off the wall.
    halo = Image.new("RGB", (w, h), (255, 214, 150))
    out = Image.composite(halo, out, glow.point(lambda v: int(v * 0.35)))
    return Image.composite(sun, out, mask)


def squircle(size, inset, radius):
    """macOS-style rounded square mask, drawn 4x larger and scaled down for smooth edges."""
    s = 4
    m = Image.new("L", (size * s, size * s), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        [inset * s, inset * s, (size - inset) * s - 1, (size - inset) * s - 1], radius=radius * s, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def app_icon():
    size = 1024
    inset, radius = 100, 185   # Apple's macOS icon grid: 824 pt body, rounded corners
    body = lit_wall(size, size, box=(270, 250, 650, 780), skew=150, blur=5)
    mask = squircle(size, inset, radius)
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    # Shadow under the body, as on every macOS app icon.
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow.putalpha(ImageChops.offset(mask, 0, 12).filter(ImageFilter.GaussianBlur(18)).point(lambda v: int(v * 0.35)))
    icon = Image.alpha_composite(icon, shadow)
    layer = body.convert("RGBA")
    layer.putalpha(mask)
    icon = Image.alpha_composite(icon, layer)
    # A thin lighter rim keeps the edge visible on dark Docks.
    rim = ImageChops.subtract(mask, squircle(size, inset + 3, radius - 3)).point(lambda v: int(v * 0.25))
    edge = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    edge.putalpha(rim)
    return Image.alpha_composite(icon, edge)


def write_app_icon(icon):
    folder = os.path.join(ASSETS, "AppIcon.appiconset")
    os.makedirs(folder, exist_ok=True)
    images = []
    for pt in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            px = pt * scale
            name = f"icon_{pt}x{pt}{'@2x' if scale == 2 else ''}.png"
            icon.resize((px, px), Image.LANCZOS).save(os.path.join(folder, name))
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pt}x{pt}"})
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")


def menu_bar_icon(px):
    """The same window of light, flat and black: macOS tints template images for light and dark menu bars."""
    s = 8
    big = px * s
    m = window_mask(big, big, box=(0.14 * big, 0.08 * big, 0.76 * big, 0.92 * big), skew=0.12 * big, bar=0.13)
    m = m.resize((px, px), Image.LANCZOS)
    img = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    img.putalpha(m)
    return img


def write_menu_bar_icon():
    folder = os.path.join(ASSETS, "MenuBarIcon.imageset")
    os.makedirs(folder, exist_ok=True)
    menu_bar_icon(18).save(os.path.join(folder, "menubar.png"))
    menu_bar_icon(36).save(os.path.join(folder, "menubar@2x.png"))
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({
            "images": [
                {"filename": "menubar.png", "idiom": "mac", "scale": "1x"},
                {"filename": "menubar@2x.png", "idiom": "mac", "scale": "2x"},
            ],
            "info": {"author": "xcode", "version": 1},
            "properties": {"template-rendering-intent": "template"},
        }, f, indent=2)
        f.write("\n")


def write_catalog_root():
    os.makedirs(ASSETS, exist_ok=True)
    with open(os.path.join(ASSETS, "Contents.json"), "w") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")


def write_saver_thumbnail():
    """System Settings › Screen Saver shows thumbnail.png (90x58) or thumbnail@2x.png from the .saver bundle."""
    w, h = 720, 464
    pic = lit_wall(w, h, box=(290, 70, 500, 410), skew=110, blur=3)
    pic.resize((180, 116), Image.LANCZOS).save(os.path.join(SAVER, "thumbnail@2x.png"))
    pic.resize((90, 58), Image.LANCZOS).save(os.path.join(SAVER, "thumbnail.png"))


if __name__ == "__main__":
    write_catalog_root()
    icon = app_icon()
    write_app_icon(icon)
    write_menu_bar_icon()
    write_saver_thumbnail()
    icon.save(os.path.join(ROOT, "brand", "icon-1024.png"))
    print("wrote", ASSETS, "and", SAVER)
