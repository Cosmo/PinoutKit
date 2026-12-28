import Foundation
import PinoutKit

public enum EPaperError: Error, CustomStringConvertible {
    case notConnected, stuck
    public var description: String {
        switch self {
        case .notConnected: "The display does not answer. Check its power and the BUSY wire."
        case .stuck: "The display does not finish. It may be a newer version, which needs another startup."
        }
    }
}

/// The first version of Waveshare's 2.9 inch black and white e-Paper module (IL3820).
///
///     let display = try EPaper()
///     try display.show(Page { _ in NSString("Hello").draw(at: .zero) })
public final class EPaper {
    public enum Refresh: Sendable, Equatable {
        /// Flashes black and white and leaves nothing of the old page.
        case full
        /// Changes only the dots that differ, as the maker recommends.
        case quick
        /// The same with fewer pushes of 20 ms each, 1 to 16. Fewer are faster and paler.
        /// End with a full refresh. The display is made for about a million pictures.
        case fast(pushes: Int)
    }

    private let spi: SPI
    private let reset, command: Output
    private let busy: Input
    private var loaded: Refresh?
    private var isAwake = false

    /// GPIO numbers of the three extra wires. The data wires belong to SPI0 and CE0.
    public init(reset: Int = 17, dataCommand: Int = 25, busy: Int = 24) throws {
        // The pull tells a missing wire from a display that is ready, which holds BUSY low.
        self.busy = try Input(busy, pull: .up)
        self.reset = try Output(reset, on: true)
        command = try Output(dataCommand)
        spi = try SPI(speed: 4_000_000)
        try start()
    }

    private func start() throws {
        usleep(10_000)
        try reset.off()
        usleep(5_000)
        try reset.on()
        usleep(10_000)
        guard try busy.wait(for: false, timeout: .seconds(1)) else { throw EPaperError.notConnected }
        let last = Page.width - 1, low = UInt8(last & 255), high = UInt8(last >> 8)
        try send(0x01, [low, high, 0])       // rows
        try send(0x0C, [0xD7, 0xD6, 0x9D])   // soft start of the voltage pump
        try send(0x2C, [0xA8])               // common voltage
        try send(0x3A, [0x1A])               // 26 idle rows and
        try send(0x3B, [0x08])               // 62 us per row make 50 passes per second
        try send(0x11, [0x03])               // count up
        try send(0x44, [0, UInt8(Page.height / 8 - 1)])
        try send(0x45, [0, 0, low, high])
        isAwake = true
    }

    private func send(_ code: UInt8, _ data: [UInt8] = []) throws {
        try command.off()
        try spi.write([code])
        guard !data.isEmpty else { return }
        try command.on()
        try spi.write(data)
    }

    /// The first page is always a full refresh, because the display no longer knows what it shows.
    public func show(_ page: Page, _ refresh: Refresh = .full) throws {
        if !isAwake { try start() }
        let refresh = loaded == nil ? .full : refresh
        if loaded != refresh {
            try send(0x32, Waveform.table(refresh))
            loaded = refresh
        }
        try send(0x4E, [0])
        try send(0x4F, [0, 0])
        try send(0x24, page.bytes)
        try send(0x22, [0xC4])               // power on, then draw
        try send(0x20)
        for _ in 0..<20 where try !busy.isHigh() { usleep(500) }
        guard try busy.wait(for: false, timeout: .seconds(8)) else { throw EPaperError.stuck }
    }

    /// Turns the display's voltages off. The picture stays. Call this at the end. `show` wakes it again.
    public func sleep() throws {
        try send(0x22, [0x03])
        try send(0x20)
        guard try busy.wait(for: false, timeout: .seconds(2)) else { throw EPaperError.stuck }
        try send(0x10, [0x01])
        loaded = nil
        isAwake = false
    }
}

/// What the display does to a dot, in up to 20 phases. Each phase has two bits for each kind of change
/// (black to black, black to white, white to black, white to white) and lasts 0 to 15 passes over all rows.
enum Waveform {
    static let swap: UInt8 = 0x18 // push the dots that change, leave the others alone

    static func table(_ refresh: EPaper.Refresh) -> [UInt8] {
        switch refresh {
        case .full: // from Waveshare's epd2in9.py
            [0x50, 0xAA, 0x55, 0xAA, 0x11] + [UInt8](repeating: 0, count: 15) + [0xFF, 0xFF, 0x1F] + [UInt8](repeating: 0, count: 7)
        case .quick: // from Waveshare's epd2in9.py, 16 pushes each way within 19 passes
            [0x10, 0x18, 0x18, 0x08, 0x18, 0x18, 0x08] + [UInt8](repeating: 0, count: 13) + [0x13, 0x14, 0x44, 0x12] + [UInt8](repeating: 0, count: 6)
        case .fast(let pushes):
            fast(min(max(pushes, 1), 16))
        }
    }

    /// Both directions get the same pushes at the same time, which keeps the charge in the ink balanced.
    /// One pass without a push ends it.
    private static func fast(_ pushes: Int) -> [UInt8] {
        let first = UInt8((pushes + 1) / 2), second = UInt8(pushes / 2)
        return [swap, swap] + [UInt8](repeating: 0, count: 18) + [second << 4 | first, 0x01] + [UInt8](repeating: 0, count: 8)
    }
}
