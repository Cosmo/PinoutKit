import Darwin
import Testing
@testable import PinoutKit

@Test func headerPositions() {
    let pins = Header.pins(reserved: 0b111, claimed: 1 << 17)
    #expect(pins.count == 28 && Set(pins.map(\.position)).count == 28)
    #expect(pins.first { $0.gpio == 2 }?.position == 3)
    #expect(pins.first { $0.gpio == 2 }?.state == .reserved)
    #expect(pins.first { $0.gpio == 17 }?.position == 11)
    #expect(pins.first { $0.gpio == 17 }?.state == .inUse)
    #expect(pins.first { $0.gpio == 24 }?.position == 18)
    #expect(pins.first { $0.gpio == 25 }?.state == .free)
}

@Test(arguments: [-1, 28, Int.max]) func wrongPinsNeverReachTheDriver(gpio: Int) {
    #expect(throws: PinoutError.invalidPin(gpio)) { try Output(gpio) }
    #expect(throws: PinoutError.invalidPin(gpio)) { try Input(gpio) }
}

@Test func pwmStaysInItsPeriod() {
    #expect(PWM.nanoseconds(1_500_000, period: 20_000_000) == 1_500_000)
    #expect(PWM.nanoseconds(-5, period: 1000) == 0 && PWM.nanoseconds(5000, period: 1000) == 1000)
    #expect(throws: PinoutError.noPWM(17)) { try PWM(17) }
    #expect(throws: PinoutError.frequency) { try PWM(18, hertz: 0) }
    #expect(Header.pins(reserved: 0, claimed: 1 << 18, pulsing: 1 << 18).filter(\.isPulsing).map(\.gpio) == [18])
}

@Test func clockChecksPinAndRate() {
    #expect(throws: PinoutError.noClock(17)) { try ClockOutput(17, hertz: 1000) }
    #expect(throws: PinoutError.frequency) { try ClockOutput(4, hertz: 999) }
    #expect(Header.pins(reserved: 0, claimed: 1 << 4, clocking: 1 << 4).filter(\.isClock).map(\.gpio) == [4])
}

@Test func i2cChecksItsPins() {
    #expect(throws: PinoutError.noI2C(5, 6)) { try I2C(0x27, sda: 5, scl: 6) }
    #expect(throws: PinoutError.noI2C(4, 6)) { try I2C(0x27, sda: 4, scl: 6) }
    #expect(throws: PinoutError.frequency) { try I2C(0x27, sda: 4, scl: 5, speed: 50_000) }
    #expect(throws: PinoutError.inUse) { try SPI(chipSelect: 20, speed: 1_000_000) }
    #expect(throws: PinoutError.invalidPin(28)) { try SPI(chipSelect: 28, speed: 1_000_000) }
    #expect(throws: PinoutError.frequency) { try SPI(chipSelect: 18, speed: 5000) }
    #expect(Connection.name("pid 85, tilt, the demo") == "tilt, the demo" && Connection.name("") == nil)
    let used = Header.pins(programs: [("card", 1 << 5), ("simon", 3 << 22)], reserved: 0, claimed: 3 << 22 | 1 << 5)
    #expect(Dictionary(grouping: used, by: \.program).mapValues(\.count) == ["card": 1, "simon": 2, nil: 25])
    #expect(Header.pins(reserved: 0, claimed: 0xf << 18, shifting: 0xf << 18).filter(\.isSPI).count == 4)
    #expect(Header.pins(reserved: 0, claimed: 3 << 4, wired: 3 << 4).filter(\.isI2C).map(\.gpio) == [5, 4].sorted { Header.positions[$0] < Header.positions[$1] })
}

@Test func changesHaveATime() {
    var base = mach_timebase_info()
    mach_timebase_info(&base)
    let second = UInt64(1_000_000_000) * UInt64(base.denom) / UInt64(base.numer)
    let up = Input.change(second | 1 << 63), down = Input.change(second * 3)
    #expect(up.isHigh && !down.isHigh)
    #expect(abs((down.time - up.time) / .seconds(1) - 2) < 0.000_001)
}

@Test func levels() {
    let pins = Header.pins(reserved: 0, claimed: 0, high: 0b011, readable: 0b110)
    #expect([0, 1, 2].map { gpio in pins.first { $0.gpio == gpio }!.isHigh } == [nil, true, false])
}
