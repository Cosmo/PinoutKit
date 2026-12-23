import AppKit
import EPaper

/// The logo fills with bubbling jam, the berry drops onto the i, and a greeting types itself.
@MainActor
struct Scene {
    static let length = 11.5
    private static let filled = 5.0, landed = 5.45, typing = 7.0, perLetter = 0.12

    private let letters: Page, outline: Page, berry: Page, text: Page
    private let top: Int, bottom: Int
    private let ends: [Int]

    init() {
        let width = 224.0, height = width * Logo.size.height / Logo.size.width
        func draw(_ svg: String) -> Page {
            Page { NSImage(data: Data(svg.utf8))!.draw(in: NSRect(x: ($0.width - width) / 2, y: $0.height - 6 - height, width: width, height: height)) }
        }
        let letters = draw(Logo.letters)
        berry = draw(Logo.berry)
        // A dot is part of the outline if white is at most two dots away.
        let edge = [(0, -2), (-1, -1), (0, -1), (1, -1), (-2, 0), (-1, 0), (1, 0), (2, 0), (-1, 1), (0, 1), (1, 1), (0, 2)]
        var outline = Page()
        for y in 0..<Page.height { for x in 0..<Page.width where letters[x, y] {
            outline[x, y] = edge.contains { !letters[x + $0.0, y + $0.1] }
        } }
        self.letters = letters
        self.outline = outline
        let rows = (0..<Page.height).filter { y in (0..<Page.width).contains { letters[$0, y] } }
        top = rows.first!
        bottom = rows.last!

        let greeting = "Hello from Swift"
        let font: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 22, weight: .semibold)]
        func size(_ count: Int) -> Double { NSAttributedString(string: String(greeting.prefix(count)), attributes: font).size().width }
        let left = (Double(Page.width) - size(greeting.count)) / 2
        text = Page { _ in NSAttributedString(string: greeting, attributes: font).draw(at: NSPoint(x: left, y: 8)) }
        ends = (0...greeting.count).map { Int((left + size($0)).rounded()) }
    }

    /// Bubbles start at the bottom: position, start time, speed in dots per second, radius.
    private static let bubbles: [(x: Double, start: Double, speed: Double, radius: Double)] = [
        (52, 0.5, 16, 4.1), (75, 2.0, 20, 3.1), (104, 1.0, 14, 3.7), (131, 2.4, 22, 3.1), (150, 0.4, 18, 3.9),
        (186, 1.6, 15, 3.3), (206, 2.9, 21, 3.9), (226, 0.8, 17, 3.1), (246, 2.3, 15, 3.7)]

    func page(at time: Double) -> Page {
        time < Self.filled ? filling(time) : finished(time)
    }

    private func filling(_ time: Double) -> Page {
        var page = outline
        let part = time / Self.filled, swing = 5 * (1 - part * part) + 0.8
        let level = Double(bottom) + 6 - part * (1.25 - 0.25 * part) * Double(bottom - top + 16)
        let rising = Self.bubbles.enumerated().compactMap { number, bubble -> (x: Double, y: Double, radius: Double)? in
            let age = time - bubble.start
            return age < 0 ? nil : (bubble.x + 1.6 * sin(age * 4 + Double(number)), Double(bottom) - 3 - age * bubble.speed, bubble.radius)
        }
        for x in 0..<Page.width {
            let place = Double(x)
            let wave = level + swing * sin(place * 0.055 + time * 4.2) + swing * 0.45 * sin(place * 0.13 - time * 6)
            for y in max(top, Int(wave))..<Page.height where Double(y) > wave && letters[x, y] {
                let inBubble = rising.contains { bubble in
                    let dx = place - bubble.x, dy = Double(y) - bubble.y
                    return bubble.y > wave + bubble.radius && dx * dx + dy * dy <= bubble.radius * bubble.radius
                }
                if !inBubble { page[x, y] = true }
            }
        }
        return page
    }

    private func finished(_ time: Double) -> Page {
        var page = letters
        let lift = height(time - Self.filled)
        for y in 0..<top + 30 { for x in 0..<Page.width where berry[x, y + lift] { page[x, y] = true } }
        let typed = Int((time - Self.typing) / Self.perLetter)
        if time >= Self.typing {
            let end = ends[min(typed, ends.count - 1)]
            for y in 88..<Page.height { for x in 0..<end where text[x, y] { page[x, y] = true } }
            if typed < ends.count || Int(time * 2) % 2 == 0 {
                for y in 97..<118 { for x in end + 2..<end + 4 { page[x, y] = true } }
            }
        }
        return page
    }

    /// How far the berry is above its place: a fall of 34 dots, then two smaller bounces.
    private func height(_ time: Double) -> Int {
        let fall = Self.landed - Self.filled
        if time < fall { return Int(34 * (1 - pow(time / fall, 2))) }
        var rest = time - fall
        for (height, length) in [(13.0, 0.56), (5.0, 0.35)] {
            if rest < length { return Int((height * 4 * rest / length * (1 - rest / length)).rounded()) }
            rest -= length
        }
        return 0
    }
}
