import AppKit
import ScreenSaver

/// The Screensun screen saver. It runs inside macOS's screen saver host, so it reads its own
/// settings (ScreenSaverDefaults) and its own bundle, not the app's.
@objc(ScreensunSaverView)
final class ScreensunSaverView: ScreenSaverView {
    private var sceneView: SceneWebView?
    private var bundle: Bundle { Bundle(for: ScreensunSaverView.self) }
    private lazy var defaults: ScreenSaverDefaults? = ScreenSaverDefaults(forModuleWithName: bundle.bundleIdentifier ?? "app.screensun.Saver")
    private var sheet: SaverOptionsSheet?
    private var stopObserver: NSObjectProtocol?

    /// Previews alive in this process (the thumbnail in System Settings). While one is showing, the host
    /// process must not quit when the full-screen saver ends (#13).
    private static var livePreviews = 0
    /// The pending quit of the host process, cancelled if the saver starts again before it runs (#13).
    private static var pendingExit: DispatchWorkItem?

    /// True inside macOS's own screen saver host, never in the tests' host or another app that loads the bundle.
    private static var inSystemHost: Bool {
        ProcessInfo.processInfo.processName.hasPrefix("legacyScreenSaver")
    }

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    deinit {
        if let stopObserver { DistributedNotificationCenter.default().removeObserver(stopObserver) }
        if isPreview { Self.livePreviews -= 1 }
        sceneView?.close()
    }

    private func setUp() {
        animationTimeInterval = 1   // the page animates itself; this timer only keeps the host awake
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        if isPreview { Self.livePreviews += 1 }
        buildScene()
        // Since macOS 14 the screen saver host does not always call stopAnimation(), keeps the view alive after
        // the saver closes and makes a new one the next time, so each old view kept its page and its WebGL
        // process (#13). When the system says the saver ends, close the page, and quit the host if nothing else
        // of ours is showing in it.
        stopObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screensaver.willstop"), object: nil, queue: .main
        ) { [weak self] _ in self?.saverWillStop() }
    }

    private func saverWillStop() {
        if isPreview {
            // The thumbnail in System Settings is still on screen after a full-screen preview ends.
            sceneView?.setPaused(true)
            return
        }
        tearDownScene()
        guard #available(macOS 14, *), Self.inSystemHost, Self.livePreviews == 0 else { return }
        // A fresh host for the next start is the only sure way to free what macOS keeps. Wait for the fade-out.
        Self.pendingExit?.cancel()
        let work = DispatchWorkItem {
            NSLog("Screensun: screen saver ended, closing the screen saver host")
            exit(0)
        }
        Self.pendingExit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            // Off screen: a full-screen saver drops its page; a preview only pauses, it may come back.
            if isPreview { sceneView?.setPaused(true) } else { tearDownScene() }
        } else if sceneView == nil {
            // Shown again after a stop (macOS 14 may reuse a view without calling startAnimation()).
            buildScene()
        }
    }

    private func buildScene() {
        tearDownScene()
        let options = SaverOptions(defaults: defaults)
        let view = SceneWebView(frame: bounds, mode: isPreview ? .preview : .saver,
                                sceneID: options.sceneID, place: options.place,
                                fps: isPreview ? 15 : 30, bundle: bundle)
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        sceneView = view
    }

    /// Removes the page, so its web process and its WebGL memory go away.
    private func tearDownScene() {
        sceneView?.close()
        sceneView = nil
    }

    override func startAnimation() {
        Self.pendingExit?.cancel()
        Self.pendingExit = nil
        super.startAnimation()
        if sceneView == nil { buildScene() }
        sceneView?.setPaused(false)
    }

    override func stopAnimation() {
        super.stopAnimation()
        sceneView?.setPaused(true)
    }

    override func animateOneFrame() {}

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let sheet = SaverOptionsSheet(defaults: defaults) { [weak self] in
            self?.buildScene()
        }
        self.sheet = sheet
        return sheet.window
    }
}

/// What the screen saver shows, stored with ScreenSaverDefaults.
struct SaverOptions {
    var sceneID: String
    /// Nil: pick the place from the Mac's time zone.
    var place: Place?

    init(defaults: ScreenSaverDefaults?) {
        sceneID = defaults?.string(forKey: "scene") ?? Catalog.defaultSceneID
        let index = defaults?.object(forKey: "placeIndex") as? Int ?? -1
        place = Catalog.places.indices.contains(index) ? Catalog.places[index] : nil
    }
}

/// The "Options…" sheet in System Settings › Screen Saver.
final class SaverOptionsSheet: NSObject {
    let window: NSWindow
    private let defaults: ScreenSaverDefaults?
    private let onSave: () -> Void
    private let scenePopup = NSPopUpButton()
    private let placePopup = NSPopUpButton()

    init(defaults: ScreenSaverDefaults?, onSave: @escaping () -> Void) {
        self.defaults = defaults
        self.onSave = onSave
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 170),
                          styleMask: [.titled], backing: .buffered, defer: false)
        super.init()
        build()
    }

    private func build() {
        let options = SaverOptions(defaults: defaults)

        for scene in Catalog.scenes { scenePopup.addItem(withTitle: scene.displayName) }
        scenePopup.selectItem(at: Catalog.scenes.firstIndex { $0.id == options.sceneID } ?? 0)

        placePopup.addItem(withTitle: L10n.text("From the time zone"))
        for place in Catalog.places { placePopup.addItem(withTitle: place.displayName) }
        let placeIndex = defaults?.object(forKey: "placeIndex") as? Int ?? -1
        placePopup.selectItem(at: Catalog.places.indices.contains(placeIndex) ? placeIndex + 1 : 0)

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: L10n.text("Scene:")), scenePopup],
            [NSTextField(labelWithString: L10n.text("Place:")), placePopup],
        ])
        grid.rowSpacing = 10
        grid.column(at: 0).xPlacement = .trailing

        let note = NSTextField(wrappingLabelWithString: L10n.text("The light follows the time of day at the chosen place."))
        note.textColor = .secondaryLabelColor
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let done = NSButton(title: L10n.text("Done"), target: self, action: #selector(save))
        done.keyEquivalent = "\r"
        let cancel = NSButton(title: L10n.text("Cancel"), target: self, action: #selector(close))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancel, done])
        buttons.spacing = 8

        let stack = NSStackView(views: [grid, note, buttons])
        stack.orientation = .vertical
        stack.alignment = .trailing
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window.contentView = content
    }

    @objc private func save() {
        defaults?.set(Catalog.scenes[max(0, scenePopup.indexOfSelectedItem)].id, forKey: "scene")
        defaults?.set(placePopup.indexOfSelectedItem - 1, forKey: "placeIndex")
        defaults?.synchronize()
        onSave()
        close()
    }

    @objc private func close() {
        window.sheetParent?.endSheet(window)
    }
}
