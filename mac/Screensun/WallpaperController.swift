import AppKit
import WebKit

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// A borderless window that sits at desktop level, under the Finder's icons, on every Space.
final class WallpaperWindow {
    let window: NSWindow
    let sceneView: SceneWebView

    init(screen: NSScreen, settings: Settings, fps: Int) {
        sceneView = SceneWebView(frame: NSRect(origin: .zero, size: screen.frame.size), mode: .wallpaper,
                                 sceneID: settings.sceneID, place: settings.effectivePlace, fps: fps, bundle: .main)
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        sceneView.autoresizingMask = [.width, .height]
        window.contentView = sceneView
        window.setFrame(screen.frame, display: false)
    }
}

/// Keeps one wallpaper window per display and passes settings and power state to them.
final class WallpaperController {
    private let settings: Settings
    private var windows: [CGDirectDisplayID: WallpaperWindow] = [:]
    private var rendering = true
    private var fps = 30
    private let visibility = DesktopVisibilityMonitor()

    /// True when some display shows the simple scene because WebGL is missing (#29).
    var drawsSimpleScene: Bool { windows.values.contains { $0.sceneView.renderer == .flat } }

    /// Frames per second while only the menu bar and Dock strips might show the scene.
    static let mostlyHiddenFPS = 4

    init(settings: Settings) {
        self.settings = settings
    }

    func start() {
        rebuild()
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuild()
        }
        visibility.onChange = { [weak self] _ in self?.updateAll() }
        visibility.start()
    }

    /// Create, move or remove windows to match the connected displays.
    private func rebuild() {
        var seen = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens {
            let id = screen.displayID
            seen.insert(id)
            if let window = windows[id] {
                window.window.setFrame(screen.frame, display: true)
            } else {
                let window = WallpaperWindow(screen: screen, settings: settings, fps: fps)
                window.sceneView.onRendererChange = { renderer, reason in
                    StatusLog.note(renderer == .flat
                        ? "display \(id) drawing the simple scene (\(reason))"
                        : "display \(id) drawing with WebGL")
                }
                windows[id] = window
                window.window.orderFront(nil)
                updateRendering(of: window, on: id)
            }
        }
        for (id, window) in windows where !seen.contains(id) {
            window.window.close()
            windows[id] = nil
        }
    }

    func applySettings() {
        let place = settings.effectivePlace
        for (id, window) in windows {
            window.sceneView.setScene(settings.sceneID)
            window.sceneView.setPlace(place)
            updateRendering(of: window, on: id)
        }
    }

    /// - Parameters:
    ///   - rendering: false stops drawing entirely (displays asleep, paused by the user).
    ///   - fps: frames per second while drawing.
    func setRendering(_ rendering: Bool, fps: Int) {
        self.rendering = rendering
        self.fps = fps
        updateAll()
    }

    private func updateAll() {
        for (id, window) in windows { updateRendering(of: window, on: id) }
    }

    // Whether the desktop can be seen comes from the other apps' windows (DesktopVisibilityMonitor),
    // never from the wallpaper window itself: a desktop-level window can report itself as never
    // visible, which would freeze the scene.
    private func updateRendering(of window: WallpaperWindow, on display: CGDirectDisplayID) {
        let seen = visibility.visibility[display] ?? .visible
        window.sceneView.setFPS(seen == .mostlyHidden ? min(fps, Self.mostlyHiddenFPS) : fps)
        window.sceneView.setPaused(!rendering || settings.isPaused || seen == .hidden)
    }

    /// A still of the scene on each display (JPEG data), for the lock screen.
    func snapshots(_ completion: @escaping ([(NSScreen, Data)]) -> Void) {
        var results: [(NSScreen, Data)] = []
        let group = DispatchGroup()
        for screen in NSScreen.screens {
            guard let window = windows[screen.displayID] else { continue }
            group.enter()
            window.sceneView.captureJPEG(width: screen.frame.width, scale: screen.backingScaleFactor) { data in
                if let data { results.append((screen, data)) }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(results) }
    }
}
