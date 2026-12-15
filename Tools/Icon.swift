// Run from the project root with swift Tools/Icon.swift.
import AppKit
import Foundation

// Use the mark from the supplied 1024-point artboard at native macOS icon sizes.
let artwork = NSImage(contentsOfFile: "Assets/Glide.png")!
artwork.size = CGSize(width: 1024, height: 1024)
let mark = CGRect(x: 290, y: 290, width: 444, height: 444)
let directory = URL(fileURLWithPath: ".build/Glide.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let side = CGFloat(pixels)
    let rect = CGRect(x: 0, y: 0, width: side, height: side).insetBy(
      dx: side * 0.08, dy: side * 0.08)
    let radius = rect.width * 0.28
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
    artwork.draw(in: rect, from: mark, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 1 ? "" : "@2x"
    let path = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
    try rep.representation(using: .png, properties: [:])!.write(to: path)
  }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", directory.path, "-o", "Assets/Glide.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
