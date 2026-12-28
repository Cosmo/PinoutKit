import Foundation
import PinoutKit

/// A BMP180, which measures air pressure and temperature, on I²C. Give it 3.3 V, never 5 V.
final class Barometer {
    struct Reading: Equatable {
        /// In °C.
        var temperature: Double
        /// In hPa.
        var pressure: Double
        /// In meters above a place with this pressure.
        func height(above pressure: Double) -> Double { 44330 * (1 - pow(self.pressure / pressure, 1 / 5.255)) }
    }

    private let bus: I2C, factory: Factory
    private var step = 0, ready = ContinuousClock.now, temperature = 0

    init(address: Int = 0x77) throws {
        bus = try I2C(address)
        let chip = try bus.read(1, from: 0xD0)[0]
        guard chip == 0x55 else { throw WrongChip(name: "BMP180", id: chip) }
        factory = Factory(try bus.read(22, from: 0xAA))
    }

    /// Starts the next measurement or picks up a finished one, without waiting. Every third call or so has a new reading.
    func poll() throws -> Reading? {
        guard ContinuousClock.now >= ready else { return nil }
        defer { step = (step + 1) % 3 }
        switch step {
        case 0:
            try bus.write([0xF4, 0x2E])
            ready = .now + .milliseconds(5)
        case 1:
            let data = try bus.read(2, from: 0xF6)
            temperature = Int(data[0]) << 8 | Int(data[1])
            try bus.write([0xF4, 0xF4]) // the most precise way
            ready = .now + .milliseconds(26)
        default:
            let data = try bus.read(3, from: 0xF6)
            return factory.convert(temperature: temperature, pressure: (Int(data[0]) << 16 | Int(data[1]) << 8 | Int(data[2])) >> 5, precision: 3)
        }
        return nil
    }

    /// Every chip is a little different. Its maker measured it and stored these numbers. The formula is from the data sheet.
    struct Factory {
        let ac1, ac2, ac3, ac4, ac5, ac6, b1, b2, mb, mc, md: Int

        init(_ data: [UInt8]) {
            func number(_ index: Int) -> UInt16 { UInt16(data[index * 2]) << 8 | UInt16(data[index * 2 + 1]) }
            func signed(_ index: Int) -> Int { Int(Int16(bitPattern: number(index))) }
            (ac1, ac2, ac3) = (signed(0), signed(1), signed(2))
            (ac4, ac5, ac6) = (Int(number(3)), Int(number(4)), Int(number(5)))
            (b1, b2, mb, mc, md) = (signed(6), signed(7), signed(8), signed(9), signed(10))
        }

        func convert(temperature: Int, pressure: Int, precision: Int) -> Reading? {
            // Swift shifts before it multiplies, hence the brackets.
            let x1 = ((temperature - ac6) * ac5) >> 15
            guard x1 + md != 0 else { return nil }
            let b5 = x1 + (mc << 11) / (x1 + md), b6 = b5 - 4000, square = (b6 * b6) >> 12
            let b3 = (((ac1 * 4 + ((b2 * square) >> 11) + ((ac2 * b6) >> 11)) << precision) + 2) / 4
            let b4 = (ac4 * (((((ac3 * b6) >> 13) + ((b1 * square) >> 16) + 2) >> 2) + 32768)) >> 15
            guard b4 != 0 else { return nil }
            var pascal = (pressure - b3) * (50000 >> precision) * 2 / b4
            pascal += ((((pascal >> 8) * (pascal >> 8) * 3038) >> 16) + ((-7357 * pascal) >> 16) + 3791) >> 4
            return Reading(temperature: Double((b5 + 8) >> 4) / 10, pressure: Double(pascal) / 100)
        }
    }
}

/// The height above the start. A reading jumps by about 20 cm, so this follows it calmly.
struct Climb {
    private var start: [Double] = [], air = 0.0
    var height: Double {
        guard start.count == 20 else { return 0 }
        return Barometer.Reading(temperature: 0, pressure: air).height(above: start.reduce(0, +) / 20)
    }

    mutating func update(pressure: Double) {
        guard start.count == 20 else {
            start.append(pressure)
            air = start.reduce(0, +) / Double(start.count)
            return
        }
        air += (pressure - air) * 0.12
    }
}

struct WrongChip: Error, CustomStringConvertible {
    let name: String, id: UInt8
    var description: String { "This is not a \(name). It calls itself 0x" + String(id, radix: 16) + "." }
}
