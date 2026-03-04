// Simple icon generator for a black background with a gold "K"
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
        let bgPath = NSBezierPath(roundedRect: rect, xRadius: CGFloat(size) * 0.22, yRadius: CGFloat(size) * 0.22)
        NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.06, alpha: 1.0).setFill()
        bgPath.fill()

        let kString = "K" as NSString
        let font = NSFont.systemFont(ofSize: CGFloat(size) * 0.62, weight: .bold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedRed: 0.90, green: 0.73, blue: 0.30, alpha: 1.0),
            .paragraphStyle: paragraph,
            .kern: CGFloat(size) * 0.01
        ]

        let textSize = kString.size(withAttributes: attrs)
        let textRect = NSRect(
            x: (rect.width - textSize.width) / 2,
            y: (rect.height - textSize.height) / 2 - CGFloat(size) * 0.03,
            width: textSize.width,
            height: textSize.height
        )
        kString.draw(in: textRect, withAttributes: attrs)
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
