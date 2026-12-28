import Foundation
import PinoutKit

/// An LCD1602, two lines with 16 letters, with a PCF8574 on its back that connects it to I²C.
/// If it lights up without letters, turn the small screw on the back.
final class TextDisplay {
    private let bus: I2C
    private var lines = ["", ""]

    init() throws {
        bus = try Self.find()
        usleep(50_000)
        // Three times "8 wires" and then "4 wires" works from every state it may be in.
        for half: UInt8 in [0x30, 0x30, 0x30, 0x20] {
            try bus.write(Self.pulses(half))
            usleep(5000)
        }
        try bus.write(Self.bytes([0x28, 0x0C, 0x06, 0x01], letters: false)) // two lines, on, left to right, empty
        usleep(2000)
    }

    /// There are two versions of the chip, with different addresses.
    private static func find() throws -> I2C {
        for address in [0x27, 0x3F] {
            let bus = try I2C(address)
            do { _ = try bus.read(1) } catch PinoutError.noAnswer { continue }
            return bus
        }
        throw PinoutError.noAnswer
    }

    /// Sends only the lines that changed.
    func show(_ text: [String]) throws {
        for (row, line) in text.prefix(2).enumerated() where line != lines[row] {
            try bus.write(Self.bytes([row == 0 ? 0x80 : 0xC0], letters: false) + Self.bytes(Self.letters(line), letters: true))
            lines[row] = line
        }
    }

    /// Exactly 16 letters. The display has its own code for °.
    static func letters(_ line: String) -> [UInt8] {
        let codes = line.prefix(16).map { $0 == "°" ? 0xDF : $0.asciiValue ?? 0x3F }
        return codes + [UInt8](repeating: 0x20, count: 16 - codes.count)
    }

    /// Four wires carry each byte in two halves. One more wire tells letters from commands.
    static func bytes(_ data: [UInt8], letters: Bool) -> [UInt8] {
        data.flatMap { pulses($0 & 0xF0 | (letters ? 1 : 0)) + pulses($0 << 4 | (letters ? 1 : 0)) }
    }

    /// Bit 2 going down makes the display take the half, bit 3 is the light.
    private static func pulses(_ half: UInt8) -> [UInt8] { [half | 0x08, half | 0x0C, half | 0x08] }
}
