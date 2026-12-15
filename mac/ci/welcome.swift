// Counts Screensun's welcome windows: normal level, 600 wide, 460 tall plus the title bar
// (see WelcomeWindowController.size).
// Prints the count. Usage: swift welcome.swift
import AppKit
import CoreGraphics

let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let count = info.filter { w in
    guard (w[kCGWindowOwnerName as String] as? String) == "Screensun",
          (w[kCGWindowLayer as String] as? Int) == 0,
          let d = w[kCGWindowBounds as String] as? NSDictionary,
          let r = CGRect(dictionaryRepresentation: d) else { return false }
    return Int(r.width) == 600 && (460...520).contains(Int(r.height))
}.count
print(count)
