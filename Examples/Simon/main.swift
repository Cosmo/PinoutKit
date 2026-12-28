import Foundation
import PinoutKit

// Watch the lights, then press the buttons in the same order. Ends with Control-C.
// simon           four colors
// simon 2         only the first two
// simon check     each button lights its LED, to test the wires
struct Color { let name: String, led, button: Int }
let table = [Color(name: "red", led: 12, button: 6), Color(name: "yellow", led: 16, button: 13),
             Color(name: "green", led: 20, button: 19), Color(name: "blue", led: 21, button: 26)]
let option = CommandLine.arguments.dropFirst().first
let colors = Array(table.prefix(min(4, max(2, option.flatMap { Int($0) } ?? 4))))
let lights = try colors.map { try Output($0.led) }
let buttons = try colors.map { try Input($0.button, pull: .up) } // a pressed button connects its pin to ground

@MainActor func pause(_ seconds: Double) { usleep(UInt32(seconds * 1_000_000)) }
@MainActor func pressed() throws -> Int? { try buttons.firstIndex { try !$0.isHigh() } }
@MainActor func all(_ on: Bool) throws { for light in lights { try light.set(on) } }

/// Waits until a button is let go again and lights its LED meanwhile. Contacts bounce, so a level counts after 20 ms.
@MainActor func press(timeout: Double) throws -> Int? {
    let end = ContinuousClock.now + .seconds(timeout)
    while ContinuousClock.now < end {
        if let button = try pressed() {
            pause(0.02)
            guard try pressed() == button else { continue }
            try lights[button].on()
            while try !buttons[button].isHigh() { pause(0.005) }
            pause(0.02)
            try lights[button].off()
            return button
        }
        pause(0.005)
    }
    return nil
}

setlinebuf(stdout)
if option == "check" {
    print("Press each button. The LED of the same color should light up.")
    while true { if let button = try press(timeout: 60) { print(colors[button].name) } }
}

var best = 0
while true {
    print("Press any button to start.")
    var next = 0
    while try pressed() == nil { // the light runs around until someone plays
        try all(false)
        try lights[next].on()
        next = (next + 1) % lights.count
        for _ in 0..<15 where try pressed() == nil { pause(0.01) }
    }
    try all(false)
    while try pressed() != nil { pause(0.01) }
    pause(0.8)

    var game = Game(), answer = Game.Answer.right
    repeat {
        game.add(Int.random(in: 0..<colors.count))
        for color in game.colors {
            try lights[color].on()
            pause(game.pace)
            try lights[color].off()
            pause(game.pace / 3)
        }
        repeat { answer = try press(timeout: 5).map { game.press($0) } ?? .wrong } while answer == .right
        pause(0.6)
    } while answer == .roundDone

    best = max(best, game.rounds)
    print("Rounds: \(game.rounds). Best: \(best).")
    for _ in 0..<4 { try all(true); pause(0.12); try all(false); pause(0.12) }
    pause(0.5)
}
