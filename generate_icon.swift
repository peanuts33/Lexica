#!/usr/bin/env swift
import AppKit

let size = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .calibratedRGB,
    bytesPerRow: 0,
    bitsPerPixel: 32
) else { fatalError("Could not allocate bitmap") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Warm cream gradient background — Apple-style soft, slightly off-white
let bgTop = NSColor(srgbRed: 0.985, green: 0.965, blue: 0.925, alpha: 1)
let bgBot = NSColor(srgbRed: 0.945, green: 0.905, blue: 0.835, alpha: 1)
let gradient = NSGradient(starting: bgTop, ending: bgBot)!
gradient.draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -90)

// Hairline border for definition (very subtle)
let borderInset: CGFloat = 0
NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.04).setStroke()
let border = NSBezierPath(rect: NSRect(x: borderInset + 0.5, y: borderInset + 0.5,
                                       width: CGFloat(size) - borderInset * 2 - 1,
                                       height: CGFloat(size) - borderInset * 2 - 1))
border.lineWidth = 1
border.stroke()

// Centered serif "L" in brand gold
let goldColor = NSColor(srgbRed: 0.76, green: 0.58, blue: 0.27, alpha: 1)
let fontSize: CGFloat = 720

let font: NSFont = {
    let candidates = ["New York Large", "New York", "Times New Roman", "Times"]
    for name in candidates {
        if let f = NSFont(name: name, size: fontSize) { return f }
    }
    return NSFont.systemFont(ofSize: fontSize, weight: .semibold)
}()

let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center

let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: goldColor,
    .paragraphStyle: paragraph,
]
let str = NSAttributedString(string: "L", attributes: attrs)
let bbox = str.boundingRect(with: NSSize(width: CGFloat.greatestFiniteMagnitude,
                                         height: CGFloat.greatestFiniteMagnitude),
                            options: [.usesDeviceMetrics])
let x = (CGFloat(size) - bbox.width) / 2 - bbox.minX
let y = (CGFloat(size) - bbox.height) / 2 - bbox.minY - 30 // optical lift
str.draw(at: NSPoint(x: x, y: y))

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("PNG encode failed")
}

let outPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Lexica/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

let url = URL(fileURLWithPath: outPath)
try pngData.write(to: url)
print("Wrote \(url.path) (\(pngData.count) bytes)")
