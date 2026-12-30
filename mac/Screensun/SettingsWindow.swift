import AppKit
import ServiceManagement
import SwiftUI

/// The settings window (#14), opened from the menu ("Settings…", ⌘,).
/// Its scene previews are its own web views: moving the time or trying a scene never touches the
/// desktop, and everything goes back to live when the window closes, because the previews close with it.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    struct Actions {
        var chooseScene: (String) -> Void
        var chooseAutomaticPlace: () -> Void
        var useCity: (Place) -> Void
        /// Opens the city search window (#16).
        var searchCity: () -> Void
        var openLocationSettings: () -> Void
        /// Asks first when turning it on (#5).
        var setLockScreen: (Bool) -> Void
        var installScreenSaver: () -> Void
        var showWelcome: () -> Void
        /// Opens Send Feedback (#50).
        var sendFeedback: () -> Void
    }

    static let size = NSSize(width: 720, height: 700)

    private let settings: Settings
    private let actions: Actions
    private var window: NSWindow?
    private var model: SettingsModel?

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
        let model = SettingsModel(settings: settings, actions: actions)
        let window = KeyClosingWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                                      styleMask: [.titled, .closable, .miniaturizable],
                                      backing: .buffered, defer: false)
        window.title = L10n.text("Screensun Settings")
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(model: model))
        window.setContentSize(Self.size)
        window.center()
        window.delegate = self
        self.window = window
        self.model = model
        StatusLog.note("settings shown")
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // Drop the previews, so they stop drawing and free their memory.
        window?.contentView = nil
        model?.stop()
        window = nil
        model = nil
        StatusLog.note("settings closed")
    }
}

// MARK: - Model

final class SettingsModel: ObservableObject {
    enum Tab: Hashable { case scenes, general, about }

    @Published var tab: Tab = .scenes

    /// The scene in the big preview. It goes on the desktop only with "Use This Scene".
    @Published var previewSceneID: String
    @Published private(set) var desktopSceneID: String

    // Time of the previews, in minutes after local midnight.
    @Published var minutes: Double = 0
    @Published private(set) var isLive = true
    @Published private(set) var isPlaying = false
    @Published private(set) var sunrise: Double?
    @Published private(set) var sunset: Double?
    /// The big preview has said what time it shows at least once.
    @Published private(set) var hasTime = false

    // General
    /// -1 is "Automatic", 0 and up an index in Catalog.places, -2 and down a city in recentPlaces
    /// (-2 is the first one).
    @Published private(set) var placeIndex: Int = -1
    /// Cities found by search (#16), newest first, as in the Place menu.
    @Published private(set) var recentPlaces: [Place] = []
    @Published private(set) var placeName = ""
    @Published private(set) var placeNote: String?
    @Published private(set) var needsLocationPermission = false
    @Published private(set) var isPaused = false
    @Published private(set) var lockScreenOn = false
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?

    let settings: Settings
    let actions: SettingsWindowController.Actions
    let preview: SceneWebView
    let thumbnails: [String: SceneWebView]
    private var observer: NSObjectProtocol?
    private var thumbnailMinute = -1

    static let previewSize = NSSize(width: 672, height: 260)
    static let thumbnailSize = NSSize(width: 156, height: 80)

    init(settings: Settings, actions: SettingsWindowController.Actions) {
        self.settings = settings
        self.actions = actions
        previewSceneID = settings.sceneID
        desktopSceneID = settings.sceneID
        let place = settings.effectivePlace
        preview = SceneWebView(frame: NSRect(origin: .zero, size: Self.previewSize), mode: .preview,
                               sceneID: settings.sceneID, place: place, fps: 30, bundle: .main)
        // Small and slow: they only need to show what each scene looks like at the chosen time.
        var thumbnails: [String: SceneWebView] = [:]
        for scene in Catalog.scenes {
            thumbnails[scene.id] = SceneWebView(frame: NSRect(origin: .zero, size: Self.thumbnailSize), mode: .preview,
                                                sceneID: scene.id, place: place, fps: 2, bundle: .main)
        }
        self.thumbnails = thumbnails
        for view in [preview] + Array(thumbnails.values) { view.setAccessibilityElement(false) }

        // Until the preview reports its time, show the clock time at that place.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: place.timeZone) ?? Settings.timeZone
        let now = calendar.dateComponents([.hour, .minute], from: Date())
        minutes = Double((now.hour ?? 0) * 60 + (now.minute ?? 0))

        preview.onRendererChange = { renderer, reason in
            StatusLog.note(renderer == .flat ? "settings preview drawing the simple scene (\(reason))"
                                             : "settings preview drawing with WebGL")
        }
        preview.onTimeChange = { [weak self] report in self?.previewReported(report) }

        readSettings()
        observer = NotificationCenter.default.addObserver(forName: Settings.didChange, object: settings, queue: .main) { [weak self] _ in
            self?.readSettings()
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        preview.onTimeChange = nil
        for view in [preview] + Array(thumbnails.values) { view.setPaused(true) }
    }

    private var allPreviews: [SceneWebView] { [preview] + Array(thumbnails.values) }

    // MARK: Scenes

    func showInPreview(_ id: String) {
        previewSceneID = id
        preview.setScene(id)
    }

    func useScene() {
        actions.chooseScene(previewSceneID)
    }

    var previewSceneName: String { Catalog.scene(id: previewSceneID).displayName }
    var desktopSceneName: String { Catalog.scene(id: desktopSceneID).displayName }

    // MARK: Time

    /// The slider moved: every preview shows that time, and stays there until "Now".
    func scrub(to minutes: Double) {
        self.minutes = minutes
        isLive = false
        isPlaying = false
        for view in allPreviews { view.setTime(minutes) }
        thumbnailMinute = Int(minutes)
    }

    func goLive() {
        isLive = true
        isPlaying = false
        for view in allPreviews { view.setTime(nil) }
        thumbnailMinute = -1
    }

    func togglePlay() {
        if isPlaying {
            preview.playDay(false)
            isPlaying = false
            isLive = false
            for view in thumbnails.values { view.setTime(minutes) }
        } else {
            preview.playDay(true)
            isPlaying = true
            isLive = false
        }
    }

    private func previewReported(_ report: SceneWebView.TimeReport) {
        minutes = report.minutes
        hasTime = true
        sunrise = report.sunrise
        sunset = report.sunset
        // While the day plays, the small previews follow every 20 minutes of scene time.
        if report.isPlaying {
            let step = Int(report.minutes) / 20
            if step != thumbnailMinute / 20 || thumbnailMinute < 0 {
                thumbnailMinute = step * 20
                for view in thumbnails.values { view.setTime(Double(thumbnailMinute)) }
            }
        }
    }

    var timeLabel: String { Self.hhmm(minutes) }

    var modeLabel: String {
        if isPlaying { return L10n.text("Day sped up") }
        return isLive ? L10n.text("Live") : L10n.text("Preview")
    }

    static func hhmm(_ minutes: Double) -> String {
        let m = Int(minutes.rounded(.down)) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    // MARK: General

    private func readSettings() {
        desktopSceneID = settings.sceneID
        let current = settings.currentPlace
        needsLocationPermission = settings.locationNeedsPermission
        let manual = settings.manualPlace
        var recents = settings.recentPlaces
        if let manual, !Catalog.places.contains(manual), !recents.contains(where: { $0.isSameCity(as: manual) }) {
            recents.insert(manual, at: 0)
        }
        recentPlaces = recents
        if settings.usesAutomaticLocation {
            placeIndex = -1
        } else if let manual, let index = Catalog.places.firstIndex(of: manual) {
            placeIndex = index
        } else if let manual, let index = recents.firstIndex(where: { $0.isSameCity(as: manual) }) {
            placeIndex = -2 - index
        } else {
            placeIndex = -1
        }
        placeName = current.place.label
        if needsLocationPermission {
            placeNote = current.source == .chosen
                ? L10n.text("Location permission needed. Meanwhile using \(current.place.label), the city you chose.")
                : L10n.text("Location permission needed. Meanwhile using \(current.place.label), from your time zone.")
        } else if settings.usesAutomaticLocation, current.source == .location {
            placeNote = L10n.text("The light follows the sun in \(current.place.label).")
        } else if current.source == .timeZone {
            placeNote = L10n.text("Using \(current.place.label), from your time zone.")
        } else {
            placeNote = nil
        }
        isPaused = settings.isPaused
        lockScreenOn = settings.updatesLockScreen
        for view in allPreviews { view.setPlace(current.place) }
    }

    func choosePlace(index: Int) {
        if index < 0 {
            actions.chooseAutomaticPlace()
        } else if Catalog.places.indices.contains(index) {
            actions.useCity(Catalog.places[index])
        } else if recentPlaces.indices.contains(-2 - index) {
            actions.useCity(recentPlaces[-2 - index])
        }
        readSettings()
    }

    func setPaused(_ paused: Bool) { settings.isPaused = paused }

    func setLockScreen(_ on: Bool) {
        actions.setLockScreen(on)
        // The user may have cancelled the question.
        lockScreenOn = settings.updatesLockScreen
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

    // MARK: About

    var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return L10n.text("Version \(short) (build \(build))")
    }

    func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
}

// MARK: - Views

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        TabView(selection: $model.tab) {
            ScenesTab(model: model)
                .tabItem { Text(L10n.text("Scenes")) }
                .tag(SettingsModel.Tab.scenes)
            GeneralTab(model: model)
                .tabItem { Text(L10n.text("General")) }
                .tag(SettingsModel.Tab.general)
            AboutTab(model: model)
                .tabItem { Text(L10n.text("About")) }
                .tag(SettingsModel.Tab.about)
        }
        .padding(12)
        .frame(width: SettingsWindowController.size.width, height: SettingsWindowController.size.height)
    }
}

private struct ScenesTab: View {
    @ObservedObject var model: SettingsModel
    private let columns = Array(repeating: GridItem(.fixed(SettingsModel.thumbnailSize.width), spacing: 10), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SceneView(view: model.preview)
                .frame(width: SettingsModel.previewSize.width, height: SettingsModel.previewSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .bottomLeading) {
                    Text("\(model.previewSceneName) · \(model.timeLabel) · \(model.modeLabel)")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                        .padding(10)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("Preview: \(model.previewSceneName) at \(model.timeLabel)"))

            timeRow

            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(Catalog.scenes, id: \.id) { scene in
                    thumbnail(scene)
                }
            }

            HStack {
                Text(L10n.text("On the desktop: \(model.desktopSceneName)"))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Use This Scene")) { model.useScene() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.previewSceneID == model.desktopSceneID)
            }
        }
        .padding(12)
    }

    private var timeRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Slider(value: Binding(get: { model.minutes }, set: { model.scrub(to: $0) }), in: 0...1439)
                    .accessibilityLabel(L10n.text("Preview time"))
                    .accessibilityValue(model.timeLabel)
                Button(L10n.text("Now")) { model.goLive() }
                    .disabled(model.isLive)
                Button(model.isPlaying ? L10n.text("Stop") : L10n.text("Play the Day")) { model.togglePlay() }
            }
            HStack(spacing: 14) {
                if let rise = model.sunrise { Text(L10n.text("Sunrise \(SettingsModel.hhmm(rise))")) }
                if let set = model.sunset { Text(L10n.text("Sunset \(SettingsModel.hhmm(set))")) }
                if model.hasTime && model.sunrise == nil && model.sunset == nil {
                    Text(L10n.text("Today the sun doesn’t rise or set in \(model.placeName)"))
                }
                Spacer()
                Text(L10n.text("Moving the time doesn’t change your desktop."))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func thumbnail(_ scene: SceneInfo) -> some View {
        let selected = scene.id == model.previewSceneID
        return VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topTrailing) {
                if let view = model.thumbnails[scene.id] {
                    SceneView(view: view)
                        .frame(width: SettingsModel.thumbnailSize.width, height: SettingsModel.thumbnailSize.height)
                }
                if scene.id == model.desktopSceneID {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.white, Color.accentColor)
                        .padding(5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1))
            Text(scene.displayName)
                .font(.callout)
        }
        // The scene views ignore clicks, so the whole tile takes them.
        .contentShape(Rectangle())
        .onTapGesture { model.showInPreview(scene.id) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scene.id == model.desktopSceneID ? L10n.text("\(scene.displayName), on the desktop") : scene.displayName)
        .accessibilityAddTraits(selected ? AccessibilityTraits([.isButton, .isSelected]) : AccessibilityTraits.isButton)
        .accessibilityAction { model.showInPreview(scene.id) }
    }
}

private struct GeneralTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Picker(L10n.text("Place:"), selection: Binding(get: { model.placeIndex }, set: { model.choosePlace(index: $0) })) {
                    Text(L10n.text("Automatic")).tag(-1)
                    if !model.recentPlaces.isEmpty {
                        Divider()
                        ForEach(model.recentPlaces.indices, id: \.self) { Text(model.recentPlaces[$0].label).tag(-2 - $0) }
                    }
                    Divider()
                    ForEach(Catalog.places.indices, id: \.self) { Text(Catalog.places[$0].displayName).tag($0) }
                }
                Button(L10n.text("Search City…")) { model.actions.searchCity() }
                if let note = model.placeNote {
                    Text(note).font(.callout).foregroundStyle(.secondary)
                }
                if model.needsLocationPermission {
                    Button(L10n.text("Allow Location in System Settings…")) { model.actions.openLocationSettings() }
                }
            }
            Section {
                Toggle(L10n.text("Pause Animation"), isOn: Binding(get: { model.isPaused }, set: { model.setPaused($0) }))
                Toggle(L10n.text("Use on Lock Screen"), isOn: Binding(get: { model.lockScreenOn }, set: { model.setLockScreen($0) }))
                Text(L10n.text("Sets a still picture of the scene as your desktop picture, which macOS shows when you lock the Mac. Your picture comes back when you turn it off or quit Screensun."))
                    .font(.caption).foregroundStyle(.secondary)
                Toggle(L10n.text("Open Screensun at Login"), isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                if let error = model.loginError {
                    Text(L10n.text("Couldn’t change it: \(error)")).font(.callout).foregroundStyle(.red)
                }
            }
            Section {
                HStack {
                    Button(L10n.text("Install Screen Saver…")) { model.actions.installScreenSaver() }
                    Button(L10n.text("Welcome…")) { model.actions.showWelcome() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AboutTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Screensun").font(.title.weight(.semibold))
            Text(model.version)
                .textSelection(.enabled)
                .foregroundStyle(.secondary)
            Text(L10n.text("Real sunlight on your desktop."))
            HStack {
                Button(L10n.text("Release Notes")) { model.open("https://github.com/gadots/Screensun/releases") }
                Button(L10n.text("Send Feedback…")) { model.actions.sendFeedback() }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Puts one of the model's scene views in the SwiftUI layout.
private struct SceneView: NSViewRepresentable {
    let view: SceneWebView
    func makeNSView(context: Context) -> SceneWebView { view }
    func updateNSView(_ nsView: SceneWebView, context: Context) {}
}
