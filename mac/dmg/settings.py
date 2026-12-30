# dmgbuild settings for Screensun.dmg (#55). The release workflow (.github/workflows/mac.yml) runs, from the repo root:
#
#     dmgbuild -s mac/dmg/settings.py -D app=package/Screensun.app Screensun Screensun.dmg
#
# The window opens with the app on the left and a link to /Applications on the right, over background.png
# (drawn by make_background.py; keep the positions here and there in step). The two "How to open" notes sit below.
import os

app = defines.get("app", "package/Screensun.app")  # noqa: F821 (dmgbuild passes `defines`)
notes = defines.get("notes", "mac/install")  # noqa: F821

format = "UDZO"           # zlib: opens on every macOS Screensun supports (13 and later)
filesystem = "HFS+"
files = [
    app,
    os.path.join(notes, "How to open Screensun.txt"),
    os.path.join(notes, "Cómo abrir Screensun.txt"),
]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents/Resources/AppIcon.icns")   # the disk's own icon on the desktop
background = "mac/dmg/background.png"   # background@2x.png next to it is picked up for Retina screens

window_rect = ((200, 120), (640, 480))
default_view = "icon-view"
show_status_bar = show_toolbar = show_sidebar = show_pathbar = show_tab_view = False
icon_size = 88
text_size = 13
icon_locations = {
    "Screensun.app": (170, 180),
    "Applications": (470, 180),
    "How to open Screensun.txt": (230, 372),
    "Cómo abrir Screensun.txt": (410, 372),
}
# No hide_extensions: it sets Finder info on the app bundle itself, which breaks `codesign --verify --strict`
# (Finder shows "Screensun" without ".app" anyway).
