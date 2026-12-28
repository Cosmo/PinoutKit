import Foundation
import PinoutKit

/// An MPU6050, which feels gravity and rotation, on I²C.
///
///     let sensor = try MotionSensor()
///     print(try sensor.read().acceleration)
final class MotionSensor {
    struct Reading: Sendable {
        /// In g. Lying flat, the sensor reads 0, 0, 1.
        var acceleration: SIMD3<Double>
        /// In degrees per second around each axis.
        var rotation: SIMD3<Double>
        /// Of the chip, in °C.
        var temperature: Double

        /// The 14 bytes from register 0x3B, high byte first.
        init(_ data: [UInt8]) {
            let values = (0..<7).map { Double(Int16(bitPattern: UInt16(data[$0 * 2]) << 8 | UInt16(data[$0 * 2 + 1]))) }
            acceleration = SIMD3(values[0], values[1], values[2]) / 16384
            rotation = SIMD3(values[4], values[5], values[6]) / 65.5
            temperature = values[3] / 340 + 36.53
        }
    }

    private let bus: I2C

    /// The address is 0x69 when AD0 is connected to 3.3 V.
    init(address: Int = 0x68) throws {
        bus = try I2C(address)
        try bus.write([0x6B, 0x80]) // reset
        usleep(100_000)
        try bus.write([0x6B, 0x01]) // wake up, use the clock of the gyroscope
        try bus.write([0x1A, 0x03]) // smooth out shaking above 44 Hz
        try bus.write([0x1B, 0x08]) // up to 500 degrees per second
        try bus.write([0x1C, 0x00]) // up to 2 g
        usleep(50_000)
    }

    func read() throws -> Reading { Reading(try bus.read(14, from: 0x3B)) }
}
