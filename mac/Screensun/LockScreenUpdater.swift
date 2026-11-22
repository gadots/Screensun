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
            for (screen, image) in shots {
                self.apply(image, to: screen, slot: slot)
            }
        }
    }

    private func apply(_ image: NSImage, to screen: NSScreen, slot: Int) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        let key = String(screen.displayID)
        let url = folder.appendingPathComponent("wall-\(key)-\(slot).png")
        let stale = folder.appendingPathComponent("wall-\(key)-\(1 - slot).png")
        do {
            try png.write(to: url, options: .atomic)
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

    private func rememberOriginal(for screen: NSScreen) {
        let key = String(screen.displayID)
        guard settings.originalWallpapers[key] == nil,
              let current = NSWorkspace.shared.desktopImageURL(for: screen),
              !current.path.hasPrefix(folder.path) else { return }
        var originals = settings.originalWallpapers
        originals[key] = current.absoluteString
        settings.originalWallpapers = originals
    }

    /// Put back the wallpapers the user had before, when they turn the lock screen option off.
    func restoreOriginals() {
        let originals = settings.originalWallpapers
        for screen in NSScreen.screens {
            guard let string = originals[String(screen.displayID)], let url = URL(string: string) else { continue }
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
        settings.originalWallpapers = [:]
    }
}
