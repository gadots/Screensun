import AppKit

/// How much of a display's desktop can be seen past other apps' windows.
enum DesktopVisibility: String {
    /// Some of the desktop shows: draw normally.
    case visible
    /// Windows cover everything but the menu bar and Dock strips (a maximized window): draw slowly,
    /// since a translucent menu bar or Dock may still show a little of the scene.
    case mostlyHidden = "mostly hidden"
    /// A full-screen app, or windows covering the whole display: stop drawing.
    case hidden
}

/// Looks at the other apps' windows every couple of seconds, and right after the user switches
/// apps or Spaces, to tell which displays' desktops nobody can see (#11).
///
/// It reads only window positions from the window list, which needs no permission. The wallpaper
/// window's own visibility can't be used: a desktop-level window can report itself as never
/// visible, which once froze the scene.
final class DesktopVisibilityMonitor {
    var onChange: (([CGDirectDisplayID: DesktopVisibility]) -> Void)?
    private(set) var visibility: [CGDirectDisplayID: DesktopVisibility] = [:]

    private var timer: Timer?
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    func start() {
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let ws = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ]
        for name in names {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.sampleSoon() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.sampleSoon() }
        sample()
    }

    /// Switching apps and Spaces animates, so look a few times while windows settle. The scene comes
    /// back within a fraction of a second when the user leaves a full-screen app.
    private func sampleSoon() {
        for delay in [0.05, 0.4, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.sample() }
        }
    }

    func sample() {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }
        let windows: [CGRect] = list.compactMap { info in
            // Normal app windows only: the menu bar, the Dock and floating panels sit on higher layers.
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value != ownPID,
                  ((info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) > 0.9,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width >= 40, rect.height >= 40 else { return nil }
            return rect
        }

        // The window list uses top-left coordinates from the main display; NSScreen uses bottom-left.
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        var next: [CGDirectDisplayID: DesktopVisibility] = [:]
        for screen in NSScreen.screens {
            let id = screen.displayID
            let v = screen.visibleFrame
            let usable = CGRect(x: v.minX, y: mainHeight - v.maxY, width: v.width, height: v.height)
            next[id] = Self.classify(display: CGDisplayBounds(id), usable: usable, windows: windows)
        }

        guard next != visibility else { return }
        for (id, state) in next where visibility[id] != state {
            NSLog("Screensun: display %u desktop %@", id, state.rawValue)
        }
        visibility = next
        onChange?(next)
    }

    /// - Parameters:
    ///   - display: the whole display, in window-list coordinates.
    ///   - usable: the display without the menu bar and the Dock.
    static func classify(display: CGRect, usable: CGRect, windows: [CGRect]) -> DesktopVisibility {
        let nearby = windows.filter { $0.intersects(display) }
        if nearby.isEmpty { return .visible }
        // A few points may fall in the gaps that macOS leaves between tiled windows.
        if coverage(of: display, by: nearby) >= 0.99 { return .hidden }
        if coverage(of: usable, by: nearby) >= 0.95 { return .mostlyHidden }
        return .visible
    }

    /// The share of a grid of points in `area` that some window covers.
    static func coverage(of area: CGRect, by windows: [CGRect]) -> Double {
        guard area.width > 0, area.height > 0 else { return 0 }
        let columns = 48, rows = 30
        var covered = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let point = CGPoint(x: area.minX + (CGFloat(column) + 0.5) * area.width / CGFloat(columns),
                                    y: area.minY + (CGFloat(row) + 0.5) * area.height / CGFloat(rows))
                if windows.contains(where: { $0.contains(point) }) { covered += 1 }
            }
        }
        return Double(covered) / Double(columns * rows)
    }
}
