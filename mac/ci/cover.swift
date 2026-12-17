// Covers the main display with an ordinary window for a while, the way a full-screen app
// ("full") or a maximized window ("usable": all but the menu bar and Dock) would.
// Usage: swift cover.swift full|usable SECONDS
import AppKit

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "full"
let seconds = args.count > 2 ? Double(args[2]) ?? 15 : 15

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard let screen = NSScreen.main ?? NSScreen.screens.first else { print("no display"); exit(1) }
let frame = mode == "usable" ? screen.visibleFrame : screen.frame
let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
window.level = .normal
window.isOpaque = true
window.backgroundColor = .darkGray
window.setFrame(frame, display: true)
window.orderFrontRegardless()
// Say so once the window is really up (the run loop has drawn it), unbuffered, so the caller can time its checks.
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
    FileHandle.standardOutput.write("covering \(mode): \(Int(frame.width))x\(Int(frame.height)) for \(Int(seconds)) s\n".data(using: .utf8)!)
}
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { exit(0) }
app.run()
