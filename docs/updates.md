# Updates (#9)

Screensun tells you when a new version is out and opens its download page. It doesn't install it by itself.

## How it works

| Part | Where | What it does |
|---|---|---|
| Check | `mac/Screensun/Updater.swift` | Once a week (looked at every 6 hours) it asks GitHub for the latest release: `GET https://api.github.com/repos/gadots/Screensun/releases/latest`, with no account and nothing about the Mac. A fresh install starts counting the week on its first launch, since it's the newest version already. |
| Which release counts | same | Only a published release (not a draft or a pre-release) that already has `Screensun.zip` attached, and whose tag (`v1.2.0`) is a higher version than the app's `CFBundleShortVersionString`. The zip is attached only after the Mac tests pass, so a release is never offered before it can be downloaded. |
| Notice | same | A small window, once per version: "Screensun X is available", with **Open Download Page** and **Later**. It doesn't block the app or quitting. |
| Menu | `mac/Screensun/MenuBarController.swift` | **Download Screensun X…** at the top while a newer version is out, and **Check for Updates…** above Quit, which always answers (up to date, new version, or no connection). |
| What's new | `mac/Screensun/WhatsNew.swift`, `mac/Screensun/whats-new.json` | After an update, a window shows once what changed since the version the Mac had (up to 3 versions), in English or Spanish, from notes bundled in the app (no network). A fresh install shows nothing and only remembers its version; an update from 1.1.0 or earlier counts as coming from before every note. **What's New in Screensun…** in the menu opens it again (#49). Add the lines for each release to `whats-new.json`, newest first: a unit test fails when the newest version in `CHANGELOG.md` has none. |
| Version numbers | `mac/project.yml`, `.github/workflows/mac.yml` | `CFBundleShortVersionString` comes from the release tag and `CFBundleVersion` from the workflow's run number. Before this, XcodeGen wrote 1.0 and 1 into every build. |
| Test | `.github/workflows/mac.yml`, smoke step "New version notice" | A `latest-release.json` file next to `status.log` stands in for GitHub's answer (`-debugStatusLog YES -debugCheckForUpdates YES`). Checks a newer release with its zip (announced once, in the menu, quitting still works), the same version, and a newer one without its zip. Smoke step "What's new window" checks that the notes are in the bundle, the window after an update from 1.1.0 (once, quits with it open, in English and Spanish) and nothing on a fresh install (`-debugWhatsNewVersion`, `-debugWhatsNewFrom`). |

Updating by hand keeps the settings: they live in the app's container
(`~/Library/Containers/app.screensun.Screensun`), not in the app, and the bundle id doesn't change. As long as
the app isn't notarized (#4), macOS may ask for location again, and the first open of each new zip needs the
"Open Anyway" step again. The installed screen saver is a separate copy: when it's older than the one in the new
app, Screensun offers once to update it, and System Settings asks to replace it (#13).

## Why not install updates by themselves

That's what [Sparkle](https://sparkle-project.org) does, and it works with Screensun's ad-hoc builds: it trusts
its own EdDSA signature instead of an Apple Developer ID, removes the quarantine flag (so no "Open Anyway" after
an update) and handles the sandbox. It was built and tested on 2026-12-29 (on GitHub's Intel Mac, 8.0.0 found
8.0.1, installed it in `/Applications` and the new version kept the scene, city and welcome state).

It needs a signing key that lives only in the repo's Actions secrets, and Gad chose not to set one up for now
(2026-12-29). That work is on the branch `claude/sparkle-updates` (Sparkle 2.11.1, signing and appcast with
Node, the `update` test job, the release step that publishes `appcast.xml`). To turn it on later:

1. Make an Ed25519 key in Sparkle's format (the base64 of a 32-byte seed) and add it as the repository secret
   `SPARKLE_PRIVATE_KEY`. The key must never be committed or pasted anywhere else: whoever has it can push
   updates to every installed copy.
2. Merge that branch's changes. Every build then carries the public key, and each release gets `appcast.xml`.
3. The first version with Sparkle is installed by hand once; the ones after it install by themselves.
