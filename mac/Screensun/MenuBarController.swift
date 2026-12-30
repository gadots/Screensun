import AppKit
import ServiceManagement

/// The sun icon in the menu bar and its menu.
final class MenuBarController: NSObject, NSMenuDelegate {
    struct Actions {
        var updateLockScreenNow: () -> Void
        var restoreWallpapers: () -> Void
        var picturesMayNotRestore: () -> Bool
        var showWelcome: () -> Void
        var showSettings: () -> Void
        var showWhatsNew: () -> Void
        var searchCity: () -> Void
        var drawsSimpleScene: () -> Bool
        /// Opens Send Feedback (#50).
        var sendFeedback: () -> Void
    }

    private let settings: Settings
    private let actions: Actions
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    init(settings: Settings, actions: Actions) {
        self.settings = settings
        self.actions = actions
        super.init()
        if let button = statusItem.button {
            // The app icon's window of light, drawn flat (#8). macOS tints it for light and dark menu bars.
            let icon = NSImage(named: "MenuBarIcon")
                ?? NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Screensun")
            icon?.isTemplate = true
            icon?.accessibilityDescription = "Screensun"
            button.image = icon
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    // Rebuild every time it opens so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let title = NSMenuItem(title: "Screensun", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        if actions.drawsSimpleScene() {
            // #29: without WebGL the page draws a still version of the scene.
            let note = NSMenuItem(title: L10n.text("Simple mode: this Mac can’t draw the moving light"), action: nil, keyEquivalent: "")
            note.isEnabled = false
            note.toolTip = L10n.text("WebGL isn’t available (this happens in some virtual machines, remote sessions and with graphics card problems). The background still follows the color of daylight.")
            menu.addItem(note)
        }
        if let release = Updater.shared.available {
            // #9: a newer version is out; this opens its download page.
            menu.addItem(item(L10n.text("Download Screensun \(release.version)…"), #selector(openReleasePage)))
        }
        menu.addItem(.separator())

        // Scenes
        let sceneMenu = NSMenu()
        for scene in Catalog.scenes {
            let item = item(scene.displayName, #selector(chooseScene(_:)))
            item.representedObject = scene.id
            item.state = scene.id == settings.sceneID ? .on : .off
            sceneMenu.addItem(item)
        }
        let sceneItem = NSMenuItem(title: L10n.text("Scene: \(Catalog.scene(id: settings.sceneID).displayName)"), action: nil, keyEquivalent: "")
        sceneItem.submenu = sceneMenu
        menu.addItem(sceneItem)

        // Place
        let current = settings.currentPlace
        let needsPermission = settings.locationNeedsPermission
        let placeMenu = NSMenu()
        let autoTitle: String
        if needsPermission {
            autoTitle = L10n.text("Automatic (location permission needed)")
        } else if settings.usesAutomaticLocation, current.source == .location {
            autoTitle = L10n.text("Automatic (\(current.place.displayName))")
        } else {
            autoTitle = L10n.text("Automatic")
        }
        let auto = item(autoTitle, #selector(chooseAutomaticPlace))
        // #12: never show a location the app can't read as if it were working.
        auto.state = needsPermission ? .mixed : (settings.usesAutomaticLocation ? .on : .off)
        let manual = settings.usesAutomaticLocation ? nil : settings.manualPlace
        placeMenu.addItem(auto)
        if needsPermission {
            let using = current.source == .chosen
                ? L10n.text("Meanwhile using \(current.place.label), the city you chose")
                : L10n.text("Meanwhile using \(current.place.label), from your time zone")
            let note = NSMenuItem(title: using, action: nil, keyEquivalent: "")
            note.isEnabled = false
            note.indentationLevel = 1
            placeMenu.addItem(note)
            let allow = item(L10n.text("Allow Location in System Settings…"), #selector(openLocationSettings))
            allow.indentationLevel = 1
            placeMenu.addItem(allow)
        }
        // Cities found by search (#16), newest first. A chosen one that isn't listed stays at the top too.
        var recents = settings.recentPlaces
        if let manual, !Catalog.places.contains(manual), !recents.contains(where: { $0.isSameCity(as: manual) }) {
            recents.insert(manual, at: 0)
        }
        if !recents.isEmpty {
            placeMenu.addItem(.separator())
            for place in recents {
                let item = item(place.label, #selector(chooseRecentPlace(_:)))
                item.representedObject = try? JSONEncoder().encode(place)
                item.state = manual.map { $0.isSameCity(as: place) } == true ? .on : .off
                placeMenu.addItem(item)
            }
        }
        placeMenu.addItem(.separator())
        for (index, place) in Catalog.places.enumerated() {
            let item = item(place.displayName, #selector(choosePlace(_:)))
            item.tag = index
            item.state = manual == place ? .on : .off
            placeMenu.addItem(item)
        }
        placeMenu.addItem(.separator())
        placeMenu.addItem(item(L10n.text("Search City…"), #selector(searchCity)))
        let placeTitle: String
        if needsPermission {
            placeTitle = L10n.text("Place: \(current.place.label) (location permission needed)")
        } else if current.source == .timeZone {
            placeTitle = L10n.text("Place: \(current.place.label) (from your time zone)")
        } else {
            placeTitle = L10n.text("Place: \(current.place.label)")
        }
        let placeItem = NSMenuItem(title: placeTitle, action: nil, keyEquivalent: "")
        placeItem.submenu = placeMenu
        menu.addItem(placeItem)

        menu.addItem(.separator())

        let pause = item(L10n.text("Pause Animation"), #selector(togglePause))
        pause.state = settings.isPaused ? .on : .off
        menu.addItem(pause)

        let lock = item(settings.updatesLockScreen ? L10n.text("Use on Lock Screen") : L10n.text("Use on Lock Screen…"),
                        #selector(toggleLockScreen))
        lock.state = settings.updatesLockScreen ? .on : .off
        menu.addItem(lock)

        let login = item(L10n.text("Open at Login"), #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(item(L10n.text("Install Screen Saver…"), #selector(installScreenSaver)))
        menu.addItem(item(L10n.text("Welcome…"), #selector(showWelcome)))
        menu.addItem(item(L10n.text("Settings…"), #selector(showSettings), key: ","))

        menu.addItem(.separator())
        menu.addItem(item(L10n.text("What’s New in Screensun…"), #selector(showWhatsNew)))
        menu.addItem(item(L10n.text("Send Feedback…"), #selector(sendFeedback)))
        menu.addItem(item(L10n.text("Check for Updates…"), #selector(checkForUpdates)))
        menu.addItem(item(L10n.text("Quit Screensun"), #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func chooseScene(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        chooseScene(id: id)
    }

    /// Also used by the settings window (#14).
    func chooseScene(id: String) {
        settings.sceneID = id
        // Let the new scene draw before saving it for the lock screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: actions.updateLockScreenNow)
    }

    @objc func chooseAutomaticPlace() {
        settings.usesAutomaticLocation = true
        // Choosing it again while macOS denies it is a request to fix that.
        if settings.locationAccess == .denied { openLocationSettings() }
    }

    /// System Settings › Privacy & Security › Location Services.
    @objc func openLocationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func choosePlace(_ sender: NSMenuItem) {
        guard Catalog.places.indices.contains(sender.tag) else { return }
        useCity(Catalog.places[sender.tag])
    }

    @objc private func chooseRecentPlace(_ sender: NSMenuItem) {
        guard let data = sender.representedObject as? Data,
              let place = try? JSONDecoder().decode(Place.self, from: data) else { return }
        useCity(place)
    }

    @objc private func searchCity() {
        actions.searchCity()
    }

    /// Follow a city chosen by hand: from the list, the recent ones or the search window (#16).
    func useCity(_ place: Place) {
        settings.manualPlace = place
        settings.usesAutomaticLocation = false
        settings.remember(place)
    }

    @objc private func togglePause() {
        settings.isPaused.toggle()
    }

    @objc private func toggleLockScreen() {
        setLockScreen(!settings.updatesLockScreen)
    }

    /// Turning it on asks first, because it replaces the desktop picture (#5). Also used by the settings window.
    func setLockScreen(_ on: Bool) {
        guard on != settings.updatesLockScreen else { return }
        if !on {
            settings.updatesLockScreen = false
            actions.restoreWallpapers()
            return
        }
        guard confirmLockScreen() else { return }
        settings.updatesLockScreen = true
        actions.updateLockScreenNow()
    }

    /// Ask before Screensun replaces the user's desktop picture.
    private func confirmLockScreen() -> Bool {
        let alert = NSAlert()
        alert.messageText = L10n.text("Use Screensun on the lock screen?")
        var text = L10n.text("macOS doesn’t allow an animated lock screen, so Screensun sets a still picture of the scene as your desktop picture and updates it every 10 minutes. You don’t see it while the app is open, because the moving scene covers it.")
            + "\n\n" + L10n.text("Your current picture is saved and comes back when you turn this option off or quit Screensun.")
        if actions.picturesMayNotRestore() {
            text += "\n\n" + L10n.text("Your current picture is a dynamic or animated macOS wallpaper, and it may not come back exactly the same. If that happens, choose it again in System Settings › Wallpaper.")
        }
        alert.informativeText = text
        alert.addButton(withTitle: L10n.text("Use on Lock Screen"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            showAlert(L10n.text("Couldn’t change Open at Login"), error.localizedDescription)
        }
    }

    @objc private func showWelcome() {
        actions.showWelcome()
    }

    @objc private func showSettings() {
        actions.showSettings()
    }

    /// Turn the lock screen option on after the user agreed (in the welcome window).
    func enableLockScreen() {
        settings.updatesLockScreen = true
        actions.updateLockScreenNow()
    }

    /// Briefly highlight the sun in the menu bar so the user can find it.
    func highlightIcon() {
        guard let button = statusItem.button else { return }
        for i in 0..<6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 * Double(i)) {
                button.highlight(i % 2 == 0)
            }
        }
    }

    @objc func installScreenSaver() {
        // Opening the bundled .saver makes System Settings offer to install it.
        guard let saver = Bundle.main.url(forResource: "Screensun", withExtension: "saver") else {
            showAlert(L10n.text("The screen saver wasn’t found"), L10n.text("Download Screensun again."))
            return
        }
        NSWorkspace.shared.open(saver)
    }

    @objc private func showWhatsNew() {
        actions.showWhatsNew()
    }

    @objc private func sendFeedback() {
        actions.sendFeedback()
    }

    @objc private func checkForUpdates() {
        Updater.shared.checkNow()
    }

    @objc private func openReleasePage() {
        Updater.shared.openReleasePage()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
