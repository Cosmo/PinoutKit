import AppKit
import Testing
@testable import EPaper
@testable import LCDHat
@testable import berries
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

@Test func pageLayout() {
    var page = Page()
    #expect(page.bytes.count == 4736 && page.bytes.allSatisfy { $0 == 0xFF })
    page[295, 0] = true
    #expect(page.bytes[0] == 0x7F && page[295, 0])
    page[0, 127] = true
    #expect(page.bytes[4735] == 0xFE)
    page[295, 0] = false
    #expect(page.bytes[0] == 0xFF)
    page[-1, 0] = true
    page[0, 128] = true
    #expect(!page[-1, 0] && !page[0, 128])
}

@MainActor @Test func drawing() {
    let svg = "<svg xmlns='http://www.w3.org/2000/svg' width='10' height='10'><rect width='10' height='10'/></svg>"
    let page = Page { _ in NSImage(data: Data(svg.utf8))!.draw(in: NSRect(x: 0, y: 118, width: 10, height: 10)) }
    #expect(page[0, 0] && page[9, 9] && !page[10, 0] && !page[0, 10] && !page[0, 127])
}

/// Pushes for one kind of change: +1 for each pass toward one color, -1 for each toward the other.
private func pushes(_ table: [UInt8], shift: Int) -> Int {
    (0..<20).reduce(0) { sum, phase in
        let passes = Int(table[20 + phase / 2] >> (phase % 2 * 4) & 15)
        return sum + [0, passes, -passes, 0][Int(table[phase] >> shift & 3)]
    }
}

@Test func waveformsAreBalanced() {
    let refreshes: [EPaper.Refresh] = [.quick] + (1...16).map { .fast(pushes: $0) }
    for refresh in refreshes {
        let table = Waveform.table(refresh)
        #expect(table.count == 30)
        #expect(pushes(table, shift: 4) == -pushes(table, shift: 2) && pushes(table, shift: 4) > 0)
        #expect(pushes(table, shift: 6) == 0 && pushes(table, shift: 0) == 0)
    }
    #expect(pushes(Waveform.table(.quick), shift: 4) == 16)
    #expect((1...16).allSatisfy { pushes(Waveform.table(.fast(pushes: $0)), shift: 4) == $0 })
    #expect(Waveform.table(.fast(pushes: 99)) == Waveform.table(.fast(pushes: 16)))
    #expect(Waveform.table(.full).count == 30)
}

@Test func screenColors() {
    let color: [UInt8] = [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
    #expect(color.withUnsafeBufferPointer(LCDHat.pack) == [0xF8, 0x00, 0x07, 0xE0, 0x00, 0x1F, 0xFF, 0xFF])
}

@Test func onlyChangedParts() {
    let old = [UInt8](repeating: 0, count: 128 * 128 * 2)
    var new = old
    #expect(LCDHat.changes(from: [], to: new) == [.init(rows: 0...127, columns: 0...127)])
    #expect(LCDHat.changes(from: old, to: new) == [])
    new[5 * 256 + 20] = 1
    new[7 * 256 + 41] = 1
    new[127 * 256 + 255] = 1
    #expect(LCDHat.changes(from: old, to: new) == [.init(rows: 0...7, columns: 10...20), .init(rows: 120...127, columns: 127...127)])
}

@Test func catchingAndMissing() {
    var game = Game()
    for _ in 0..<2000 where game.caught < 10 { game.update(0.02, move: 0) { 0.5 } } // berries fall into the jar
    #expect(game.caught == 10 && game.jars == 1 && game.lives == 3)
    for _ in 0..<2000 { game.update(0.02, move: 1) { 0 } } // the jar stays right, berries fall left
    #expect(game.isOver && game.caught <= 14)
}
