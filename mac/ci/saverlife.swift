// The screen saver's life on macOS 14 and later (#13), checked with the bundle loaded the way the system host
// loads it. Since Sonoma the host keeps each saver view after the saver ends and makes a new one the next time,
// so the saver must drop its page when it's told the saver will stop.
//
// Build: swiftc -O -o saverlife saverlife.swift -framework ScreenSaver -framework WebKit
// Usage:
//   ./saverlife <Screensun.saver> cycles <N>
//       Starts the saver N times. Each time: a new view in a full-screen window, startAnimation, then the
//       system's "will stop" notification while the view is still on screen, and nothing else (no
//       stopAnimation, the view is kept, like the macOS 14 host does). Fails if a view still holds its page
//       after "will stop", or if the web processes or memory grow with the number of starts.
//   ./saverlife <Screensun.saver> quits [with-preview]
//       Run as a binary whose name starts with "legacyScreenSaver" (the system host's name): after "will stop"
//       the saver must quit the process (exit 0) within a few seconds. With "with-preview", a preview view is
//       alive too (the thumbnail in System Settings), and the process must keep running.
import AppKit
import ScreenSaver
import WebKit

let args = CommandLine.arguments
guard args.count > 2 else { print("usage: saverlife <saver> cycles <N> | quits [with-preview]"); exit(2) }

guard let bundle = Bundle(path: args[1]) else { print("FAIL: no bundle at \(args[1])"); exit(1) }
do { try bundle.loadAndReturnError() } catch { print("FAIL: bundle did not load: \(error)"); exit(1) }
guard let cls = bundle.principalClass as? ScreenSaverView.Type else { print("FAIL: no ScreenSaverView"); exit(1) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1024, height: 768)

func wait(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

func postWillStop() {
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("com.apple.screensaver.willstop"), object: nil, userInfo: nil, deliverImmediately: true)
}

/// This process's memory, as Activity Monitor shows it.
func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

/// The WebKit web processes running now, and their memory (resident, MB).
func webProcesses() -> (count: Int, mb: Double) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/ps")
    task.arguments = ["-axo", "rss=,comm="]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    var count = 0, kb = 0.0
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") where line.contains("WebKit.WebContent") {
        count += 1
        kb += Double(line.split(separator: " ").first ?? "0") ?? 0
    }
    return (count, kb / 1024)
}

final class WeakRef {
    weak var object: NSView?
    init(_ object: NSView?) { self.object = object }
}

/// The saver's page is a WKWebView inside its view.
func hasPage(_ view: NSView) -> Bool { view.subviews.contains { $0 is WKWebView } }

func makeWindow(_ view: NSView, frame: NSRect) -> NSWindow {
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.level = .screenSaver
    window.contentView = view
    window.makeKeyAndOrderFront(nil)
    return window
}

switch args[2] {
case "cycles":
    let n = args.count > 3 ? Int(args[3]) ?? 50 : 50
    var kept: [ScreenSaverView] = []   // the macOS 14 host keeps every old view
    let before = webProcesses()
    var after5: (count: Int, mb: Double, own: Double) = (0, 0, 0)
    var problems: [String] = []
    var pages: [WeakRef] = []   // each start's page, to see that it's freed and not only hidden
    for i in 1...n {
        // The system host runs an app event loop, which empties the autorelease pool after each event;
        // this tool's own loop doesn't, so do it here or nothing autoreleased is ever freed.
        autoreleasepool {
            guard let view = cls.init(frame: NSRect(origin: .zero, size: screen.size), isPreview: false) else {
                print("FAIL: init(frame:isPreview:) returned nil at start \(i)"); exit(1)
            }
            let window = makeWindow(view, frame: screen)
            view.startAnimation()
            wait(i == 1 ? 6 : 1.2)   // let the page load and draw (the first start loads WebKit)
            if i == 1 && !hasPage(view) { problems.append("no page while the saver runs") }
            pages.append(WeakRef(view.subviews.first { $0 is WKWebView }))
            postWillStop()
            wait(0.6)
            if hasPage(view) { problems.append("start \(i): the page is still there after \"will stop\"") }
            window.orderOut(nil)
            window.contentView = nil
            window.close()
            kept.append(view)
        }
        if i == 5 { wait(2); let w = webProcesses(); after5 = (w.count, w.mb, footprintMB()) }
    }
    wait(3)
    let end = webProcesses(), own = footprintMB()
    let alive = pages.filter { $0.object != nil }.count
    print("pages still in memory after \"will stop\": \(alive) of \(pages.count)")
    if alive > 1 { problems.append("\(alive) pages were hidden but not freed") }
    print("web processes: \(before.count) before, \(after5.count) after 5 starts, \(end.count) after \(n)")
    print(String(format: "web process memory: %.0f MB after 5 starts, %.0f MB after %d", after5.mb, end.mb, n))
    print(String(format: "host memory: %.0f MB after 5 starts, %.0f MB after %d", after5.own, own, n))
    if end.count > max(after5.count, before.count) + 2 {
        problems.append("web processes grew from \(after5.count) to \(end.count)")
    }
    if end.mb - after5.mb > 150 { problems.append(String(format: "web process memory grew by %.0f MB", end.mb - after5.mb)) }
    if own - after5.own > 100 { problems.append(String(format: "host memory grew by %.0f MB", own - after5.own)) }
    if problems.isEmpty { print("OK: \(n) starts, \(kept.count) old views kept, none holds a page"); exit(0) }
    print("FAIL: " + problems.prefix(5).joined(separator: "; ")); exit(1)

case "quits":
    let withPreview = args.count > 3 && args[3] == "with-preview"
    var previewWindow: NSWindow?
    var preview: ScreenSaverView?
    if withPreview {
        preview = cls.init(frame: NSRect(x: 0, y: 0, width: 320, height: 200), isPreview: true)
        if let preview { previewWindow = makeWindow(preview, frame: NSRect(x: 40, y: 40, width: 320, height: 200)) }
    }
    guard let view = cls.init(frame: NSRect(origin: .zero, size: screen.size), isPreview: false) else {
        print("FAIL: init returned nil"); exit(1)
    }
    let window = makeWindow(view, frame: screen)
    view.startAnimation()
    wait(5)
    print("process \(ProcessInfo.processInfo.processName): sending \"will stop\"")
    postWillStop()
    wait(6)   // the saver quits 2 s after "will stop"; this line runs only if it didn't
    _ = window; _ = previewWindow
    if withPreview {
        let showing = preview.map(hasPage) ?? false
        print(showing ? "OK: still running with a preview open, and the preview keeps its page"
                      : "FAIL: the preview lost its page")
        exit(showing ? 0 : 1)
    }
    print("FAIL: still running 6 s after \"will stop\""); exit(1)

default:
    print("unknown mode \(args[2])"); exit(2)
}
