import AppKit
import SceneKit
import Testing
@testable import EPaper
@testable import berries
@testable import card
@testable import simon
@testable import tilt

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
    var game = berries.Game()
    for _ in 0..<2000 where game.caught < 10 { game.update(0.02, move: 0) { 0.5 } } // berries fall into the jar
    #expect(game.caught == 10 && game.jars == 1 && game.lives == 3)
    for _ in 0..<2000 { game.update(0.02, move: 1) { 0 } } // the jar stays right, berries fall left
    #expect(game.isOver && game.caught <= 14)
}

@Test func memoryGame() {
    var game = simon.Game()
    game.add(2)
    #expect(game.press(2) == .roundDone && game.rounds == 0)
    game.add(0)
    #expect(game.press(2) == .right && game.press(0) == .roundDone && game.rounds == 1)
    game.add(1)
    #expect(game.press(2) == .right && game.press(1) == .wrong && game.rounds == 2)
}

/// Behaves like an RC522 with a card, as far as CardReader uses it.
private final class FakeReader {
    var registers = [UInt8](repeating: 0, count: 64), buffer: [UInt8] = []
    var card: [UInt8]?, checksumError: UInt8 = 0
    private var cardIsAwake = false

    init(version: UInt8 = 0x92, card: [UInt8]? = nil) {
        registers[0x37] = version
        self.card = card
    }

    func transfer(_ message: [UInt8]) -> [UInt8] {
        let register = Int(message[0] >> 1 & 0x3F)
        if message[0] & 0x80 != 0 {
            switch register {
            case 0x09: return [0, buffer.isEmpty ? 0 : buffer.removeFirst()]
            case 0x0A: return [0, UInt8(buffer.count)]
            default: return [0, registers[register]]
            }
        }
        switch register {
        case 0x04: registers[4] = message[1] & 0x80 != 0 ? registers[4] | message[1] & 0x7F : registers[4] & ~message[1]
        case 0x09: buffer.append(message[1])
        case 0x0A: if message[1] & 0x80 != 0 { buffer = [] }
        default: registers[register] = message[1]
        }
        if register == 0x14, message[1] & 3 == 0 { cardIsAwake = false }
        if register == 0x0D, message[1] & 0x80 != 0, registers[1] == 0x0C { answer(bits: message[1] & 7) }
        return [0, 0]
    }

    private func answer(bits: UInt8) {
        let question = buffer
        buffer = []
        registers[4] |= 0x01 // nobody answered
        guard let card, registers[0x14] & 3 == 3 else { return }
        if question == [0x26], bits == 7, !cardIsAwake {
            cardIsAwake = true
            buffer = [0x04, 0x00]
        } else if question == [0x93, 0x20], bits == 0, cardIsAwake {
            buffer = card + [card.reduce(checksumError, ^)]
        } else { return }
        registers[4] = registers[4] & ~0x01 | 0x20
    }
}

@Test func readingCards() throws {
    let chip = FakeReader(), reader = try CardReader { chip.transfer($0) }
    #expect(try reader.card() == nil)
    chip.card = [0xDE, 0xAD, 0xBE, 0xEF]
    for _ in 0..<3 { #expect(try reader.card() == [0xDE, 0xAD, 0xBE, 0xEF]) } // a card that stays is found each time
    chip.checksumError = 1
    #expect(try reader.card() == nil)
    for version: UInt8 in [0x00, 0xFF] {
        let missing = FakeReader(version: version)
        #expect(throws: CardReaderError.noAnswer) { try CardReader { missing.transfer($0) } }
    }
}

@Test func motionReadings() {
    let reading = MotionSensor.Reading([0x40, 0, 0xC0, 0, 0, 0, 0, 0, 0x02, 0x8F, 0, 0, 0xFD, 0x71])
    #expect(reading.acceleration == SIMD3(1, -1, 0) && reading.temperature == 36.53)
    #expect(abs(reading.rotation.x - 10) < 0.01 && reading.rotation.y == 0 && abs(reading.rotation.z + 10) < 0.01)
}

/// Turns a perfect sensor with a gyroscope that is off by a few degrees per second, and returns what Attitude makes of it.
private func follow(_ axis: SIMD3<Double>, degrees: Double, from start: simd_quatd = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)) -> (Attitude, simd_quatd) {
    var attitude = Attitude(), real = start
    let off = SIMD3(4.0, -3, 2), step = 1.0 / 60
    func feel(_ speed: SIMD3<Double>) {
        attitude.update(acceleration: real.inverse.act(SIMD3(0, 0, 1)), rotation: speed + off, seconds: step)
    }
    for _ in 0..<40 { feel(.zero) }
    for _ in 0..<60 {
        real *= simd_quatd(angle: degrees / 60 * .pi / 180, axis: axis)
        feel(axis * degrees)
    }
    for _ in 0..<30 { feel(.zero) }
    return (attitude, real)
}

@Test func followingTheHand() {
    for (axis, degrees) in [(SIMD3(1.0, 0, 0), 60.0), (SIMD3(0, 1, 0), -80), (SIMD3(0, 0, 1), 90), (simd_normalize(SIMD3(1, 2, 3)), 170)] {
        let (attitude, real) = follow(axis, degrees: degrees)
        #expect((attitude.orientation.inverse * real).angle.magnitude.truncatingRemainder(dividingBy: 2 * .pi) < 0.02, "\(axis)")
    }
    // Starting tilted or upside down, up is still right.
    for start in [simd_quatd(angle: 0.7, axis: SIMD3(1, 0, 0)), simd_quatd(angle: .pi, axis: SIMD3(0, 1, 0))] {
        let (attitude, real) = follow(SIMD3(0, 0, 1), degrees: 0, from: start)
        #expect(simd_distance(attitude.orientation.act(real.inverse.act(SIMD3(0, 0, 1))), SIMD3(0, 0, 1)) < 0.001)
    }
    var (turned, _) = follow(SIMD3(0, 0, 1), degrees: 90)
    turned.straighten()
    #expect(simd_distance(turned.orientation.act(SIMD3(0, 1, 0)), SIMD3(0, 1, 0)) < 0.001)
}

@Test func boardMovesLikeTheSensor() {
    // Lifting the far edge: the sensor's y axis points up a bit, and so must the board's far edge, SceneKit's -z.
    let lifted = simd_quatd(angle: 0.5, axis: SIMD3(1, 0, 0))
    #expect(Board.orientation(lifted).act(SIMD3(0, 0, -1)).y > 0.4)
    // Lifting the right edge.
    let right = simd_quatd(angle: -0.5, axis: SIMD3(0, 1, 0))
    #expect(Board.orientation(right).act(SIMD3(1, 0, 0)).y > 0.4)
    // Turning left on the table.
    let left = simd_quatd(angle: 0.5, axis: SIMD3(0, 0, 1))
    #expect(Board.orientation(left).act(SIMD3(1, 0, 0)).z < -0.4)
}

@Test func airPressure() {
    // The example in the data sheet of the BMP180, page 15.
    let numbers = [408, -72, -14383, 32741, 32757, 23153, 6190, 4, -32768, -8711, 2868]
    let factory = Barometer.Factory(numbers.flatMap { [UInt8($0 >> 8 & 0xFF), UInt8($0 & 0xFF)] })
    #expect(factory.convert(temperature: 27898, pressure: 23843, precision: 0) == .init(temperature: 15, pressure: 699.64))
    // The precise way counts eight times finer.
    let precise = factory.convert(temperature: 27898, pressure: 23843 * 8, precision: 3)
    #expect(precise.map { abs($0.pressure - 699.64) < 0.1 } == true)
}

@Test func climbing() {
    var climb = Climb()
    for index in 0..<20 { climb.update(pressure: 1013.25 + (index % 2 == 0 ? 0.02 : -0.02)) }
    #expect(abs(climb.height) < 0.01)
    for _ in 0..<60 { climb.update(pressure: 1013.13) } // 12 Pa less is about one meter
    #expect(abs(climb.height - 1) < 0.02)
}

@Test func displayText() {
    // What the display takes: the upper four bits each time bit 2 goes down.
    func taken(_ sent: [UInt8]) -> [UInt8] {
        let halves = zip(sent, sent.dropFirst()).filter { $0 & 4 != 0 && $1 & 4 == 0 }.map { $0.0 }
        return stride(from: 0, to: halves.count, by: 2).map { halves[$0] & 0xF0 | halves[$0 + 1] >> 4 }
    }
    let letters = TextDisplay.letters("21.5°C")
    #expect(letters.count == 16 && letters.prefix(6) == [0x32, 0x31, 0x2E, 0x35, 0xDF, 0x43] && letters.last == 0x20)
    #expect(TextDisplay.letters(String(repeating: "a", count: 40)).count == 16)
    let sent = TextDisplay.bytes(letters, letters: true)
    #expect(taken(sent) == letters && sent.allSatisfy { $0 & 0b1011 == 0b1001 }) // letters, writing, light on
    #expect(taken(TextDisplay.bytes([0xC0], letters: false)) == [0xC0])
    #expect(sent.count + 6 <= 256)
}

@MainActor @Test func displayFits() {
    var attitude = Attitude()
    attitude.update(acceleration: SIMD3(0, 1, 0), rotation: .zero, seconds: 0.01) // the far side points straight up
    #expect(abs(attitude.front - 90) < 0.01 && abs(attitude.right) < 0.01)
    let lines = Tilt.lines(.init(temperature: 21.5, pressure: 1013.24), attitude)
    #expect(lines[0] == "21.5°C 1013.2hPa" && lines[1].hasSuffix("90°"))
    #expect(lines.allSatisfy { $0.count <= 16 })
}
