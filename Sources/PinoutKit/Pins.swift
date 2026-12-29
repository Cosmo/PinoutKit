import CPectin
import Darwin

public enum Pull: Sendable { case none, up, down }

private func pin(_ gpio: Int) throws -> UInt32 {
    guard Header.positions.indices.contains(gpio) else { throw PinoutError.invalidPin(gpio) }
    return UInt32(gpio)
}

/// A pin that switches something on and off, such as an LED.
///
///     let led = try Output(17)
///     try led.on()
public final class Output {
    private let connection: Connection
    private let gpio: UInt32
    public private(set) var isOn: Bool

    public init(_ gpio: Int, on: Bool = false) throws {
        self.gpio = try pin(gpio)
        isOn = on
        connection = try Connection(RP1_GPIO_SERVICE)
        try connection.call(RP1Claim) { [number = self.gpio] in
            $0.target = number
            $0.direction = RP1Output.rawValue
            $0.level = on ? 1 : 0
        }
    }

    public func set(_ on: Bool) throws {
        try connection.call(RP1Write) { $0.target = gpio; $0.level = on ? 1 : 0 }
        isOn = on
    }

    public func on() throws { try set(true) }
    public func off() throws { try set(false) }
    public func toggle() throws { try set(!isOn) }
}

/// A pin that switches on and off very fast, to dim an LED or to move a servo. GPIO 12, 13, 18 and 19 can do that.
///
///     let led = try PWM(18)
///     try led.set(0.25)               // a quarter of the time on
///
///     let servo = try PWM(12, hertz: 50)
///     try servo.set(.microseconds(1500))
public final class PWM {
    public static let pins = [12, 13, 18, 19]
    private let connection: Connection
    private let gpio: UInt32, period: Double

    /// The pin stays off until `set`. `hertz` can be from 1 to 1,000,000.
    public init(_ gpio: Int, hertz: Double = 1000) throws {
        guard PWM.pins.contains(gpio) else { throw PinoutError.noPWM(gpio) }
        guard (1...1_000_000).contains(hertz) else { throw PinoutError.frequency }
        (self.gpio, period) = (UInt32(gpio), 1_000_000_000 / hertz)
        connection = try Connection(RP1_GPIO_SERVICE)
        try connection.call(RP1Claim) { [number = self.gpio] in
            $0.target = number
            $0.direction = RP1Output.rawValue
        }
        try pulse(0)
    }

    /// The share of the time that the pin is on, from 0 to 1.
    public func set(_ share: Double) throws { try pulse(share * period) }

    /// How long the pin is on in each period.
    public func set(_ time: Duration) throws { try pulse(Double(time.components.seconds) * 1e9 + Double(time.components.attoseconds) / 1e9) }

    private func pulse(_ high: Double) throws {
        try connection.call(RP1Pulse) {
            $0.target = gpio
            $0.periodNs = UInt32(period)
            $0.highNs = PWM.nanoseconds(high, period: period)
        }
    }

    /// Never longer than the period.
    static func nanoseconds(_ high: Double, period: Double) -> UInt32 { UInt32(min(max(high, 0), period.rounded(.down))) }
}

/// A pin that gives a steady clock to another chip. GPIO 4, 5, 6, 18, 20 and 21 can do that.
/// There are three clocks: 4 and 20 share one, and so do 5, 18 and 21.
///
///     let clock = try ClockOutput(4, hertz: 1_000_000)
public final class ClockOutput {
    public static let pins = [4, 5, 6, 18, 20, 21]
    private let connection: Connection
    private let gpio: UInt32
    /// The exact rate. It can differ a tiny bit from the wanted one.
    public private(set) var hertz = 0

    /// `hertz` can be from 1000 to 25,000,000.
    public init(_ gpio: Int, hertz: Int) throws {
        guard ClockOutput.pins.contains(gpio) else { throw PinoutError.noClock(gpio) }
        self.gpio = UInt32(gpio)
        guard ClockOutput.rates.contains(hertz) else { throw PinoutError.frequency }
        connection = try Connection(RP1_GPIO_SERVICE)
        try connection.call(RP1Claim) { [number = self.gpio] in
            $0.target = number
            $0.direction = RP1Output.rawValue
        }
        try set(hertz: hertz)
    }

    public func set(hertz: Int) throws {
        guard ClockOutput.rates.contains(hertz) else { throw PinoutError.frequency }
        self.hertz = Int(try connection.call(RP1Clock) { $0.target = gpio; $0.hz = UInt32(hertz) }.hz)
    }

    private static let rates = 1000...25_000_000
}

/// A pin that listens, for example to a button between the pin and ground.
///
///     let button = try Input(23, pull: .up)
///     try button.wait(for: false) // pressed
public final class Input {
    private let connection: Connection
    private let gpio: UInt32
    private var watching = false

    public init(_ gpio: Int, pull: Pull = .none) throws {
        self.gpio = try pin(gpio)
        connection = try Connection(RP1_GPIO_SERVICE)
        try connection.call(RP1Claim) { [number = self.gpio] in
            $0.target = number
            $0.direction = RP1Input.rawValue
            $0.bias = switch pull { case .none: RP1NoPull.rawValue; case .up: RP1PullUp.rawValue; case .down: RP1PullDown.rawValue }
        }
    }

    /// Whether the pin has 3.3 V.
    public func isHigh() throws -> Bool {
        try connection.call(RP1Read) { $0.target = gpio }.level == 1
    }

    /// Sleeps until the pin has this level. Returns false if that takes longer than the timeout.
    @discardableResult
    public func wait(for high: Bool, timeout: Duration? = nil) throws -> Bool {
        try watch()
        let end = timeout.map { ContinuousClock.now + $0 }
        while try isHigh() != high {
            var milliseconds: Int64 = 1000
            if let end {
                let left = ContinuousClock.now.duration(to: end)
                guard left > .zero else { return false }
                milliseconds = min(1000, max(1, left.components.seconds * 1000 + left.components.attoseconds / 1_000_000_000_000_000))
            }
            // An edge since the last look returns at once, so none gets lost.
            try connection.call(RP1Edges) { $0.target = gpio; $0.timeoutMs = UInt32(milliseconds) }
        }
        return true
    }

    /// One time that the pin went up or down.
    public struct Change: Sendable, Equatable {
        public let isHigh: Bool
        /// Time since the Mac started, without sleep. The difference between two changes is how long the signal lasted.
        public let time: Duration
    }

    /// The changes since the last look, oldest first. Without any it sleeps until there is one, for at most a second.
    ///
    /// The first call starts to watch the pin, so make one before the signal is due. A pin keeps up to 128 changes.
    /// `wait(for:)` drops the ones that it saw.
    public func changes(timeout: Duration = .zero) throws -> [Change] {
        try watch()
        let milliseconds = timeout.components.seconds * 1000 + timeout.components.attoseconds / 1_000_000_000_000_000
        var changes: [Change] = [], wait = UInt32(min(1000, max(0, milliseconds)))
        while true {
            let reply = try connection.call(RP1Edges) { $0.target = gpio; $0.timeoutMs = wait }
            changes += withUnsafeBytes(of: reply.times) { $0.bindMemory(to: UInt64.self).prefix(Int(reply.count)).map(Self.change) }
            guard reply.count == RP1MaxTimes else { return changes }
            wait = 0
        }
    }

    static func change(_ entry: UInt64) -> Change {
        var base = mach_timebase_info()
        mach_timebase_info(&base)
        let ticks = (entry & ~(1 << 63)).multipliedFullWidth(by: UInt64(base.numer))
        return Change(isHigh: entry >> 63 == 1, time: .nanoseconds(Int64(UInt64(base.denom).dividingFullWidth(ticks).quotient)))
    }

    private func watch() throws {
        guard !watching else { return }
        try connection.call(RP1Watch) { $0.target = gpio; $0.level = 1 }
        watching = true
    }
}

/// The 40-pin header. Looking at it needs no permission and changes nothing.
public enum Header {
    public enum State: String, Sendable { case free, inUse = "in use", reserved }
    public struct Pin: Sendable {
        public let gpio, position: Int
        public let state: State
        /// Whether it switches on and off by itself, see `PWM`.
        public let isPulsing: Bool
        /// Whether it gives out a clock, see `ClockOutput`.
        public let isClock: Bool
        /// Whether a program uses it for I²C, see `I2C(_:sda:scl:)`.
        public let isI2C: Bool
        /// Whether a program uses it for SPI, see `SPI(chipSelect:speed:mode:)`.
        public let isSPI: Bool
        /// Whether there is voltage on the pin, or nothing if its input is off, as on most free pins.
        public let isHigh: Bool?
        /// The name of the program that uses it.
        public let program: String?
    }

    /// Position on the header for each GPIO number.
    static let positions = [27, 28, 3, 5, 7, 29, 31, 26, 24, 21, 19, 23, 32, 33,
                            8, 10, 36, 11, 12, 35, 38, 40, 15, 16, 18, 22, 37, 13]

    public static func pins() throws -> [Pin] {
        let reply = try Connection(RP1_GPIO_SERVICE).call(RP1Inventory)
        let programs = reply.claimed == 0 ? [] : Connection.programs()
        return pins(programs: programs, reserved: reply.reserved, claimed: reply.claimed, pulsing: reply.pulsing, clocking: reply.clocking, wired: reply.wired, shifting: reply.shifting, high: reply.high, readable: reply.readable)
    }

    static func pins(programs: [(name: String, pins: UInt32)] = [], reserved: UInt32, claimed: UInt32, pulsing: UInt32 = 0, clocking: UInt32 = 0, wired: UInt32 = 0, shifting: UInt32 = 0, high: UInt32 = 0, readable: UInt32 = 0) -> [Pin] {
        positions.enumerated().map { gpio, position in
            let bit = UInt32(1) << gpio
            return Pin(gpio: gpio, position: position, state: reserved & bit != 0 ? .reserved : claimed & bit != 0 ? .inUse : .free, isPulsing: pulsing & bit != 0, isClock: clocking & bit != 0, isI2C: wired & bit != 0, isSPI: shifting & bit != 0, isHigh: readable & bit != 0 ? high & bit != 0 : nil, program: claimed & bit == 0 ? nil : programs.first { $0.pins & bit != 0 }?.name)
        }.sorted { $0.position < $1.position }
    }
}
