import AppKit

/// A black and white picture for the 2.9 inch display, 296 x 128 dots, upper left is 0, 0.
public struct Page: Sendable, Equatable {
    public static let width = 296, height = 128
    /// The display counts from its short side, so its rows are our columns. A set bit is white.
    var bytes = [UInt8](repeating: 0xFF, count: width * height / 8)

    public init() {}

    /// Draws with AppKit, for example text or an image. Everything darker than middle gray turns black.
    @MainActor
    public init(draw: (NSRect) -> Void) {
        let area = NSRect(x: 0, y: 0, width: Self.width, height: Self.height)
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Self.width, pixelsHigh: Self.height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: Self.width * 4, bitsPerPixel: 32)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        area.fill()
        draw(area)
        NSGraphicsContext.current?.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let color = bitmap.bitmapData!
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let dot = color + (y * Self.width + x) * 4
                if Int(dot[0]) * 3 + Int(dot[1]) * 6 + Int(dot[2]) < 1280 { self[x, y] = true }
            }
        }
    }

    /// Whether a dot is black. Dots outside of the picture are white and stay so.
    public subscript(x: Int, y: Int) -> Bool {
        get {
            guard 0..<Self.width ~= x, 0..<Self.height ~= y else { return false }
            return bytes[(Self.width - 1 - x) * (Self.height / 8) + y / 8] & (0x80 >> (y % 8)) == 0
        }
        set {
            guard 0..<Self.width ~= x, 0..<Self.height ~= y else { return }
            let place = (Self.width - 1 - x) * (Self.height / 8) + y / 8, bit = UInt8(0x80 >> (y % 8))
            if newValue { bytes[place] &= ~bit } else { bytes[place] |= bit }
        }
    }
}
