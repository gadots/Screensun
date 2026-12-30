import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private lazy var wallpaper = WallpaperController(settings: settings)
    private lazy var lockScreen = LockScreenUpdater(wallpaper: wallpaper, settings: settings)
    private let location = LocationProvider()
    private let power = PowerMonitor()
    private var menuBar: MenuBarController?
    private var termSource: DispatchSourceSignal?
    private var welcome: WelcomeWindowController?
    private var settingsWindow: SettingsWindowController?
    private var citySearch: CitySearchWindowController?
    private var whatsNew: WhatsNewController?
    private var saverCheck: SaverVersionCheck?
    private var feedback: FeedbackWindowController?

    private var locationExplained = false
    private var notedPlace = ""

    /// macOS asks for location only after the welcome explained why (#7), or if the user was asked before.
    private var mayStartLocation: Bool { settings.hasSeenWelcome || locationExplained || !location.needsPermission }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Which language the menus use, with one translated item, so the tests can see it (#19).
        StatusLog.note("language \(L10n.language): \(L10n.text("Quit Screensun"))")
        // Says when a newer version is out (#9).
        Updater.shared.start()
        wallpaper.start()

        menuBar = MenuBarController(settings: settings, actions: .init(
            updateLockScreenNow: { [weak self] in self?.lockScreen.update() },
            restoreWallpapers: { [weak self] in self?.lockScreen.restoreOriginals() },
            picturesMayNotRestore: { [weak self] in self?.lockScreen.currentPicturesMayNotRestore() ?? false },
            showWelcome: { [weak self] in self?.welcome?.show() },
            showSettings: { [weak self] in self?.settingsWindow?.show() },
            showWhatsNew: { [weak self] in self?.whatsNew?.showCurrent() },
            searchCity: { [weak self] in self?.citySearch?.show() },
            drawsSimpleScene: { [weak self] in self?.wallpaper.drawsSimpleScene ?? false },
            sendFeedback: { [weak self] in self?.feedback?.show() }
        ))

        welcome = WelcomeWindowController(settings: settings, actions: .init(
            startLocation: { [weak self] in
                self?.locationExplained = true
                self?.updateLocation()
            },
            locationNeedsPermission: { [weak self] in self?.location.needsPermission ?? false },
            enableLockScreen: { [weak self] in self?.menuBar?.enableLockScreen() },
            picturesMayNotRestore: { [weak self] in self?.lockScreen.currentPicturesMayNotRestore() ?? false },
            installScreenSaver: { [weak self] in self?.menuBar?.installScreenSaver() },
            highlightMenuBarIcon: { [weak self] in self?.menuBar?.highlightIcon() }
        ))

        settingsWindow = SettingsWindowController(settings: settings, actions: .init(
            chooseScene: { [weak self] id in self?.menuBar?.chooseScene(id: id) },
            chooseAutomaticPlace: { [weak self] in self?.menuBar?.chooseAutomaticPlace() },
            useCity: { [weak self] place in self?.menuBar?.useCity(place) },
            searchCity: { [weak self] in self?.citySearch?.show() },
            openLocationSettings: { [weak self] in self?.menuBar?.openLocationSettings() },
            setLockScreen: { [weak self] on in self?.menuBar?.setLockScreen(on) },
            installScreenSaver: { [weak self] in self?.menuBar?.installScreenSaver() },
            showWelcome: { [weak self] in self?.welcome?.show() },
            sendFeedback: { [weak self] in self?.feedback?.show() }
        ))
        feedback = FeedbackWindowController(settings: settings) { [weak self] in
            let power = self?.power.state
            return FeedbackDiagnostics.Facts(drawsSimpleScene: self?.wallpaper.drawsSimpleScene ?? false,
                                             fps: power?.fps ?? 0, drawing: power?.shouldRender ?? false,
                                             power: self?.power.reason ?? "?")
        }
        citySearch = CitySearchWindowController { [weak self] place in self?.menuBar?.useCity(place) }
        whatsNew = WhatsNewController()
        // An installed screen saver older than the app's one: offer to replace it (#13).
        saverCheck = SaverVersionCheck(install: { [weak self] in self?.menuBar?.installScreenSaver() })
        saverCheck?.start()

        location.onUpdate = { [weak self] place in
            self?.settings.lastKnownPlace = place
        }
        location.onAccessChange = { [weak self] access in
            // Denied: the menu says so and the light follows the time zone's city (#12).
            StatusLog.note("location \(access.rawValue)")
            self?.settings.locationAccess = access
        }
        updateLocation()
        location.refresh()
        // macOS may have reported the permission before the callback above was set.
        StatusLog.note("location \(location.access.rawValue)")
        settings.locationAccess = location.access
        notePlace()

        // Permission can change in System Settings while the app runs: look again when the user comes back.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.location.refresh()
        }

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

        // What changed since the version this Mac had (#49). It only remembers the version on a first launch.
        let firstLaunch = !settings.hasSeenWelcome
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.whatsNew?.showIfUpdated(firstLaunch: firstLaunch) }

        if firstLaunch {
            // Let the wallpaper windows appear first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.welcome?.show() }
        } else if UserDefaults.standard.bool(forKey: "debugShowSettings") {
            // `-debugShowSettings YES` opens the settings window at launch, for the automated tests (#14).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.settingsWindow?.show() }
        } else if UserDefaults.standard.bool(forKey: "debugShowCitySearch") {
            // `-debugShowCitySearch YES` opens the city search at launch, for the automated tests (#16).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.citySearch?.show() }
        } else if UserDefaults.standard.bool(forKey: "debugShowFeedback") {
            // `-debugShowFeedback YES` opens Send Feedback at launch, for the automated tests (#50).
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.feedback?.show() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The live window is gone once the app quits, so give the user their own picture back.
        lockScreen.restoreOriginals()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        location.refresh()
        // Opening Screensun again from Finder or Spotlight shows its settings, like other menu bar apps (#14).
        settingsWindow?.show()
        return false
    }

    private func settingsChanged() {
        wallpaper.applySettings()
        updateLocation()
        notePlace()
    }

    /// One line in the log each time the place or its source changes.
    private func notePlace() {
        let (place, source) = settings.currentPlace
        var line = "place \(place.label) from "
        switch source {
        case .location: line += "the location"
        case .chosen: line += "the chosen city"
        case .timeZone: line += "the time zone"
        }
        if settings.locationNeedsPermission { line += " (location denied)" }
        guard line != notedPlace else { return }
        notedPlace = line
        StatusLog.note(line, mentionsPlace: true)
    }

    private func updateLocation() {
        if !settings.usesAutomaticLocation {
            location.stop()
        } else if mayStartLocation {
            location.start()
        }
    }
}
