// Lists windows that macOS itself put on screen, such as a question about the app's data after an update
// or a permission prompt (#9). Prints one line per window, nothing if there is none.
// Usage: swift dialogs.swift
import AppKit
import CoreGraphics

// Always on screen on a runner, and never a question for the user.
let quiet: Set<String> = ["Screensun", "Window Server", "Dock", "SystemUIServer", "Control Center", "Spotlight",
                          "Notification Center", "Wallpaper", "WindowManager", "TextInputMenuAgent", "loginwindow",
                          "Finder", "Menubar", "Siri", "AirPlayUIAgent", "Shortcuts Events", "Accessibility"]
let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in info {
    let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
    guard !quiet.contains(owner),
          let d = w[kCGWindowBounds as String] as? NSDictionary,
          let r = CGRect(dictionaryRepresentation: d), r.width >= 150, r.height >= 80 else { continue }
    let name = w[kCGWindowName as String] as? String ?? ""
    print("\(owner)\(name.isEmpty ? "" : ": \(name)") (\(Int(r.width))x\(Int(r.height)))")
}
