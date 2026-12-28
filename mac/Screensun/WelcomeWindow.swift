import AppKit
import ServiceManagement
import SwiftUI

/// The short welcome shown on first launch, and again from the menu ("Welcome…").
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
        window.title = L10n.text("Welcome to Screensun")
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
        // instead of asking out of context. "Automatic" in the menu asks later.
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
                page(L10n.text("Your desktop, in sunlight"),
                     L10n.text("Screensun puts a scene lit by the real sun on your desktop: the light changes color and angle through the day, depending on where you are. There are four short steps."))
            }
        case .location:
            page(L10n.text("Where are you?"),
                 L10n.text("For the light to follow the sun in your city, Screensun needs your approximate location (to the city). It never leaves your Mac. If you prefer, choose a city."))
            HStack(spacing: 10) {
                Button(L10n.text("Use My Location")) { model.useMyLocation() }
                    .keyboardShortcut(.defaultAction)
                Picker(L10n.text("City"), selection: $model.placeIndex) {
                    ForEach(Catalog.places.indices, id: \.self) { Text(Catalog.places[$0].displayName).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
                .accessibilityLabel(L10n.text("City"))
                Button(L10n.text("Choose This City")) { model.useCity() }
            }
        case .lockScreen:
            page(L10n.text("On the lock screen too?"),
                 L10n.text("macOS doesn’t allow an animated lock screen. If you turn this on, Screensun sets a still picture of the scene as your desktop picture and updates it every 10 minutes. Your current picture is saved and comes back when you turn it off or quit Screensun.")
                 + (model.actions.picturesMayNotRestore()
                    ? " " + L10n.text("Your current picture is a dynamic or animated macOS wallpaper, and it may not come back exactly the same.")
                    : ""))
            HStack(spacing: 10) {
                if model.lockScreenOn {
                    Label(L10n.text("Turned On"), systemImage: "checkmark.circle.fill")
                } else {
                    Button(L10n.text("Use on Lock Screen")) { model.turnOnLockScreen() }
                    Text(L10n.text("You can turn it on later from the menu.")).foregroundStyle(.secondary)
                }
            }
        case .extras:
            page(L10n.text("Two more things"), L10n.text("You can change both later from the menu."))
            Toggle(L10n.text("Open Screensun at Login"), isOn: Binding(
                get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            if let error = model.loginError {
                Text(L10n.text("Couldn’t change it: \(error)")).font(.callout).foregroundStyle(.red)
            }
            HStack(spacing: 10) {
                Button(L10n.text("Install Screen Saver…")) { model.actions.installScreenSaver() }
                Text(L10n.text("System Settings asks you to confirm.")).foregroundStyle(.secondary)
            }
        case .menuBar:
            page(L10n.text("Screensun lives in the menu bar"),
                 L10n.text("Look for the little window of light at the top right of the screen. From there you change the scene and the place, pause the animation and see this welcome again. On a MacBook with a notch, if you don’t see it, other icons may be hiding it."))
            Label { Text(L10n.text("Screensun icon")) } icon: { Image("MenuBarIcon") }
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
            Text(L10n.text("Step \(model.step.rawValue + 1) of \(WelcomeModel.Step.allCases.count)"))
                .foregroundStyle(.secondary)
            Spacer()
            if model.step != .hello {
                Button(L10n.text("Back")) { model.back() }
            }
            if model.step == .location {
                Button(L10n.text("Skip")) { model.next() }
            } else {
                Button(model.isLast ? L10n.text("Done") : (model.step == .hello ? L10n.text("Start") : L10n.text("Next"))) { model.next() }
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
