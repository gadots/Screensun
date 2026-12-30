# Changelog

What changed in each Screensun version for Mac. The newest is first.
Dates are when the version was published. See also the [releases](https://github.com/gadots/Screensun/releases).

## 1.2.0 (2026-12-30)

Screensun 1.1.0 can't tell you about new versions yet, so download 1.2.0 by hand once, from the release page or
the web page, and replace the app. From 1.2.0 on, Screensun tells you when the next one is out.

### New
- Screensun tells you when a new version is out: once a week it looks at GitHub, and if there's a newer release
  it says so once and adds **Download Screensun X…** to the menu, which opens the release page.
  **Check for Updates…** in the menu looks right away. Replacing the app keeps your settings (#9).
- Each release has a disk image, `Screensun.dmg`: open it and drag Screensun onto the Applications folder, no
  unzipping. The zip is still there. macOS still asks for the one-time step in System Settings, because the app
  isn't notarized yet (#55).
- After an update, a What's new window shows once what changed, in English or Spanish. **What's New in
  Screensun…** in the menu opens it again (#49).
- **Send Feedback…** in the menu (and in Settings › About): say what's wrong, share an idea or what you like.
  It opens a new issue on GitHub with your text and, if you want, technical details you can read first
  (version, macOS, Mac model, scene, renderer, recent log lines; never your place or your name). Screensun sends
  nothing itself: you submit the issue on GitHub (#50).

### Fixed
- The app and the screen saver show their real version and build number (Finder and Settings › About said
  1.0 (1)) (#9).
- On macOS 14 and 15 the screen saver no longer piles up memory each time it runs, and when the installed screen
  saver is older than the app's, Screensun offers to update it (#13).

## 1.1.0 (2026-12-29)

The 1.0.1 release (2026-12-23) went out without an app to download; 1.1.0 includes all of it.

### New
- Screensun speaks English and Spanish, following the Mac's language: menus, welcome, alerts, the screen saver
  options, the location prompt, scene and city names, and the web page (#19).
- Welcome window on first launch: what the app does, location (explained before macOS asks), lock screen,
  open at login and the screen saver, and where the menu bar icon is. It opens again from the menu (#7, #31).
- App icon, menu bar icon and screen saver thumbnail: sunlight through an arched window on a warm wall (#8, #35).
- Search any city from the menu (Place › Search City…, "Buscar ciudad…" in Spanish) with Apple Maps. The last
  five you chose stay in the Place menu. Only what you type goes to Apple, never your location (#16).
- Settings window (menu › Settings…, ⌘,): a live preview of every scene, a time slider and "Play the Day" to see
  the light at any hour without touching the desktop, the general options, and the version in About (#14).
- Automated tests for the sun math and the scene and city lists, on Linux for every PR (#15, #40).
- The zip comes with the steps to open Screensun the first time, in English and Spanish (#48).

### Better
- The desktop picture is only replaced for the lock screen after you turn that option on, and your own picture
  comes back when you turn it off or quit, even after a crash (#5, #30).
- The scene stops drawing while a full-screen app covers the desktop, draws at 4 fps behind a maximized window,
  and at 8 fps when the Mac is hot (#11, #32).
- When location access is denied, the Place menu says so, uses the city you chose before or the one for your
  time zone, and opens System Settings to allow it. Allowing it later works without restarting (#12, #34).
- The lock screen picture is drawn at the display's own resolution (twice as sharp on Retina), not at the
  lower size the live scene uses to stay smooth (#18).

### Fixed
- Macs without WebGL (some virtual machines and remote sessions) show a still version of the scene instead of
  an error message, and the menu says "Modo simple" (#29, #33).

### Behind the scenes
- Automated tests on GitHub's Macs: macOS 15 and 26 on Apple silicon and macOS 15 on Intel (#27, #28).
- Those tests run only when asked: the `qa` or `qa-all` label on a PR, Run workflow, or a release (#36, #37).
- Release titles read "Screensun X.Y.Z"; CI actions moved to their Node 24 versions (#25).
- The build is still ad-hoc signed and not notarized (#4 is on hold), so the first launch needs one extra step:
  Open Anyway in System Settings on macOS 15 or later, right-click › Open on macOS 13 and 14 (#48).

## 1.0.0 (2026-12-12)

First release for Mac.

- Animated desktop wallpaper that follows the sun's light through the day, on every display.
- Lock screen image with the same scene.
- Screen saver.
