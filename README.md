# Screensun

A live desktop wallpaper for the Mac: sunlight coming through a window and falling on a wall, following the
real position of the sun where you are. The light changes color and angle through the day, from a deep red at
sunrise to warm terracotta at midday and a dim brown at night. Screensun also gives you a matching screen saver
and, if you want, a lock screen picture of the same scene.

It's a menu bar app for macOS 13 or later, on Apple silicon and Intel, in English and Spanish.

## Features

- **Live wallpaper on every display.** The scene sits under your desktop icons, on every Space.
- **Seven scenes:** Lemon Tree, Arch (a glass bottle tints the light amber), Blinds, Leaves, Water, Rain
  (drops on the glass) and Prism.
- **The real sun where you are.** Sunrise, sunset and the sun's angle are worked out on your Mac from your
  approximate location. You can also pick one of 12 listed cities or search for any city
  (**Place › Search City…**, with Apple Maps). The last five cities you picked stay in the Place menu.
- **Works without location access.** If you say no, the light follows the city you picked before, or the city
  for your time zone, and the menu says so. Allowing location later works without restarting the app.
- **Lock screen picture, off until you turn it on.** macOS doesn't allow an animated lock screen, so this option
  sets a still picture of the scene as your desktop picture, at your display's full resolution, and updates it
  every 10 minutes. Your own picture is saved and comes back when you turn the option off or quit, even after a
  crash.
- **Screen saver**, installed from the menu (**Install Screen Saver…**), with its own options for scene and place.
- **Easy on the battery.** 30 fps on power, 15 on battery, 8 in Low Power Mode or when the Mac is hot. It stops
  drawing when the displays sleep, the session is locked or a full-screen app covers the desktop, and slows to
  4 fps behind a maximized window.
- **Welcome window** on first launch. It explains each step and asks for location only after you choose to share
  it. It opens again from the menu (**Welcome…**).
- **Simple mode.** On Macs without WebGL (some virtual machines and remote sessions), you get a still version of
  the scene lit for the time of day instead of an error.
- **English and Spanish**, following your Mac's language. To use another language for Screensun only, go to
  **System Settings › General › Language & Region › Applications**.

From the menu bar icon (a small window of light, at the top right of the screen) you choose the scene and the
place, pause the animation, turn on the lock screen picture, open Screensun at login and install the screen saver.

## Download and install

> **The download is older than this README.** Version 1.0.0 (December 12, 2026) is the newest release with an app
> to download. It has the live wallpaper, the lock screen picture and the screen saver, in Spanish only, and its
> lock screen option starts turned on, so it replaces your desktop picture right away (turn off
> "Usar en la pantalla de bloqueo" in the menu to get yours back). Everything under **Unreleased** in
> [`CHANGELOG.md`](CHANGELOG.md) comes with the next release. To try it today, [build it from source](#build-from-source).

1. Open the [Releases page](https://github.com/gadots/Screensun/releases) and download `Screensun.zip` from the
   newest release that has it.
2. Unzip it and move `Screensun.app` to your **Applications** folder.
3. Open it once. Screensun isn't notarized by Apple (there's no Apple Developer account behind it yet, see
   [#4](https://github.com/gadots/Screensun/issues/4)), so macOS blocks it the first time:
   - **macOS 15 and later:** double-click Screensun and close the warning with **Done**. Then go to
     **System Settings › Privacy & Security**, scroll down to the message about Screensun, click
     **Open Anyway** and confirm with your password.
   - **macOS 13 and 14:** right-click (or Control-click) Screensun, choose **Open**, then **Open** again.
   - Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Screensun.app`

   The same steps come in the zip, in `How to open Screensun.txt` and `Cómo abrir Screensun.txt`.
4. Look for the Screensun icon in the menu bar. On a MacBook with a notch, other icons may be hiding it.
   From the menu, **Settings…** (⌘,) opens a window where you can preview every scene, move the time of day or
   play the whole day before choosing one.

The app is signed ad hoc, not with a Developer ID, which is why macOS warns about it.

**Updates.** Screensun tells you when a new version is out (once a week, or with **Check for Updates…** in the
menu) and opens its page. Download the zip and replace the app in Applications: your settings stay. Details in
[`docs/updates.md`](docs/updates.md).

## Permissions and privacy

- **Location.** Screensun asks for your approximate location so the light matches your sun. It uses reduced
  accuracy, rounds it to about 1 km, checks it every 6 hours and keeps it on your Mac. It's optional: you can pick
  a city instead.
- **City search.** Only what you type in **Search City…** goes to Apple Maps, never your location.
- **Desktop picture.** Only touched when the lock screen option is on, and restored when you turn it off or quit.
  With several Spaces, macOS only changes the picture of the active Space on each display.
- **Covered desktop.** To pause behind full-screen apps, Screensun reads where other apps' windows are. It doesn't
  read what's in them and needs no extra permission.
- **Updates.** Once a week Screensun asks GitHub which version is the newest. Nothing about your Mac is sent.
- **No accounts, ads or analytics.** The app is sandboxed. The scene page loads its typeface from Google Fonts.
- **The website.** The public page at [gadots.github.io/Screensun](https://gadots.github.io/Screensun/) and its install
  guide count visits and clicks on their buttons with PostHog, without cookies or anything stored in the browser,
  and skip browsers that send Do Not Track. The app and the scene page send nothing.

## Web page

[`web/index.html`](web/index.html) is the same scene as a single web page with no dependencies (WebGL and
Canvas 2D). The Mac app and the screen saver load this same file. It isn't hosted anywhere yet: open it in a
browser with `open web/index.html`.

- Pick a scene and a place (your browser's location, a listed city or your own coordinates).
- A 24-hour bar with sunrise and sunset, a **Now** button and **Watch the whole day**.
- **Real weather**, a prototype that's off by default: with data from [Open-Meteo](https://open-meteo.com/), the
  light turns grey with the current clouds, rain or fog. For this, your location rounded to about 10 km is sent
  every 30 minutes. It isn't in the Mac app ([#44](https://github.com/gadots/Screensun/issues/44)). Details in
  [`docs/weather.md`](docs/weather.md).
- Tap the wall or press `H` to hide the controls.
- For testing: `#t-1830` in the URL fixes the time, `?lang=en` or `?lang=es` picks the language, and `?nowebgl=1`
  shows the simple scene.

## Build from source

You need macOS 13 or later, Xcode 15 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
cd mac
xcodegen generate
open Screensun.xcodeproj
```

Choose your team under **Signing & Capabilities** for both targets (`Screensun` and `ScreensunSaver`) and run the
**Screensun** scheme. More detail, and how each part of the app works, is in [`mac/README.md`](mac/README.md).

## Tests

- **Unit tests** run on Linux on every PR that touches the app or the web page, and on pushes to `main`: the sun
  math against NOAA's sunrise equation, the scene and city lists shared by the app and the page, the weather
  prototype, and the English and Spanish text. Run them with `node --test web/tests/*.test.mjs` (Node 20 or
  later, nothing to install).
- **Mac tests** build the app and check it on GitHub's Macs (macOS 15 and 26 on Apple silicon, macOS 15 on Intel):
  launch, the wallpaper window, the screen saver, the welcome window, the lock screen picture, the covered desktop,
  denied location, languages and city search. They run when a PR gets the `qa` label (one Mac) or `qa-all` (all
  three), from **Actions › mac › Run workflow**, and on every release. A release only gets its zip if all three
  pass.

What's checked, and what still needs a person on a real Mac (macOS 13 and 14, several displays, sleep and wake),
is in [`docs/QA.md`](docs/QA.md).

## Project status

Screensun is a personal project in active development. Version 1.0.0 is out and the next release is being tested.
Known gaps:

- Not notarized, so the first open takes the extra steps above ([#4](https://github.com/gadots/Screensun/issues/4)).
- On macOS 14 and 15 the screen saver may use more memory over the day, and after an app update the installed saver
  stays on the old version until you install it again ([#13](https://github.com/gadots/Screensun/issues/13)).
- No automatic updates yet ([#9](https://github.com/gadots/Screensun/issues/9)).
- Not yet tested on a real Mac with macOS 13 or 14 ([#6](https://github.com/gadots/Screensun/issues/6)).

Ideas and bugs are in the [issues](https://github.com/gadots/Screensun/issues). What changed in each version is in
[`CHANGELOG.md`](CHANGELOG.md).

## License

There's no license. The code is all rights reserved: you can read it, and fork it on GitHub as GitHub's terms
allow, but you can't reuse it elsewhere without permission.
