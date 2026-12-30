# Screensun for Mac

A menu bar app that puts the sunlight scene on your desktop as a live wallpaper, on every display. It includes a
screen saver and can keep a still picture of the same scene on the lock screen.

Requirements: macOS 13 (Ventura) or later. To build it: Xcode 15 or later and XcodeGen.

## Get a built app

The app is built and tested on GitHub Actions Macs (`.github/workflows/mac.yml`), but only when asked: with the
`qa` label (one Mac) or `qa-all` (all three) on a PR, with **Actions › mac › Run workflow**, and always when a
release is published. See [`docs/QA.md`](../docs/QA.md).

1. On GitHub: **Releases** › the newest release › download `Screensun.dmg` (or `Screensun.zip`, the same app).
   For a test build of a PR or branch: **Actions › mac › the run** › the **Screensun** artifact (you need to be
   signed in to GitHub; it's a zip inside a zip).
2. Open the disk image and drag Screensun onto the **Applications** folder in its window (or unzip the zip and
   move `Screensun.app` to **Applications**).
3. The app is signed ad hoc and not notarized, so macOS blocks it the first time. On macOS 15 and later, open it
   once, close the warning, then go to **System Settings › Privacy & Security › Open Anyway**. On macOS 13 and
   14, right-click › **Open** and confirm. Or, in Terminal:
   `xattr -dr com.apple.quarantine /Applications/Screensun.app`
4. The welcome window opens on first launch, and the Screensun icon (a small window of light) appears in the menu
   bar. From there you choose the scene and the place and install the screen saver.

To publish a new version: **Releases › Draft a new release**, create a `vX.Y.Z` tag on `main` and publish it. The
workflow builds that version (with that number), tests it on the three Macs and attaches `Screensun.dmg` and
`Screensun.zip` to the release, in about 10 minutes plus the time waiting for GitHub's Macs. The release notes are grouped by label with
`.github/release.yml`, and the release title becomes "Screensun X.Y.Z".

The workflow tests the app on three GitHub Macs (Apple silicon with macOS 15 and 26, and Intel with macOS 15):
that it launches and stays open, that there's a wallpaper window on each display, that it doesn't touch your
desktop picture on launch, that the lock screen option sets its picture and puts yours back on quit (also after a
forced quit), that the welcome window shows only the first time and doesn't ask for location before it, that the
screen saver loads, and how much CPU and memory it uses. The results are in the run summary and the screenshots in
the **qa-…** artifacts. A release only gets the disk image and the zip if they passed on all three.

The disk image (#55) is built with [dmgbuild](https://github.com/dmgbuild/dmgbuild) from `mac/dmg/settings.py`:
the app, a link to Applications and the two "How to open" notes, over `mac/dmg/background.png` (redraw it with
`python3 mac/dmg/make_background.py` if the text or the positions change). The workflow checks that it mounts,
holds the same app as the zip and opens with a double-click on each Mac, with a picture of its window in the
**qa-…** artifacts. The app inside is still signed ad hoc, so the first-open step in System Settings stays. What needs a real Mac is in
[`docs/QA.md`](../docs/QA.md).

## Build on your Mac

```sh
brew install xcodegen          # once
cd mac
xcodegen generate              # creates Screensun.xcodeproj from project.yml
open Screensun.xcodeproj
```

In Xcode:

1. Choose your team in **Signing & Capabilities** for both targets (`Screensun` and `ScreensunSaver`), or put your
   Team ID in `DEVELOPMENT_TEAM` in `project.yml` and generate the project again.
2. Choose the **Screensun** scheme and press ▶︎.

The project uses `../web/index.html` directly: any change to the web scene shows up in the app and the screen saver
on the next build.

## How it works

| Part | File | What it does |
|---|---|---|
| Live wallpaper | `Screensun/WallpaperController.swift` | One borderless window per display, below the desktop icons and on every Space. |
| Scene | `Shared/SceneWebView.swift` | Loads `web/index.html?mode=wallpaper` (no controls) and drives it through `window.screensun` (scene, place, pause, fps). Without WebGL the page draws a still version of the scene and tells the app, which shows "Simple mode" in the menu. |
| Menu | `Screensun/MenuBarController.swift` | Scene, place (automatic, one of the 12 listed cities, the recent searches or "Search City…"), pause, lock screen, open at login, install screen saver, welcome and Settings… (⌘,). |
| Settings | `Screensun/SettingsWindow.swift` | A window with three tabs. Scenes: a large preview and a live thumbnail of each scene, with a slider to move the time and "Play the Day" (the whole day in 20 s). The previews are their own pages (`mode=preview`), so trying a scene or a time never touches the desktop, and closing the window leaves nothing to undo; "Use This Scene" puts it on the desktop. General: place (including searched cities), pause, lock screen (asks first, like the menu), open at login, screen saver and welcome. About: version and build. It also opens when you open Screensun again from the Finder or Spotlight. |
| Welcome | `Screensun/WelcomeWindow.swift` | Opens on first launch (and from the menu): what the app does, location (explained before macOS asks, or you choose a city), lock screen, open at login and the screen saver, and where the icon is. If it's closed before the location step, the light follows the time zone and no permission is asked for. |
| Location | `Screensun/LocationProvider.swift` | Approximate location (reduced accuracy, rounded to about 1 km) every 6 hours. Without permission it uses the city chosen before or the listed city in the same time zone, and the menu says so ("location permission needed"), with an item that opens System Settings › Location Services. It checks the permission again when it changes in System Settings and when you come back to the app, so no restart is needed. |
| City search | `Screensun/CitySearch.swift` | Searches any city with Apple Maps (`MKLocalSearchCompleter`, addresses only and, from macOS 15, cities only) as you type. When you pick one, it takes its coordinates (rounded to about 1 km) and its time zone, and keeps it among the last 5, which show in the Place menu. Only what you type goes to Apple, never your location. |
| Battery | `Screensun/PowerMonitor.swift` | 30 fps on power, 15 on battery, 8 in Low Power Mode. Also 8 when the Mac is hot (serious or critical thermal state). Stops drawing when the displays are off or the session is locked. |
| Covered desktop | `Screensun/DesktopVisibility.swift` | Every 2 s (and when the app or Space changes) looks at other apps' windows. If they cover a whole display (a full-screen app), that scene pauses; if they leave only the menu bar and the Dock visible (a maximized window), it draws at 4 fps. Asks for no permission: it only reads window positions. |
| Lock screen | `Screensun/LockScreenUpdater.swift` | macOS doesn't allow an animated lock screen. Every 10 minutes (and before sleep) the page draws a frame at the display's own resolution (`screensun.capture(scale)`, twice the size on Retina), which is saved as the system desktop picture, the one you see when you lock. Off by default: turning it on from the menu asks for confirmation, because it replaces your desktop picture (and warns when your picture is dynamic or Aerial, which may not come back the same). Your picture is saved per display and comes back when you turn the option off, when you quit (also with `kill`) and on the next launch if the app crashed. macOS only changes the picture of each display's active Space; with several Spaces, the others stay as they were (to be confirmed on a real Mac, see `docs/QA.md`). |
| Screen saver | `Saver/ScreensunSaverView.swift` | A `.saver` bundle inside the app, installed from the menu. It has its own options panel (scene and place). On macOS 14 and later it drops its page when the system says the saver will stop and then quits the system's host, which otherwise keeps every old view alive (#13). |
| Screen saver version | `Screensun/SaverVersionCheck.swift` | At launch, compares the installed screen saver's build with the app's and offers once per version to update it (#13). |
| Updates | `Screensun/Updater.swift` | Once a week asks GitHub for the latest release (`api.github.com/repos/gadots/Screensun/releases/latest`). If it's newer than the app and has its zip, a small notice says so once and the menu shows **Download Screensun X…**; both open the release page. **Check for Updates…** checks right away. A fresh install waits a week before its first check. Nothing installs by itself (that would need Sparkle and a signing key, see [`docs/updates.md`](../docs/updates.md)). |
| Languages | `Shared/L10n.swift`, `Shared/es.lproj/Localizable.strings`, `Screensun/es.lproj/InfoPlist.strings` | English as the base language and Spanish (#19), following the Mac's language. In the code each text is `L10n.text("English text")`; the translation goes in `es.lproj/Localizable.strings` under the same key (`%@` for text, `%lld` for numbers). Scenes and cities are saved with their English name and shown with `displayName`. The web page gets `?lang=` and has its own table (`STRINGS` in `web/index.html`). `web/tests/mac-strings.test.mjs` flags a missing translation. |
| Brand | `brand/make_icons.py` | Draws the app icon (light from an arched window on a warm wall), the menu bar icon (the same window, flat, as a template image) and the screen saver thumbnail. Run it with `python3 mac/brand/make_icons.py`; it writes `Screensun/Assets.xcassets` and `Saver/thumbnail*.png`. |

## Before publishing outside GitHub

- **Signing and notarization:** with an Apple Developer account, `Product › Archive`, then
  `Distribute App › Developer ID` (direct download) or `App Store Connect` (#4).
- **App Store:** the app is already sandboxed. Apple doesn't accept a `.saver` inside an App Store app, so the
  screen saver would have to come out of that version (#26).
- **Energy use:** measure it with *Activity Monitor › Energy*. If it needs to go down, the next step is porting the
  shader in `web/index.html` to Metal (it's a single fragment shader, #23).
