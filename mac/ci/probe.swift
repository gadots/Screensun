// Prints the average colour of an image and of a 4×3 grid over it, so CI can tell
// whether the wallpaper or the lock screen picture actually shows the scene (not black).
// Usage: swift probe.swift <image>
import AppKit

guard CommandLine.arguments.count > 1,
      let image = NSImage(contentsOfFile: CommandLine.arguments[1]),
      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("unreadable image")
    exit(1)
}

let cols = 4, rows = 3
let w = cols * 8, h = rows * 8
var pixels = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.interpolationQuality = .medium
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

func mean(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> String {
    var sum = [0, 0, 0], n = 0
    for y in y0..<y1 { for x in x0..<x1 {
        let i = (y * w + x) * 4
        sum[0] += Int(pixels[i]); sum[1] += Int(pixels[i + 1]); sum[2] += Int(pixels[i + 2]); n += 1
    } }
    return "(\(sum[0] / n),\(sum[1] / n),\(sum[2] / n))"
}

var grid: [String] = []
for r in 0..<rows {
    var line: [String] = []
    for c in 0..<cols { line.append(mean(c * 8, r * 8, c * 8 + 8, r * 8 + 8)) }
    grid.append(line.joined(separator: " "))
}
print("\(cg.width)x\(cg.height) mean \(mean(0, 0, w, h)) | grid top→bottom: \(grid.joined(separator: " / "))")
