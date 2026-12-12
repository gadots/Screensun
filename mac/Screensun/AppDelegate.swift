import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private lazy var wallpaper = WallpaperController(settings: settings)
    private lazy var lockScreen = LockScreenUpdater(wallpaper: wallpaper, settings: settings)
    private let location = LocationProvider()
    private let power = PowerMonitor()
    private var menuBar: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        wallpaper.start()

        menuBar = MenuBarController(settings: settings, actions: .init(
            updateLockScreenNow: { [weak self] in self?.lockScreen.update() },
            restoreWallpapers: { [weak self] in self?.lockScreen.restoreOriginals() }
        ))

        location.onUpdate = { [weak self] place in
            self?.settings.lastKnownPlace = place
        }
        location.onDenied = { [weak self] in
            // Without permission, fall back to a city (or the time zone) and stop asking.
            self?.location.stop()
        }
        if settings.usesAutomaticLocation { location.start() }

        power.onChange = { [weak self] state in
            self?.wallpaper.setRendering(state.shouldRender, fps: state.fps)
        }
        power.start()

        lockScreen.start()

        NotificationCenter.default.addObserver(forName: Settings.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.settingsChanged()
        }
    }

    private func settingsChanged() {
        wallpaper.applySettings()
        if settings.usesAutomaticLocation { location.start() } else { location.stop() }
    }
}
