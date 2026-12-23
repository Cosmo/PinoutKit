import AppKit
import LCDHat

// Joystick left and right move the jar. Any button starts. Key 3 turns the game off.
// berries [seconds]   ends by itself after this time
let hat = try LCDHat()
let limit = CommandLine.arguments.dropFirst().first.flatMap { Double($0) } ?? .infinity
let clock = ContinuousClock(), start = clock.now
var game: Game?
var held: Set<LCDHat.Button> = []
var last = 0.0, frames = 0

while true {
    let time = start.duration(to: clock.now) / .seconds(1)
    let pressed = try hat.pressed(), new = pressed.subtracting(held)
    held = pressed
    if !new.isEmpty { print(new.map { "\($0)" }.joined(separator: " ")) }
    if new.contains(.key3) || time > limit { break }

    if game?.isOver ?? true {
        // After a game the player may still be steering, so only the buttons count.
        if !(game == nil ? new : new.intersection([.press, .key1, .key2])).isEmpty { game = Game() }
    } else {
        game!.update(min(time - last, 0.1), move: (pressed.contains(.right) ? 1 : 0) - (pressed.contains(.left) ? 1 : 0))
    }
    try hat.show { area in
        if let game { Artwork.game(game, area) } else { Artwork.title(area, time: time) }
    }
    last = time
    frames += 1
}
print(String(format: "%d pictures, %.0f per second", frames, Double(frames) / last))
try hat.off()
