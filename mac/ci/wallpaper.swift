// Prints the desktop picture of every display, one line each: "<display id> <path>".
// CI compares these lines before launch, after launch and after quitting.
// Usage: swift wallpaper.swift
import AppKit

for screen in NSScreen.screens {
    let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    let path = NSWorkspace.shared.desktopImageURL(for: screen)?.path ?? "(none)"
    print("\(id) \(path)")
}
