import CPectin
import os

/// A device on SPI0.
///
///     let chip = try SPI(speed: 1_000_000)
///     let answer = try chip.transfer([1, 0x80, 0])
///
/// More devices work on GPIO 19 (MISO), 20 (MOSI) and 21 (SCLK). Any other free pin is chip select, one for each device.
/// They need nothing in `config.txt`.
///
///     let second = try SPI(chipSelect: 18, speed: 1_000_000)
public final class SPI {
    public enum Chip: UInt32, Sendable { case ce0, ce1 }
    private let connection: Connection, device: SPIDevice?
    private let target: UInt32, speed: UInt32, mode: UInt32

    public init(_ chip: Chip = .ce0, speed: Int, mode: Int = 0) throws {
        target = chip.rawValue
        self.speed = UInt32(clamping: speed)
        self.mode = UInt32(clamping: mode)
        device = nil
        connection = try .bus(RP1_SPI_SERVICE, "SPI")
    }

    /// `speed` goes from 10 kHz to 50 MHz. Devices on the same pins can use different speeds and modes.
    public init(chipSelect: Int, speed: Int, mode: Int = 0) throws {
        guard Header.positions.indices.contains(chipSelect) else { throw PinoutError.invalidPin(chipSelect) }
        guard !SPIPins.numbers.contains(chipSelect) else { throw PinoutError.inUse }
        guard (10_000...50_000_000).contains(speed) else { throw PinoutError.frequency }
        target = UInt32(chipSelect)
        self.speed = UInt32(speed)
        self.mode = UInt32(clamping: mode)
        let device = try SPIDevice(target)
        (self.device, connection) = (device, device.pins.connection)
    }

    /// Sends up to 256 bytes and returns what the device sent at the same time.
    @discardableResult
    public func transfer(_ data: some Collection<UInt8>) throws -> [UInt8] {
        guard data.count <= Int(RP1MaxBytes) else { throw PinoutError.tooLong }
        return try connection.call(device == nil ? RP1SPITransfer : RP1SPIPins) {
            $0.fill(data)
            $0.target = target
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

/// The pins that all devices on them share. The driver gives them back when the last device is gone.
private final class SPIPins: @unchecked Sendable { // never changes
    static let numbers = 19...21
    let connection: Connection
    private struct Weak { weak var pins: SPIPins? }
    private static let open = OSAllocatedUnfairLock(initialState: Weak())

    static func shared() throws -> SPIPins {
        try open.withLock {
            if let pins = $0.pins { return pins }
            let pins = try SPIPins()
            $0.pins = pins
            return pins
        }
    }

    private init() throws {
        connection = try Connection(RP1_GPIO_SERVICE)
        for pin in Self.numbers {
            try connection.call(RP1Claim) {
                $0.target = UInt32(pin)
                if pin == 19 { $0.bias = RP1PullUp.rawValue } else { $0.direction = RP1Output.rawValue }
            }
        }
    }
}

/// The chip select of one device.
private final class SPIDevice {
    let pins: SPIPins
    private let chipSelect: UInt32

    init(_ chipSelect: UInt32) throws {
        let pins = try SPIPins.shared()
        // Before the properties are set, a refusal skips deinit. That would release the pin of the device that has it.
        try pins.connection.call(RP1Claim) { ($0.target, $0.direction, $0.level) = (chipSelect, RP1Output.rawValue, 1) }
        (self.pins, self.chipSelect) = (pins, chipSelect)
    }
    deinit { _ = try? pins.connection.call(RP1Release) { $0.target = chipSelect } }
}

/// A device on I²C, usually on GPIO 2 and 3.
///
///     let sensor = try I2C(0x77)
///     let id = try sensor.read(1, from: 0xD0)
///
/// Two other free pins work as well, for example for a second device with the same address. They need nothing in `config.txt`.
///
///     let second = try I2C(0x77, sda: 4, scl: 5)
public final class I2C {
    /// The pins that can be SDA, besides GPIO 2. SCL is always the next one.
    /// Pins that share a bus can’t work at the same time: 4 and 12, or 6, 14 and 22.
    public static let pins = [4, 6, 8, 10, 12, 14, 22]
    private let connection: Connection, pair: PinPair?
    private let address: UInt32

    public init(_ address: Int) throws {
        self.address = UInt32(clamping: address)
        pair = nil
        connection = try .bus(RP1_I2C_SERVICE, "I²C")
    }

    /// `speed` is 100,000 or 400,000. Devices on the same pins can use different speeds.
    public init(_ address: Int, sda: Int, scl: Int, speed: Int = 100_000) throws {
        guard I2C.pins.contains(sda), scl == sda + 1 else { throw PinoutError.noI2C(sda, scl) }
        guard speed == 100_000 || speed == 400_000 else { throw PinoutError.frequency }
        self.address = UInt32(clamping: address)
        self.speed = UInt32(speed)
        let pair = try PinPair.on(sda)
        (self.pair, connection) = (pair, pair.connection)
    }
    private var speed: UInt32 = 0

    public func write(_ data: [UInt8]) throws { try transfer(data, read: 0) }
    public func read(_ count: Int) throws -> [UInt8] { try transfer([], read: count) }
    /// Reads from a register without letting go of the bus in between.
    public func read(_ count: Int, from register: UInt8) throws -> [UInt8] { try transfer([register], read: count) }

    @discardableResult
    private func transfer(_ data: [UInt8], read count: Int) throws -> [UInt8] {
        guard data.count <= Int(RP1MaxBytes), (0...Int(RP1MaxBytes)).contains(count) else { throw PinoutError.tooLong }
        return try connection.call(pair == nil ? RP1I2CTransfer : RP1I2CPins) {
            $0.fill(data)
            $0.target = address
            if let pair { ($0.sda, $0.hz) = (pair.sda, speed) }
            $0.readCount = UInt32(count)
        }.data
    }
}

/// Two pins that all devices on them share. The driver gives them back when the last device is gone.
private final class PinPair: @unchecked Sendable { // never changes
    let connection: Connection, sda: UInt32
    private struct Weak { weak var pair: PinPair? }
    private static let open = OSAllocatedUnfairLock(initialState: [Int: Weak]())

    static func on(_ sda: Int) throws -> PinPair {
        try open.withLock {
            if let pair = $0[sda]?.pair { return pair }
            let pair = try PinPair(sda)
            $0[sda] = Weak(pair: pair)
            return pair
        }
    }

    private init(_ sda: Int) throws {
        self.sda = UInt32(sda)
        connection = try Connection(RP1_GPIO_SERVICE)
        for pin in self.sda...self.sda + 1 {
            try connection.call(RP1Claim) { $0.target = pin; $0.bias = RP1PullUp.rawValue }
        }
    }
}
