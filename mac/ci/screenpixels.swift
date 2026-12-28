// Prints the main display's size in pixels (points × backing scale), like "3024x1964",
// so CI can check the lock screen picture has the display's own resolution (#18).
// Usage: swift screenpixels.swift
import AppKit

guard let screen = NSScreen.main ?? NSScreen.screens.first else { print("no display"); exit(1) }
let scale = screen.backingScaleFactor
print("\(Int((screen.frame.width * scale).rounded()))x\(Int((screen.frame.height * scale).rounded()))")
