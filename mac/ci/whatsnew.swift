// Counts Screensun's What’s new windows: normal level, 480 wide, 360 tall plus the title bar
// (see WhatsNewController.size).
// Prints the count. Usage: swift whatsnew.swift
import AppKit
import CoreGraphics

let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let count = info.filter { w in
    guard (w[kCGWindowOwnerName as String] as? String) == "Screensun",
          (w[kCGWindowLayer as String] as? Int) == 0,
          let d = w[kCGWindowBounds as String] as? NSDictionary,
          let r = CGRect(dictionaryRepresentation: d) else { return false }
    return Int(r.width) == 480 && (360...420).contains(Int(r.height))
}.count
print(count)
