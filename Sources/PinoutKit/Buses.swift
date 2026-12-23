import CPectin

/// A device on SPI0.
///
///     let chip = try SPI(speed: 1_000_000)
///     let answer = try chip.transfer([1, 0x80, 0])
public final class SPI {
    public enum Chip: UInt32, Sendable { case ce0, ce1 }
    private let connection: Connection
    private let chip: Chip, speed: UInt32, mode: UInt32

    public init(_ chip: Chip = .ce0, speed: Int, mode: Int = 0) throws {
        self.chip = chip
        self.speed = UInt32(clamping: speed)
        self.mode = UInt32(clamping: mode)
        connection = try .bus(RP1_SPI_SERVICE, "SPI")
    }

    /// Sends up to 256 bytes and returns what the device sent at the same time.
    @discardableResult
    public func transfer(_ data: some Collection<UInt8>) throws -> [UInt8] {
        guard data.count <= Int(RP1MaxBytes) else { throw PinoutError.tooLong }
        return try connection.call(RP1SPITransfer) {
            $0.fill(data)
            $0.target = chip.rawValue
            $0.mode = mode
            $0.hz = speed
            $0.readCount = $0.writeCount
        }.data
    }

    /// Sends any number of bytes. Chip select goes up for a moment after every 256 bytes, which displays accept.
    public func write(_ data: [UInt8]) throws {
        for start in stride(from: 0, to: data.count, by: Int(RP1MaxBytes)) {
            try transfer(data[start..<min(start + Int(RP1MaxBytes), data.count)])
        }
    }
}

/// A device on I²C1.
///
///     let sensor = try I2C(0x77)
///     let id = try sensor.read(1, from: 0xD0)
public final class I2C {
    private let connection: Connection
    private let address: UInt32

    public init(_ address: Int) throws {
        self.address = UInt32(clamping: address)
        connection = try .bus(RP1_I2C_SERVICE, "I²C")
    }

    public func write(_ data: [UInt8]) throws { try transfer(data, read: 0) }
    public func read(_ count: Int) throws -> [UInt8] { try transfer([], read: count) }
    /// Reads from a register without letting go of the bus in between.
    public func read(_ count: Int, from register: UInt8) throws -> [UInt8] { try transfer([register], read: count) }

    @discardableResult
    private func transfer(_ data: [UInt8], read count: Int) throws -> [UInt8] {
        guard data.count <= Int(RP1MaxBytes), (0...Int(RP1MaxBytes)).contains(count) else { throw PinoutError.tooLong }
        return try connection.call(RP1I2CTransfer) {
            $0.fill(data)
            $0.target = address
            $0.readCount = UInt32(count)
        }.data
    }
}
