import Foundation
import PinoutKit

enum CardReaderError: Error, CustomStringConvertible {
    case noAnswer
    var description: String { "The card reader does not answer. Check its wires, and that it has 3.3 V." }
}

/// An RC522, which reads contactless cards and key fobs (ISO 14443 A, such as MIFARE), on SPI.
///
///     let reader = try CardReader()
///     if let card = try reader.card() { print(card) }
final class CardReader {
    private enum Register: UInt8 {
        case command = 0x01, interrupts = 0x04, error = 0x06, data = 0x09, dataCount = 0x0A, framing = 0x0D
        case mode = 0x11, antenna = 0x14, modulation = 0x15
        case timerMode = 0x2A, timerDivider = 0x2B, timerHigh = 0x2C, timerLow = 0x2D, version = 0x37
    }

    private let transfer: ([UInt8]) throws -> [UInt8]
    private let reset: Output?

    /// Connect the reader's SDA pin to the chip select and RST to the reset GPIO.
    convenience init(_ chip: SPI.Chip = .ce0, reset: Int = 25) throws {
        let output = try Output(reset)
        usleep(1000)
        try output.on()
        usleep(50_000)
        let spi = try SPI(chip, speed: 1_000_000)
        try self.init(reset: output) { try spi.transfer($0) }
    }

    init(reset: Output? = nil, transfer: @escaping ([UInt8]) throws -> [UInt8]) throws {
        self.reset = reset
        self.transfer = transfer
        // Without a chip the wire stays at one level.
        guard ![0x00, 0xFF].contains(try read(.version)) else { throw CardReaderError.noAnswer }
        try write(.timerMode, 0x80)    // wait for an answer after each message,
        try write(.timerDivider, 0xA9) // counting in steps of 25 µs,
        try write(.timerHigh, 0x03)    // for 25 ms
        try write(.timerLow, 0xE8)
        try write(.modulation, 0x40)
        try write(.mode, 0x3D)
    }

    /// The number of the card in front of the reader, or nil without a card or with several.
    /// Cards with a long number return the first part of it. Phones make up a new number each time.
    func card() throws -> [UInt8]? {
        // Without the field a card forgets that it has already answered.
        try write(.antenna, 0x80)
        usleep(5000)
        try write(.antenna, 0x83)
        usleep(5000)
        guard try ask([0x26], bits: 7)?.count == 2, // any card there?
              let answer = try ask([0x93, 0x20]), answer.count == 5, answer.reduce(0, ^) == 0 else { return nil }
        return Array(answer.prefix(4))
    }

    /// Sends a message to the card and returns its answer. `bits` is the length of the last byte, 0 for all 8.
    private func ask(_ message: [UInt8], bits: UInt8 = 0) throws -> [UInt8]? {
        try write(.command, 0x00)
        try write(.interrupts, 0x7F)
        try write(.dataCount, 0x80) // empty the buffer
        for byte in message { try write(.data, byte) }
        try write(.command, 0x0C)
        try write(.framing, 0x80 | bits)
        let end = ContinuousClock.now + .milliseconds(60)
        var state: UInt8 = 0
        while state & 0x21 == 0, ContinuousClock.now < end { state = try read(.interrupts) }
        try write(.framing, 0)
        guard state & 0x20 != 0, try read(.error) & 0x1B == 0 else { return nil }
        return try (0..<min(try read(.dataCount), 64)).map { _ in try read(.data) }
    }

    private func write(_ register: Register, _ value: UInt8) throws { _ = try transfer([register.rawValue << 1, value]) }
    private func read(_ register: Register) throws -> UInt8 { try transfer([0x80 | register.rawValue << 1, 0])[1] }
}
