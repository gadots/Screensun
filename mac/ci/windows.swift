// Checks that Screensun put a wallpaper window on every display: one window owned by the app,
// at desktop level, covering the display. Prints one line per display and exits 1 if any is missing.
// Usage: swift windows.swift
import AppKit
import CoreGraphics

let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
let info = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = info.filter { ($0[kCGWindowOwnerName as String] as? String) == "Screensun" }

func bounds(_ w: [String: Any]) -> CGRect {
    guard let d = w[kCGWindowBounds as String] as? NSDictionary,
          let r = CGRect(dictionaryRepresentation: d) else { return .null }
    return r
}

var displays = [CGDirectDisplayID](repeating: 0, count: 16)
var count: UInt32 = 0
CGGetActiveDisplayList(16, &displays, &count)

var missing = 0
for id in displays.prefix(Int(count)) {
    let frame = CGDisplayBounds(id)
    let match = mine.first { w in
        (w[kCGWindowLayer as String] as? Int) == desktopLevel && bounds(w).integral == frame.integral
    }
    if let match {
        let onScreen = (match[kCGWindowIsOnscreen as String] as? Bool) ?? false
        print("display \(id) \(Int(frame.width))x\(Int(frame.height)): wallpaper window OK (on screen: \(onScreen))")
    } else {
        missing += 1
        print("display \(id) \(Int(frame.width))x\(Int(frame.height)): NO wallpaper window")
    }
}
let layers = mine.map { "\($0[kCGWindowLayer as String] as? Int ?? 0)@\(Int(bounds($0).width))x\(Int(bounds($0).height))" }
print("Screensun windows (layer@size): \(layers.joined(separator: ", ")); desktop level is \(desktopLevel)")
exit(missing == 0 ? 0 : 1)
