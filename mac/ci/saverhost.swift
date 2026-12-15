// Loads Screensun.saver the way macOS's screen saver host does (principal class, init(frame:isPreview:)),
// shows it in a full-screen window for a few seconds and saves a capture of that window.
// Exits 1 if the bundle does not load or the view cannot be created.
// Build: swiftc -o saverhost saverhost.swift -framework ScreenSaver
// Usage: ./saverhost <path to Screensun.saver> <output.png>
import AppKit
import ScreenSaver

let args = CommandLine.arguments
guard args.count > 2 else { print("usage: saverhost <saver> <out.png>"); exit(2) }

guard let bundle = Bundle(path: args[1]) else { print("FAIL: no bundle at \(args[1])"); exit(1) }
do { try bundle.loadAndReturnError() } catch { print("FAIL: bundle did not load: \(error)"); exit(1) }
guard let cls = bundle.principalClass as? ScreenSaverView.Type else {
    print("FAIL: principal class \(String(describing: bundle.principalClass)) is not a ScreenSaverView")
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1024, height: 768)
guard let view = cls.init(frame: NSRect(origin: .zero, size: frame.size), isPreview: false) else {
    print("FAIL: \(cls) returned nil from init(frame:isPreview:)")
    exit(1)
}
let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
window.level = .screenSaver
window.contentView = view
window.makeKeyAndOrderFront(nil)
view.startAnimation()
print("loaded \(cls) from \(bundle.bundleIdentifier ?? "?"), configure sheet: \(view.hasConfigureSheet)")

// Let the page load and draw, then capture just this window.
DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "-o", "-l", String(window.windowNumber), args[2]]
    try? task.run()
    task.waitUntilExit()
    view.stopAnimation()
    print(FileManager.default.fileExists(atPath: args[2]) ? "captured \(args[2])" : "WARN: no capture")
    exit(0)
}
app.run()
