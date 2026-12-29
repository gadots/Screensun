# Automatic updates (#9)

Screensun checks for a new version once a week, downloads it, checks its signature and replaces itself in
`/Applications`. The settings (scene, city, lock screen, recent cities, the welcome already seen) stay, because
they live in the app's container (`~/Library/Containers/app.screensun.Screensun`), which an update doesn't touch.

## The choice: Sparkle 2

| Option | Installs the update | Works without an Apple Developer ID | Work |
|---|---|---|---|
| **[Sparkle 2](https://sparkle-project.org)** (chosen) | Yes, in place, and relaunches if asked | Yes: it trusts its own EdDSA signature, so an ad-hoc signed app can update | A key, an appcast per release |
| "New version available" check against the GitHub Releases API | No: it opens the download page, and the user repeats the install and the "Open Anyway" step | Yes | Small |
| Homebrew cask | Only for people who use Homebrew | Yes | A tap to keep up to date |
| Mac App Store | Yes | No (needs the developer account, and the screen saver has to go, #26) | Large |

Sparkle is the standard updater for Mac apps outside the App Store, and it fits the way Screensun ships today:

- **Ad-hoc signed builds.** Sparkle accepts an update when its EdDSA signature matches the key in the installed
  app, even if the Apple code signature changed, which it does on every ad-hoc build. Once Screensun gets a
  Developer ID (#4), Sparkle keeps working with the same key.
- **Sandboxed app.** Sparkle's installer service replaces the app from outside the sandbox
  (`SUEnableInstallerLauncherService`, plus a `mach-lookup` exception in the entitlements).
- **No Gatekeeper step after an update.** Sparkle removes the quarantine flag from what it installs, so the
  "Open Anyway" step happens only on the first install.
- **Privacy.** A check is one request for `appcast.xml` on github.com. Sparkle's system profile is off: nothing
  about the Mac is sent.

## How it works

| Part | Where | What it does |
|---|---|---|
| Updater | `mac/Screensun/Updater.swift` | Starts Sparkle when the build has a key, and logs every step to `status.log` (with `-debugStatusLog YES`). A check that finds something while the app is in the background doesn't pop a window: the menu shows **Install Screensun X…** instead. Right after launch or login, Sparkle's window opens. |
| Menu | `mac/Screensun/MenuBarController.swift` | **Check for Updates…** above Quit (only in builds with a key). |
| Settings | `mac/project.yml` | Sparkle 2.11.1 as a Swift package. Info.plist: `SUFeedURL` (the latest release's `appcast.xml`), `SUPublicEDKey`, a check every 7 days (`SUScheduledCheckInterval` 604800) with no "may I check?" question (`SUEnableAutomaticChecks`). In Sparkle's window the user can also choose to install updates without being asked. |
| Build number | `.github/workflows/mac.yml` | `CFBundleVersion` is the run number of the mac workflow, so every release has a higher one than the last. Sparkle compares it, not the version name. |
| Signing and appcast | `mac/release/sparkle.mjs` | Plain Node, no packages: derives the public key from the private one, signs the zip (Ed25519) and writes `appcast.xml`, with the release notes. Tested in `web/tests/sparkle.test.mjs`. |
| Release | `.github/workflows/mac.yml`, job `attach` | After the smoke and update tests pass on all three Macs, attaches `Screensun.zip` and then `appcast.xml` to the release. The feed URL `releases/latest/download/appcast.xml` always points at the newest published release, so a draft or a pre-release is never offered. |
| Test | `.github/workflows/mac.yml`, job `update` | Makes an "8.0.0" and an "8.0.1" from the build, signed with a throwaway key, serves an appcast on 127.0.0.1, and checks that 8.0.0 finds 8.0.1, installs it in `/Applications` when it quits, and that 8.0.1 starts with the scene, city and welcome state chosen before. It also lists any question macOS shows at that launch. |

The installed screen saver (`~/Library/Screen Savers`) is a copy made by **Install Screen Saver…**, so it stays
on the old version after an update until it's installed again. Updating it by itself is part of #13. The screen
saver inside the app does update.

## One-time setup (Gad)

Updates need a signing key. Its private half goes into the repo's Actions secrets; it must never be committed or
pasted anywhere else, because whoever has it can push updates to every installed Screensun.

1. Download `Sparkle-2.11.1.tar.xz` from [Sparkle's 2.11.1 release](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1)
   and double-click it: it unpacks into a `Sparkle-2.11.1` folder in Downloads.
2. In Terminal, make the key. It's saved in your login keychain (that's the backup) and it prints the public key:

   ```
   ~/Downloads/Sparkle-2.11.1/bin/generate_keys --account screensun
   ```

   If the folder has another name, drag `generate_keys` from Finder into Terminal instead of typing the path.
3. Copy the private key to the clipboard, and delete the file it passes through:

   ```
   ~/Downloads/Sparkle-2.11.1/bin/generate_keys --account screensun -x /tmp/screensun-key && pbcopy < /tmp/screensun-key && rm /tmp/screensun-key
   ```

4. On GitHub: **Settings › Secrets and variables › Actions › New repository secret**. Name
   `SPARKLE_PRIVATE_KEY`, paste the value, **Add secret**.

From then on every Mac build carries the public key (the build log shows "Updates on"), and a release refuses to
go out without it.

## Each release

Nothing changes: publish the release on GitHub as before (tag `vX.Y.Z`). The workflow builds it, tests it on
three Macs, attaches the zip and then the appcast. From then on, installed copies see it at their next weekly
check, or right away with **Check for Updates…**. The release notes show in Sparkle's window.

Versions 1.0.0 and 1.0.1 have no updater: the first release with this one has to be installed by hand, once.

## If something goes wrong

- **The key leaks:** make a new one (steps 2 and 3 with `--account screensun-2`), replace
  the secret, and publish a release. Copies with the old key can't verify it, so they need one manual install.
- **The release has no appcast:** the `attach` job failed or the secret is missing; the run's log says which.
  Re-run the workflow after fixing it.
- **A Mac doesn't update:** run it with `open /Applications/Screensun.app --args -debugStatusLog YES` and read
  `~/Library/Containers/app.screensun.Screensun/Data/Library/Application Support/Screensun/status.log`.
