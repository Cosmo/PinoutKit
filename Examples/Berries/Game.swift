import Foundation

/// Berries fall, the jar catches them. Ten berries fill a jar, three misses end the game.
struct Game {
    struct Berry { var x, y, speed: Double }
    static let perJar = 10

    private(set) var berries: [Berry] = []
    private(set) var jar = 64.0
    private(set) var caught = 0, lives = 3
    private var untilNext = 0.5

    var isOver: Bool { lives == 0 }
    var jars: Int { caught / Self.perJar }
    var fill: Double { Double(caught % Self.perJar) / Double(Self.perJar) }

    /// Heights count up from the bottom of the screen. The jar's opening is at 30.
    mutating func update(_ seconds: Double, move: Double, random: () -> Double = { .random(in: 0...1) }) {
        guard !isOver else { return }
        jar = min(max(jar + move * 130 * seconds, 15), 113)
        untilNext -= seconds
        if untilNext <= 0 {
            berries.append(Berry(x: 10 + 108 * random(), y: 134, speed: 38 + Double(min(caught, 60)) * 1.2 + 12 * random()))
            untilNext = max(0.45, 1.3 - Double(caught) * 0.02)
        }
        for index in berries.indices.reversed() {
            let before = berries[index].y
            berries[index].y -= berries[index].speed * seconds
            if before > 30, berries[index].y <= 30, abs(berries[index].x - jar) < 15 {
                berries.remove(at: index)
                caught += 1
            } else if berries[index].y < -6 {
                berries.remove(at: index)
                lives = max(0, lives - 1)
            }
        }
    }
}
