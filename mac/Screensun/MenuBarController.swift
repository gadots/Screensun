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
        var searchCity: () -> Void
        var drawsSimpleScene: () -> Bool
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
            let note = NSMenuItem(title: "Modo simple: esta Mac no puede dibujar la luz en movimiento", action: nil, keyEquivalent: "")
            note.isEnabled = false
            note.toolTip = "WebGL no está disponible (pasa en algunas máquinas virtuales, sesiones remotas o problemas de la placa de video). El fondo sigue el color de la luz del día."
            menu.addItem(note)
        }
        menu.addItem(.separator())

        // Scenes
        let sceneMenu = NSMenu()
        for scene in Catalog.scenes {
            let item = item(scene.name, #selector(chooseScene(_:)))
            item.representedObject = scene.id
            item.state = scene.id == settings.sceneID ? .on : .off
            sceneMenu.addItem(item)
        }
        let sceneItem = NSMenuItem(title: "Escena: \(Catalog.scene(id: settings.sceneID).name)", action: nil, keyEquivalent: "")
        sceneItem.submenu = sceneMenu
        menu.addItem(sceneItem)

        // Place
        let current = settings.currentPlace
        let needsPermission = settings.locationNeedsPermission
        let placeMenu = NSMenu()
        let autoTitle: String
        if needsPermission {
            autoTitle = "Automática (falta el permiso de ubicación)"
        } else if settings.usesAutomaticLocation, current.source == .location {
            autoTitle = "Automática (\(current.place.name))"
        } else {
            autoTitle = "Automática"
        }
        let auto = item(autoTitle, #selector(chooseAutomaticPlace))
        // #12: never show a location the app can't read as if it were working.
        auto.state = needsPermission ? .mixed : (settings.usesAutomaticLocation ? .on : .off)
        let manual = settings.usesAutomaticLocation ? nil : settings.manualPlace
        placeMenu.addItem(auto)
        if needsPermission {
            let using = current.source == .chosen
                ? "Mientras tanto uso \(current.place.label), la ciudad que elegiste"
                : "Mientras tanto uso \(current.place.name), por tu zona horaria"
            let note = NSMenuItem(title: using, action: nil, keyEquivalent: "")
            note.isEnabled = false
            note.indentationLevel = 1
            placeMenu.addItem(note)
            let allow = item("Permitir la ubicación en Ajustes del Sistema…", #selector(openLocationSettings))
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
            let item = item(place.name, #selector(choosePlace(_:)))
            item.tag = index
            item.state = manual == place ? .on : .off
            placeMenu.addItem(item)
        }
        placeMenu.addItem(.separator())
        placeMenu.addItem(item("Buscar ciudad…", #selector(searchCity)))
        let placeTitle: String
        if needsPermission {
            placeTitle = "Lugar: \(current.place.label) (falta el permiso de ubicación)"
        } else if current.source == .timeZone {
            placeTitle = "Lugar: \(current.place.label) (por tu zona horaria)"
        } else {
            placeTitle = "Lugar: \(current.place.label)"
        }
        let placeItem = NSMenuItem(title: placeTitle, action: nil, keyEquivalent: "")
        placeItem.submenu = placeMenu
        menu.addItem(placeItem)

        menu.addItem(.separator())

        let pause = item("Pausar la animación", #selector(togglePause))
        pause.state = settings.isPaused ? .on : .off
        menu.addItem(pause)

        let lock = item(settings.updatesLockScreen ? "Usar en la pantalla de bloqueo" : "Usar en la pantalla de bloqueo…",
                        #selector(toggleLockScreen))
        lock.state = settings.updatesLockScreen ? .on : .off
        menu.addItem(lock)

        let login = item("Abrir al iniciar sesión", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(item("Instalar salvapantallas…", #selector(installScreenSaver)))
        menu.addItem(item("Bienvenida…", #selector(showWelcome)))
        menu.addItem(item("Ajustes…", #selector(showSettings), key: ","))

        menu.addItem(.separator())
        menu.addItem(item("Salir de Screensun", #selector(quit), key: "q"))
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
        alert.messageText = "¿Usar Screensun en la pantalla de bloqueo?"
        var text = "macOS no permite animar la pantalla de bloqueo, así que Screensun pone una imagen fija "
            + "de la escena como fondo de escritorio y la actualiza cada 10 minutos. Mientras la app está abierta "
            + "no la ves, porque la escena animada la tapa.\n\n"
            + "Tu fondo actual queda guardado y vuelve cuando apagues esta opción o cierres Screensun."
        if actions.picturesMayNotRestore() {
            text += "\n\nTu fondo actual es dinámico o animado de macOS, y puede no volver exactamente igual. "
                + "Si pasa, lo elegís de nuevo en Ajustes del Sistema › Fondo de pantalla."
        }
        alert.informativeText = text
        alert.addButton(withTitle: "Usar en la pantalla de bloqueo")
        alert.addButton(withTitle: "Cancelar")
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
            showAlert("No se pudo cambiar el inicio automático", error.localizedDescription)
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
            showAlert("No se encontró el salvapantallas", "Volvé a descargar Screensun.")
            return
        }
        NSWorkspace.shared.open(saver)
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
