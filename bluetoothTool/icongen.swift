// Simple icon generator for a green "O" on transparent background
// This file is kept in app target safely (no top-level executable expressions).
// If you need to regenerate icons, temporarily run this logic from a standalone script.

import AppKit

struct IconGen {
    static let sizes: [Int] = [16, 32, 64, 128, 256, 512, 1024]

    static func pngData(size: Int) -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size,
            pixelsHigh: size,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        bitmap.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            NSGraphicsContext.restoreGraphicsState()
            return nil
        }

        NSGraphicsContext.current = context
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        NSColor.clear.setFill()
        rect.fill()

        let ringInset = CGFloat(size) * 0.18
        let ringRect = rect.insetBy(dx: ringInset, dy: ringInset)
        let path = NSBezierPath(ovalIn: ringRect)
        path.lineWidth = CGFloat(size) * 0.12
        NSColor.systemGreen.setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()

        return bitmap.representation(using: .png, properties: [:])
    }

    static func run() {
        let outDir = URL(fileURLWithPath: "./bluetoothTool/Assets.xcassets/AppIcon.appiconset")

        for size in sizes {
            if let png = pngData(size: size) {
                let name = "icon-\(size).png"
                let url = outDir.appendingPathComponent(name)
                do {
                    try png.write(to: url)
                    print("wrote", name)
                } catch {
                    print("failed to write \(name): \(error)")
                }
            }
        }

        print("Done. If Xcode cache persists, clean build folder.")
    }
}
