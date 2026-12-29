import CPectin
import Foundation
import IOKit

public enum PinoutError: Error, Equatable, CustomStringConvertible {
    case noDriver, busOff(String), notAllowed, inUse, invalidPin(Int), noPWM(Int), noClock(Int), noI2C(Int, Int), frequency, noAnswer, tooLong, incompatible
    case driver(Int32)

    public var description: String {
        switch self {
        case .noDriver: "This Mac has no Raspberry Pi header. PinoutKit needs a Raspberry Pi 5 that runs Pectin."
        case .busOff(let name): "\(name) is turned off. Turn it on in config.txt on the boot volume, then restart."
        case .notAllowed: "Log in on the Pi's desktop with this user, or run the program with sudo."
        case .inUse: "This pin is in use by another program or reserved for a bus."
        case .invalidPin(let gpio): "There is no GPIO\(gpio) on the header. Use the GPIO number, 0 to 27, not the position."
        case .noPWM(let gpio): "GPIO\(gpio) has no PWM on Pectin. Use GPIO 12, 13, 18 or 19."
        case .noClock(let gpio): "GPIO\(gpio) can’t give out a clock. Use GPIO 4, 5, 6, 18, 20 or 21."
        case .noI2C(let sda, let scl): "GPIO\(sda) and GPIO\(scl) can’t be SDA and SCL. Use 4 and 5, 6 and 7, 12 and 13, or 22 and 23."
        case .frequency: "PWM works from 1 Hz to 1 MHz, a clock from 1 kHz to 25 MHz, I²C with 100 or 400 kHz, SPI from 100 kHz to 50 MHz."
        case .noAnswer: "No device answers at this I²C address."
        case .tooLong: "One transfer can have up to 256 bytes."
        case .incompatible: "The driver speaks another version. Update Pectin and PinoutKit."
        case .driver(let code): "The driver returned 0x" + String(UInt32(bitPattern: code), radix: 16) + "."
        }
    }
}

/// One connection to a header controller. The driver gives everything back when it closes, even after a crash.
final class Connection {
    private let port: io_connect_t

    init(_ service: String) throws {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
        guard entry != 0 else { throw PinoutError.noDriver }
        defer { IOObjectRelease(entry) }
        var port: io_connect_t = 0
        let result = IOServiceOpen(entry, mach_task_self_, 0, &port)
        guard result == kIOReturnSuccess else { throw Connection.error(result) }
        self.port = port
    }

    deinit { IOServiceClose(port) }

    @discardableResult
    func call(_ operation: RP1Operation, _ change: (inout RP1Request) -> Void = { _ in }) throws -> RP1Reply {
        var request = RP1Request(), reply = RP1Reply()
        request.version = UInt32(RP1Version)
        change(&request)
        var size = MemoryLayout<RP1Reply>.size
        let result = IOConnectCallStructMethod(port, operation.rawValue, &request, MemoryLayout<RP1Request>.size, &reply, &size)
        guard result == kIOReturnSuccess else { throw Connection.error(result) }
        guard size == MemoryLayout<RP1Reply>.size, reply.version == UInt32(RP1Version) else { throw PinoutError.incompatible }
        return reply
    }

    /// The programs with a connection to the header, and the pins that each one claimed.
    static func programs() -> [(name: String, pins: UInt32)] {
        let header = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(RP1_GPIO_SERVICE))
        defer { IOObjectRelease(header) }
        var clients: io_iterator_t = 0, found: [(String, UInt32)] = []
        guard header != 0, IORegistryEntryGetChildIterator(header, kIOServicePlane, &clients) == kIOReturnSuccess else { return [] }
        defer { IOObjectRelease(clients) }
        while case let client = IOIteratorNext(clients), client != 0 {
            defer { IOObjectRelease(client) }
            func value(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(client, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            if let pins = value("GPIOPinMask") as? UInt32, let name = (value("IOUserClientCreator") as? String).flatMap(name) { found.append((name, pins)) }
        }
        return found
    }
    /// macOS writes "pid 85, tilt".
    static func name(_ creator: String) -> String? { creator.firstRange(of: ", ").map { String(creator[$0.upperBound...]) } }

    static func error(_ code: IOReturn) -> PinoutError {
        switch code {
        case kIOReturnNotPrivileged, kIOReturnNotPermitted: .notAllowed
        case kIOReturnExclusiveAccess: .inUse
        case kIOReturnNoDevice: .noAnswer
        case kIOReturnUnsupported: .incompatible
        default: .driver(code)
        }
    }

    /// A bus that the firmware left off has no controller, while the pins are there.
    static func bus(_ service: String, _ name: String) throws -> Connection {
        do { return try Connection(service) } catch PinoutError.noDriver {
            _ = try Connection(RP1_GPIO_SERVICE)
            throw PinoutError.busOff(name)
        }
    }
}

extension RP1Request {
    mutating func fill(_ data: some Collection<UInt8>) {
        withUnsafeMutableBytes(of: &bytes) { $0.copyBytes(from: data) }
        writeCount = UInt32(data.count)
    }
}

extension RP1Reply {
    var data: [UInt8] { withUnsafeBytes(of: bytes) { Array($0.prefix(Int(count))) } }
}
