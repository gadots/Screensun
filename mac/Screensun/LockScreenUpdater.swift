import AppKit

/// macOS does not allow an animated lock screen, but it shows the desktop picture there.
/// Every few minutes this saves a still of the live scene and sets it as each display's desktop picture.
/// The live window covers it while the app runs, so the user only sees it on the lock screen,
/// in Mission Control, and if the app quits.
final class LockScreenUpdater {
    private let wallpaper: WallpaperController
    private let settings: Settings
    private var timer: Timer?
    private var generation = 0

    private lazy var folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Screensun/LockScreen", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    init(wallpaper: WallpaperController, settings: Settings) {
        self.wallpaper = wallpaper
        self.settings = settings
    }

    func start() {
        recoverIfNeeded()
        timer = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { [weak self] _ in self?.update() }
        let ws = NSWorkspace.shared.notificationCenter
        // Refresh right before the Mac sleeps or locks, so the lock screen matches the time of day.
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.update() }
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.update() }
        // Give the page a moment to draw its first frames.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.update() }
    }

    func update() {
        guard settings.updatesLockScreen else { return }
        generation += 1
        let slot = generation % 2   // alternate file names: macOS caches a desktop picture by its URL
        wallpaper.snapshots { [weak self] shots in
            guard let self else { return }
            for (screen, jpeg) in shots {
                self.apply(jpeg, to: screen, slot: slot)
            }
        }
    }

    private func apply(_ jpeg: Data, to screen: NSScreen, slot: Int) {
        let key = String(screen.displayID)
        let url = folder.appendingPathComponent("wall-\(key)-\(slot).jpg")
        let stale = folder.appendingPathComponent("wall-\(key)-\(1 - slot).jpg")
        do {
            try jpeg.write(to: url, options: .atomic)
            rememberOriginal(for: screen)
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [
                .imageScaling: NSNumber(value: NSImageScaling.scaleProportionallyUpOrDown.rawValue),
                .allowClipping: true,
            ])
            try? FileManager.default.removeItem(at: stale)
        } catch {
            NSLog("Screensun: could not set the desktop picture: \(error.localizedDescription)")
        }
    }

    /// True when the picture is one Screensun wrote (it lives in our own folder).
    private func isOurs(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.resolvingSymlinksInPath().path.hasPrefix(folder.resolvingSymlinksInPath().path)
    }

    /// Remember the user's own picture for this display. If they picked a new one while the option
    /// was on, that newer choice is what comes back later.
    private func rememberOriginal(for screen: NSScreen) {
        guard let current = NSWorkspace.shared.desktopImageURL(for: screen), !isOurs(current) else { return }
        var originals = settings.originalWallpapers
        originals[String(screen.displayID)] = current.absoluteString
        settings.originalWallpapers = originals
    }

    /// Put back the pictures the user had before, on every display that still shows a Screensun
    /// picture. A display where the user chose another picture meanwhile is left alone.
    /// Called when the option is turned off and when the app quits.
    func restoreOriginals() {
        var originals = settings.originalWallpapers
        for screen in NSScreen.screens {
            let key = String(screen.displayID)
            guard isOurs(NSWorkspace.shared.desktopImageURL(for: screen)) else {
                originals[key] = nil
                continue
            }
            guard let string = originals[key], let url = URL(string: string) else {
                NSLog("Screensun: no saved desktop picture for display \(key), left as is")
                continue
            }
            do {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
                originals[key] = nil
            } catch {
                NSLog("Screensun: could not restore the desktop picture: \(error.localizedDescription)")
            }
        }
        settings.originalWallpapers = originals
    }

    /// After a crash, a forced quit or a reinstall, a Screensun picture can be left behind with the
    /// option off. Put the user's own picture back.
    func recoverIfNeeded() {
        guard !settings.updatesLockScreen else { return }
        if NSScreen.screens.contains(where: { isOurs(NSWorkspace.shared.desktopImageURL(for: $0)) }) {
            NSLog("Screensun: found a leftover Screensun desktop picture, restoring the original")
            restoreOriginals()
        }
    }

    /// True if some display shows a picture that may not come back exactly as it was, such as a
    /// macOS dynamic or Aerial wallpaper (not a plain image file), or a file that no longer exists.
    func currentPicturesMayNotRestore() -> Bool {
        let plain: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp"]
        return NSScreen.screens.contains { screen in
            guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return true }
            if isOurs(url) { return false }
            return !plain.contains(url.pathExtension.lowercased())
                || !FileManager.default.fileExists(atPath: url.path)
        }
    }
}
