import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private lazy var wallpaper = WallpaperController(settings: settings)
    private lazy var lockScreen = LockScreenUpdater(wallpaper: wallpaper, settings: settings)
    private let location = LocationProvider()
    private let power = PowerMonitor()
    private var menuBar: MenuBarController?
    private var termSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        wallpaper.start()

        menuBar = MenuBarController(settings: settings, actions: .init(
            updateLockScreenNow: { [weak self] in self?.lockScreen.update() },
            restoreWallpapers: { [weak self] in self?.lockScreen.restoreOriginals() },
            picturesMayNotRestore: { [weak self] in self?.lockScreen.currentPicturesMayNotRestore() ?? false }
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

        // `kill`, `killall` and some updaters send SIGTERM, which skips applicationWillTerminate.
        // Turn it into a normal quit so the user's desktop picture is restored.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        termSource = source

        NotificationCenter.default.addObserver(forName: Settings.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.settingsChanged()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The live window is gone once the app quits, so give the user their own picture back.
        lockScreen.restoreOriginals()
    }

    private func settingsChanged() {
        wallpaper.applySettings()
        if settings.usesAutomaticLocation { location.start() } else { location.stop() }
    }
}
