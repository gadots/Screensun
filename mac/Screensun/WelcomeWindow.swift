import AppKit
import ServiceManagement
import SwiftUI

/// The short welcome shown on first launch, and again from the menu ("Bienvenida…").
/// It explains the app before macOS asks for location, offers the lock screen option (#5),
/// Launch at Login and the screen saver, and points at the menu bar icon.
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    struct Actions {
        var startLocation: () -> Void
        var locationNeedsPermission: () -> Bool
        var enableLockScreen: () -> Void
        var picturesMayNotRestore: () -> Bool
        var installScreenSaver: () -> Void
        var highlightMenuBarIcon: () -> Void
    }

    static let size = NSSize(width: 600, height: 460)

    private let settings: Settings
    private let actions: Actions
    private var window: NSWindow?
    private var model: WelcomeModel?

    init(settings: Settings, actions: Actions) {
        self.settings = settings
        self.actions = actions
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = WelcomeModel(settings: settings, actions: actions) { [weak self] in self?.window?.close() }
        let root = WelcomeView(model: model, background: SceneBackground(settings: settings))
        let window = KeyClosingWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Bienvenida a Screensun"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: root)
        window.setContentSize(Self.size)
        window.center()
        window.delegate = self
        self.window = window
        self.model = model
        NSLog("Screensun: welcome shown")
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        model?.finish()
        window = nil
        model = nil
    }
}

// MARK: - Model

final class WelcomeModel: ObservableObject {
    enum Step: Int, CaseIterable {
        case hello, location, lockScreen, extras, menuBar
    }

    @Published var step: Step = .hello
    @Published var placeIndex: Int
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var lockScreenOn: Bool
    @Published var loginError: String?

    let settings: Settings
    let actions: WelcomeWindowController.Actions
    private let close: () -> Void
    private var locationChosen = false

    init(settings: Settings, actions: WelcomeWindowController.Actions, close: @escaping () -> Void) {
        self.settings = settings
        self.actions = actions
        self.close = close
        lockScreenOn = settings.updatesLockScreen
        let manual = settings.manualPlace.flatMap { Catalog.places.firstIndex(of: $0) }
        placeIndex = manual ?? Catalog.places.firstIndex(of: Catalog.place(forTimeZone: Settings.timeZone)) ?? 0
    }

    var isLast: Bool { step == Step.allCases.last }

    func next() {
        if let following = Step(rawValue: step.rawValue + 1) { step = following } else { close() }
        if step == .menuBar { actions.highlightMenuBarIcon() }
    }

    func back() {
        if let previous = Step(rawValue: step.rawValue - 1) { step = previous }
    }

    func useMyLocation() {
        locationChosen = true
        settings.usesAutomaticLocation = true
        actions.startLocation()   // macOS asks now, right after the explanation
        next()
    }

    func useCity() {
        locationChosen = true
        settings.manualPlace = Catalog.places[placeIndex]
        settings.usesAutomaticLocation = false
        next()
    }

    func turnOnLockScreen() {
        actions.enableLockScreen()
        lockScreenOn = settings.updatesLockScreen
        next()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Called when the window closes, at any step.
    func finish() {
        settings.hasSeenWelcome = true
        // Closed before the location step on a Mac that was never asked: follow the time zone
        // instead of asking out of context. "Automática" in the menu asks later.
        if !locationChosen && actions.locationNeedsPermission() {
            settings.usesAutomaticLocation = false
        }
        actions.startLocation()
    }
}

// MARK: - Views

struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    let background: SceneBackground

    var body: some View {
        ZStack {
            background
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 14) {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                    footer
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding(20)
            }
        }
        .frame(width: WelcomeWindowController.size.width, height: WelcomeWindowController.size.height)
        .animation(.easeInOut(duration: 0.2), value: model.step)
    }

    @ViewBuilder private var content: some View {
        switch model.step {
        case .hello:
            HStack(alignment: .top, spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                page("Tu escritorio, con la luz del sol",
                     "Screensun pone en el fondo una escena con la luz del sol real: cambia de color y de ángulo a lo "
                     + "largo del día, según dónde estás. Son cuatro pasos cortos.")
            }
        case .location:
            page("¿Dónde estás?",
                 "Para que la luz siga al sol de tu ciudad, Screensun necesita tu ubicación aproximada (a nivel de "
                 + "ciudad). No sale de tu Mac. Si preferís, elegí una ciudad.")
            HStack(spacing: 10) {
                Button("Usar mi ubicación") { model.useMyLocation() }
                    .keyboardShortcut(.defaultAction)
                Picker("Ciudad", selection: $model.placeIndex) {
                    ForEach(Catalog.places.indices, id: \.self) { Text(Catalog.places[$0].name).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
                .accessibilityLabel("Ciudad")
                Button("Elegir esta ciudad") { model.useCity() }
            }
        case .lockScreen:
            page("¿También en la pantalla de bloqueo?",
                 "macOS no permite animar la pantalla de bloqueo. Si activás esta opción, Screensun pone una imagen "
                 + "fija de la escena como fondo de escritorio y la actualiza cada 10 minutos. Tu fondo actual queda "
                 + "guardado y vuelve cuando la apagues o cierres Screensun."
                 + (model.actions.picturesMayNotRestore()
                    ? " Tu fondo actual es dinámico o animado de macOS, y puede no volver exactamente igual."
                    : ""))
            HStack(spacing: 10) {
                if model.lockScreenOn {
                    Label("Activada", systemImage: "checkmark.circle.fill")
                } else {
                    Button("Usar en la pantalla de bloqueo") { model.turnOnLockScreen() }
                    Text("Podés activarla después desde el menú.").foregroundStyle(.secondary)
                }
            }
        case .extras:
            page("Dos cosas más", "Las dos se pueden cambiar después desde el menú.")
            Toggle("Abrir Screensun al iniciar sesión", isOn: Binding(
                get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            if let error = model.loginError {
                Text("No se pudo cambiar: \(error)").font(.callout).foregroundStyle(.red)
            }
            HStack(spacing: 10) {
                Button("Instalar salvapantallas…") { model.actions.installScreenSaver() }
                Text("Ajustes del Sistema te pide confirmarlo.").foregroundStyle(.secondary)
            }
        case .menuBar:
            page("Screensun vive en la barra de menú",
                 "Buscá la ventanita de luz arriba a la derecha de la pantalla. Desde ahí cambiás la escena y el lugar, pausás "
                 + "la animación y volvés a ver esta bienvenida. En una MacBook con notch, si no lo ves, puede estar "
                 + "tapado por otros íconos.")
            Label { Text("Ícono de Screensun") } icon: { Image("MenuBarIcon") }
                .font(.title3)
        }
    }

    private func page(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        HStack {
            Text("Paso \(model.step.rawValue + 1) de \(WelcomeModel.Step.allCases.count)")
                .foregroundStyle(.secondary)
            Spacer()
            if model.step != .hello {
                Button("Atrás") { model.back() }
            }
            if model.step == .location {
                Button("Saltear") { model.next() }
            } else {
                Button(model.isLast ? "Listo" : (model.step == .hello ? "Empezar" : "Siguiente")) { model.next() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// The live scene behind the welcome panel. Decoration only: hidden from VoiceOver and clicks.
struct SceneBackground: NSViewRepresentable {
    let settings: Settings

    func makeNSView(context: Context) -> SceneWebView {
        let view = SceneWebView(frame: NSRect(origin: .zero, size: WelcomeWindowController.size), mode: .preview,
                                sceneID: settings.sceneID, place: settings.effectivePlace, fps: 30, bundle: .main)
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ nsView: SceneWebView, context: Context) {}
}

/// Esc and Command-W close the welcome, the settings window and the city search (the app has no main menu
/// to provide them).
final class KeyClosingWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { close() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
