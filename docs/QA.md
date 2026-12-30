# Screensun QA

Two parts: what CI checks on every change, and what still needs a person on a real Mac before a release.

## Unit tests (every PR, on Linux)

`.github/workflows/web.yml` runs `node --test web/tests/*.test.mjs` on every PR that touches `web/`, the
Mac app's Swift code, its `.strings` files or `mac/project.yml`, and on pushes to `main`. It uses Linux minutes, not macOS ones (#15).

| Test | What it checks |
|---|---|
| `sun.test.mjs` | Sunrise and sunset from the page's sun math (the block between the `sun-math` markers in `web/index.html`) match NOAA's sunrise equation within 4 minutes, for 7 cities (both hemispheres and the equator) on both equinoxes and solstices; polar night and midnight sun in Tromsø; noon altitude; the sun due north at noon in Buenos Aires and due south in Madrid; sunrise moving by an hour on daylight saving days |
| `catalog.test.mjs` | The scenes (ids, names, order) and the cities (names, coordinates, time zones) in `mac/Shared/Catalog.swift` match `SCENES` and `PLACES` in `web/index.html`, and the app's default scene exists on the page |
| `weather.test.mjs` | The real-weather prototype (#21, block between the `weather` markers): the Open-Meteo request asks for current clouds, precipitation and weather code with the place rounded to one decimal and no key; bad answers are rejected; more clouds never brighten the sky; rain, snow and fog are fully overcast; the weather shows only in the live light and is dropped after 3 hours |

| `i18n.test.mjs` | The page's text (#19, block between the `i18n` markers): English and Spanish have the same keys and placeholders; every scene, city, weather label and `data-t` key has its text; the app's `?lang=` wins over the browser's languages, and anything else falls back to English; no Spanish is left outside the tables |
| `mac-strings.test.mjs` | The Mac app's text (#19): every `L10n.text("…")` in the Swift code has a Spanish translation in `mac/Shared/es.lproj/Localizable.strings` with the same placeholders; no duplicate or unused keys; scene and city names match the page's; no Spanish is written in the Swift code; the location prompt is English in `mac/project.yml` and Spanish in `InfoPlist.strings`; the What's new notes (`whats-new.json`) have as many lines in Spanish as in English and cover the newest version in `CHANGELOG.md` (#49) |

Run them locally with `node --test web/tests/*.test.mjs` (Node 20 or later, no install).

## Automated (on demand, and on every release)

GitHub's Macs use paid minutes on a private repo, so the Mac jobs run only when asked (#36):

| To test | Do this | Macs |
|---|---|---|
| A PR, quickly | Add the label `qa` to the PR | `macos-15` |
| A PR, fully (before merging something risky) | Add the label `qa-all` | all three |
| A PR again after new commits | Remove the label and add it again | same as the label |
| Any branch, `main` included | Actions › mac › Run workflow, pick the branch and "one Mac" or "all 3 Macs" | one or three |
| A release | Publish the release: it always runs on all three before the disk image and the zip are attached | all three |

Nothing runs by itself on new commits or pushes to `main`. A quick run is one build plus one smoke job
(about 5 to 10 macOS minutes in December 2026); a full run adds two more smoke jobs (about 15 to 20).

The `smoke` job in `.github/workflows/mac.yml` runs the same universal `Screensun.zip` on GitHub's Macs
(real Apple hardware): `macos-15` and `macos-26` on Apple silicon, `macos-15-intel` on Intel.
Each run lists its results in the run summary and uploads screenshots as `qa-<runner>` artifacts.
A release only gets the disk image and the zip attached when all three pass.

| Check | How | Fails the run |
|---|---|---|
| Launch | App still running 25 s after `open` (crash report attached if not) | Yes |
| Wallpaper window | `mac/ci/windows.swift`: one window per display, desktop level, display-sized | Yes |
| Web scene in bundle | App log has no "web/index.html is missing" | Yes |
| Screen saver | `mac/ci/saverhost.swift` loads `Screensun.saver` like the system host, shows it and captures it | Yes |
| Screen saver, 50 starts | `mac/ci/saverlife.swift cycles 50`: a new view per start, kept afterwards like the macOS 14+ host does, and only the "will stop" notification (no `stopAnimation`). Every view must drop its page after "will stop", and the web processes and memory must not grow from start 5 to start 50 (#13) | Yes |
| Screen saver host quits | `saverlife` copied as `legacyScreenSaverCI` (the system host's name): it must quit within a few seconds of "will stop", and must keep running while a preview view is alive (#13) | Yes |
| Installed screen saver version | An older copy in `~/Library/Screen Savers` (version set to 1.0.0 (1)): the app offers to update it once; the same version, or none installed, is not offered (#13) | Yes |
| Welcome on first launch | `mac/ci/welcome.swift` finds the welcome window (600 wide); the app log has no location request before it (#7) | Yes |
| Welcome only once | Relaunch with `--args -hasSeenWelcome YES`: no welcome window | Yes |
| Settings window | Relaunch with `--args -debugShowSettings YES`: `mac/ci/settings.swift` finds the window (720 wide), its preview reports how it draws, and the desktop doesn't fall back to the simple scene with the eight previews open (#14) | Yes |
| Desktop picture on first launch | `mac/ci/wallpaper.swift` before and after launch: the lock screen option is off by default, so the picture must not change (#5) | Yes |
| Lock screen option | Relaunch with `--args -lockScreen YES`: our picture is set and its JPEG is probed; quitting (SIGTERM) restores the original; after a `kill -9`, the next launch restores it. The JPEG must have the display's own pixels (`mac/ci/screenpixels.swift`), not the live scene's 1.5× (#18) | Yes |
| Covered desktop | `mac/ci/cover.swift` covers the display like a full-screen app: the app (run with `-debugStatusLog YES`, which writes `status.log` in its container) reports "desktop hidden" and CPU drops; after it closes, "desktop visible". Covering all but the menu bar and Dock (a maximized window) reports "desktop mostly hidden" (#11) | Yes |
| Hot Mac | Relaunch with `--args -debugThermalState serious`: the app reports drawing at 8 fps | Yes |
| Simple scene without WebGL | Relaunch with `--args -debugNoWebGL YES -debugTime 720 -lockScreen YES`: the page reports the simple scene, the desktop and the saved lock screen picture are not a flat colour, and quitting restores the original picture (#29). The "Renderer" row shows what each runner draws for real (the Intel runner has no WebGL) | Yes |
| Denied location | Relaunch with `--args -debugLocationAccess denied -debugTimeZone America/Argentina/Cordoba`: the light follows Buenos Aires and the app logs that location is denied; then a `location-access` file says `allowed` and `open` brings the app back: it uses the faked location (Córdoba) without a restart (#12) | Yes |
| Languages | The Spanish `.strings` files are in the app and in the screen saver; launched with `--args -AppleLanguages "(en)"` the app logs "Quit Screensun", and with `"(es)"` it logs "Salir de Screensun" (#19) | Yes |
| City search | Relaunch with `--args -debugShowCitySearch YES -debugCitySearchQuery Rosario`: the first Apple Maps result is picked, its time zone is an Argentine one, the light follows it ("from the chosen city") and it's saved in the recent cities. Runs after the place checks, because it leaves Rosario chosen. If the runner can't reach Apple Maps it's reported, not failed (#16) | Yes |
| Send feedback | Relaunch with `--args -debugShowFeedback YES -debugFeedbackText "…"` (after City search, so a city is chosen): the window opens, its GitHub link is `issues/new` with a title and body under 8,000 characters, the body has the note, the version, macOS, the renderer and log lines, and it never contains the place (the one the log names, Rosario, Córdoba, Buenos Aires), a time zone, the user's name, the home folder or anything like coordinates. Nothing is opened (#50) | Yes |
| New version notice | A `latest-release.json` file next to `status.log` stands in for GitHub, with `-debugCheckForUpdates YES`: a newer release with `Screensun.zip` is announced once (a notice that doesn't block quitting) and stays in the menu; the same version, or a newer one without its zip yet, is not (#9) | Yes |
| Disk image opens | The build job checks that `Screensun.dmg` verifies, holds the same app as the zip (signature included), the two notes and a link to Applications. Each Mac then marks it as downloaded (quarantine), opens it with `open` like a double-click and waits for its volume; the picture of its window is `dmg-window.png` (#55) | Yes |
| What's new window | With `-debugWhatsNewVersion` (the newest version in `whats-new.json`) and `-debugWhatsNewFrom 1.1.0`: `mac/ci/whatsnew.swift` finds the window (480 wide), the next launch doesn't show it again, it opens in Spanish with `-AppleLanguages (es)`, and a fresh install (`-hasSeenWelcome NO -debugWhatsNewFrom none`) shows nothing (#49) | Yes |
| CPU and memory | App + WebKit processes sampled for 20 s (the welcome window is open on this first launch, so it includes its preview) | No (reported) |

The Intel runner has no WebGL, so there the app draws its simple scene (a still picture lit for the time of
day, #29) instead of the moving light. It still checks launch, the wallpaper window and screen saver loading on Intel.

What the runners cannot cover: macOS 13 and 14 (GitHub retired those images), more than one display,
display changes, sleep and wake, lock and unlock, battery, real Spaces and full-screen apps, Mission Control,
a real thermal state, and the real screen saver host (`legacyScreenSaver`).

## Manual, on a real Mac (before each release)

Copy this table into the release's QA issue and fill in one column per Mac. File an issue for every ✗ and link it.

| Check | macOS 13 | macOS 14 | macOS 15 | macOS 26 |
|---|---|---|---|---|
| Install from the release zip, first open, Gatekeeper prompt | | | | |
| Welcome: all five steps; the location prompt appears only after "Use My Location"; choices show in the menu | | | | |
| Welcome with keyboard only (Tab, Return, Esc) and with VoiceOver | | | | |
| Settings (menu › Settings…, ⌘,): every scene shows a moving thumbnail; clicking one shows it big; the time slider, "Now" and "Play the Day" change only the window, never the desktop; "Use This Scene" changes the desktop; closing the window leaves the desktop live; About shows the version and build | | | | |
| Settings with VoiceOver and keyboard only; Esc and ⌘W close it; opening Screensun again from Finder shows it | | | | |
| Wallpaper animates on the built-in display | | | | |
| Two displays: both animate; unplug and replug one | | | | |
| Change resolution and scaling | | | | |
| Several Spaces, a full-screen app, Mission Control, Stage Manager | | | | |
| Full-screen app on one display: that scene stops (Activity Monitor), the other keeps going; leaving full screen shows the current light at once, no old frame | | | | |
| Simple scene: in a virtual machine or with WebGL off, the desktop shows the still scene and the menu says "Simple mode" | | | | |
| Location denied: in System Settings turn off Location Services for Screensun; the Place menu says "location permission needed", names the city it uses, and its Settings item opens Location Services. Turning it back on shows your city without quitting | | | | |
| Place › Search City…: type a small city (for example Rafaela) and a city that exists in two countries (Córdoba); each shows its region; the chosen one is ticked under Place with its region, and the light matches its sunrise. Without internet the window says so. Esc and ⌘W close it | | | | |
| Icon: Screensun shows its own icon in Finder, Applications, Login Items and the welcome window; the menu bar shows the window of light in light and dark mode; System Settings › Screen Saver shows its thumbnail | | | | |
| Maximized window: the strip under the menu bar and Dock still changes, slowly; "Show Desktop" and clicking the wallpaper never leave a frozen scene | | | | |
| Desktop icons and widgets stay on top of the scene | | | | |
| Sleep and wake; the scene comes back | | | | |
| Turn on "Use on Lock Screen…": the alert explains it; Cancel changes nothing | | | | |
| With a dynamic or Aerial wallpaper: the alert warns; turning the option off brings it back or the warning was right | | | | |
| Several Spaces with different pictures: turn the option on, lock, then off and quit; note which picture each Space ends with | | | | |
| Lock and unlock; lock screen picture matches the scene and looks sharp on Retina (#18) | | | | |
| Fast user switching | | | | |
| Battery vs. power adapter, Low Power Mode (frame rate drops) | | | | |
| Every menu item; Launch at Login after a restart | | | | |
| Updates: **Check for Updates…** says "up to date" on the newest release; on an older one it shows the notice, and **Open Download Page** opens the release; after replacing the app, scene, city, lock screen and recent cities are the same (#9) |  |  |  |  |
| Language: with macOS in English, the menu, welcome, alerts, screen saver options and location prompt are in English; switch Screensun to Spanish in System Settings › General › Language & Region › Applications and check them again (#19) | | | | |
| Screen saver: install from the menu, preview, Options sheet, real activation | | | | |
| Screen saver on macOS 14 and 15 (#13): start it 20 times (hot corner or `open -a ScreenSaverEngine`); each start shows the moving scene within a second, no black or frozen frame; after each stop, `legacyScreenSaver` is gone in Activity Monitor (or its memory stays flat); the thumbnail in System Settings › Screen Saver keeps moving after a full-screen Preview | | | | |
| Screen saver update (#13): with an older Screensun screen saver installed, opening the new app offers "Update Screen Saver"; System Settings asks to replace it; afterwards Options and the scene work | | | | |
| Location: allow, deny, and change in System Settings | | | | |
| Quit (menu and Force Quit + reopen): the previous desktop picture is restored on every display | | | | |
| 24 h soak: memory and energy in Activity Monitor | | | | |

Apple silicon is the main target. Test an Intel Mac too if one is available.
