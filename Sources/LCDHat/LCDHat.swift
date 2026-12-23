import AppKit
import PinoutKit

/// Waveshare's 1.44 inch LCD HAT: a color screen with 128 x 128 dots, a joystick and three buttons.
///
///     let hat = try LCDHat()
///     try hat.show { NSColor.red.setFill(); $0.fill() }
///     if try hat.isPressed(.key1) { print("Hello") }
@MainActor
public final class LCDHat {
    /// The raw values are GPIO numbers.
    public enum Button: Int, CaseIterable, Sendable {
        case left = 5, up = 6, press = 13, key3 = 16, down = 19, key2 = 20, key1 = 21, right = 26
    }

    public nonisolated static let size = 128
    private let spi: SPI
    private let reset, command, light: Output
    private let buttons: [Button: Input]
    private let bitmap: NSBitmapImageRep
    private var shown: [UInt8] = []

    public init() throws {
        // A pressed button connects its pin to ground.
        buttons = try Dictionary(uniqueKeysWithValues: Button.allCases.map { ($0, try Input($0.rawValue, pull: .up)) })
        reset = try Output(27, on: true)
        command = try Output(25)
        light = try Output(24)
        spi = try SPI(speed: 15_000_000) // the ST7735S takes one bit per 66 ns
        bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Self.size, pixelsHigh: Self.size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: Self.size * 4, bitsPerPixel: 32)!
        try start()
    }

    private func start() throws {
        usleep(10_000)
        try reset.off()
        usleep(10_000)
        try reset.on()
        usleep(120_000)
        // Values for this panel from Waveshare's sample.
        for frameRate: UInt8 in [0xB1, 0xB2] { try send(frameRate, [0x01, 0x2C, 0x2D]) }
        try send(0xB3, [0x01, 0x2C, 0x2D, 0x01, 0x2C, 0x2D])
        try send(0xB4, [0x07])             // inversion
        try send(0xC0, [0xA2, 0x02, 0x84]) // voltages
        try send(0xC1, [0xC5])
        try send(0xC2, [0x0A, 0x00])
        try send(0xC3, [0x8A, 0x2A])
        try send(0xC4, [0x8A, 0xEE])
        try send(0xC5, [0x0E])
        try send(0xE0, [0x0F, 0x1A, 0x0F, 0x18, 0x2F, 0x28, 0x20, 0x22, 0x1F, 0x1B, 0x23, 0x37, 0x00, 0x07, 0x02, 0x10])
        try send(0xE1, [0x0F, 0x1B, 0x0F, 0x17, 0x33, 0x2C, 0x29, 0x2E, 0x30, 0x30, 0x39, 0x3F, 0x00, 0x07, 0x03, 0x10])
        try send(0x3A, [0x05])             // 16 bits per dot
        try send(0x36, [0x68])             // upright with the joystick on the left
        try send(0x11)                     // wake up
        usleep(120_000)
        try show { NSColor.black.setFill(); $0.fill() }
        try send(0x29)                     // picture on
        try light.on()
    }

    private func send(_ code: UInt8, _ data: [UInt8] = []) throws {
        try command.off()
        try spi.write([code])
        guard !data.isEmpty else { return }
        try command.on()
        try spi.write(data)
    }

    /// Draws with AppKit, 0, 0 is the lower left. Only the parts that changed go to the screen.
    public func show(_ draw: (NSRect) -> Void) throws {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw(NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        NSGraphicsContext.current?.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        let dots = Self.pack(UnsafeBufferPointer(start: bitmap.bitmapData, count: Self.size * Self.size * 4))
        for area in Self.changes(from: shown, to: dots) {
            // The glass starts one column and two rows into the controller's memory.
            try send(0x2A, [0, UInt8(area.columns.lowerBound + 1), 0, UInt8(area.columns.upperBound + 1)])
            try send(0x2B, [0, UInt8(area.rows.lowerBound + 2), 0, UInt8(area.rows.upperBound + 2)])
            try send(0x2C, area.rows.flatMap { row in
                dots[(row * Self.size + area.columns.lowerBound) * 2..<(row * Self.size + area.columns.upperBound + 1) * 2]
            })
        }
        shown = dots
    }

    public func isPressed(_ button: Button) throws -> Bool { try !buttons[button]!.isHigh() }
    public func pressed() throws -> Set<Button> { Set(try Button.allCases.filter(isPressed)) }

    /// Turns the picture and the light off.
    public func off() throws {
        try light.off()
        try send(0x28)
        try send(0x10)
    }

    /// Red, green and blue with 5, 6 and 5 bits, high byte first.
    nonisolated static func pack(_ color: UnsafeBufferPointer<UInt8>) -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: color.count / 2) { dots, count in
            for dot in 0..<color.count / 4 {
                let red = color[dot * 4], green = color[dot * 4 + 1], blue = color[dot * 4 + 2]
                dots[dot * 2] = red & 0xF8 | green >> 5
                dots[dot * 2 + 1] = green << 3 & 0xE0 | blue >> 3
            }
            count = color.count / 2
        }
    }

    struct Area: Equatable { var rows, columns: ClosedRange<Int> }

    /// Looks at eight rows at a time and finds the columns that differ. Sending less makes animation faster.
    nonisolated static func changes(from old: [UInt8], to new: [UInt8]) -> [Area] {
        guard old.count == new.count else { return [Area(rows: 0...size - 1, columns: 0...size - 1)] }
        return stride(from: 0, to: size, by: 8).compactMap { top in
            var first = size, last = -1
            for row in top..<top + 8 {
                for column in 0..<size {
                    let dot = (row * size + column) * 2
                    if old[dot] != new[dot] || old[dot + 1] != new[dot + 1] {
                        first = min(first, column)
                        last = max(last, column)
                    }
                }
            }
            return last < 0 ? nil : Area(rows: top...top + 7, columns: first...last)
        }
    }
}
