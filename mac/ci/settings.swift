// Counts Screensun's settings windows: normal level, 720 wide, 700 tall plus the title bar
// (see SettingsWindowController.size).
// Prints the count. Usage: swift settings.swift
import AppKit
import CoreGraphics

let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let count = info.filter { w in
    guard (w[kCGWindowOwnerName as String] as? String) == "Screensun",
          (w[kCGWindowLayer as String] as? Int) == 0,
          let d = w[kCGWindowBounds as String] as? NSDictionary,
          let r = CGRect(dictionaryRepresentation: d) else { return false }
    return Int(r.width) == 720 && (700...760).contains(Int(r.height))
}.count
print(count)
