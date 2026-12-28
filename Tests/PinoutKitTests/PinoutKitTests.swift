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
