/// Repeat a growing list of colors.
struct Game {
    enum Answer { case right, roundDone, wrong }
    private(set) var colors: [Int] = []
    private var position = 0
    var rounds: Int { max(0, colors.count - 1) }
    /// Seconds per color. Later rounds are faster.
    var pace: Double { max(0.18, 0.55 - Double(colors.count) * 0.03) }

    mutating func add(_ color: Int) {
        colors.append(color)
        position = 0
    }

    mutating func press(_ color: Int) -> Answer {
        guard colors[position] == color else { return .wrong }
        position += 1
        return position == colors.count ? .roundDone : .right
    }
}
