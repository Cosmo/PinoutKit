import AppKit

private func color(_ hex: Int) -> NSColor {
    NSColor(deviceRed: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
}

@MainActor
enum Artwork {
    private static let sky = color(0x1B1338), red = color(0xFF3B4E), jam = color(0xC4122F), leaf = color(0x7ED957), glass = color(0xCFE8FF)

    static func title(_ area: NSRect, time: Double) {
        sky.setFill()
        area.fill()
        berry(x: 64, y: 84 + 4 * sin(time * 3), radius: 18)
        text("Berries", size: 22, y: 34)
        text("Press any button", size: 11, y: 14, color: glass)
    }

    static func game(_ game: Game, _ area: NSRect) {
        sky.setFill()
        area.fill()
        for item in game.berries where !game.isOver { berry(x: item.x, y: item.y, radius: 6) }
        jar(x: game.jar, fill: game.fill)
        for life in 0..<game.lives { berry(x: 9 + Double(life) * 12, y: 117, radius: 3.5) }
        text("\(game.caught)", size: 14, y: 108, right: true)
        if game.isOver {
            let result = game.jars == 0 ? "Almost a jar" : game.jars == 1 ? "1 jar of jam" : "\(game.jars) jars of jam"
            text(result, size: 16, y: 66)
            text("Press a button", size: 11, y: 48, color: glass)
        }
    }

    private static func berry(x: Double, y: Double, radius: Double) {
        leaf.setFill()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: x, y: y + radius * 0.8))
        path.curve(to: NSPoint(x: x + radius * 1.3, y: y + radius * 1.6), controlPoint1: NSPoint(x: x, y: y + radius * 1.7), controlPoint2: NSPoint(x: x + radius * 0.6, y: y + radius * 1.8))
        path.curve(to: NSPoint(x: x, y: y + radius * 0.8), controlPoint1: NSPoint(x: x + radius * 1.1, y: y + radius), controlPoint2: NSPoint(x: x + radius * 0.6, y: y + radius * 0.8))
        path.fill()
        red.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)).fill()
        NSColor.white.withAlphaComponent(0.6).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - radius * 0.55, y: y + radius * 0.1, width: radius * 0.45, height: radius * 0.45)).fill()
    }

    private static func jar(x: Double, fill: Double) {
        let body = NSBezierPath(roundedRect: NSRect(x: x - 12, y: 3, width: 24, height: 24), xRadius: 5, yRadius: 5)
        NSGraphicsContext.saveGraphicsState()
        body.addClip()
        color(0x33285C).setFill()
        NSRect(x: x - 12, y: 3, width: 24, height: 24).fill()
        jam.setFill()
        NSRect(x: x - 12, y: 3, width: 24, height: 24 * fill).fill()
        NSGraphicsContext.restoreGraphicsState()
        glass.setStroke()
        body.lineWidth = 1.5
        body.stroke()
        glass.setFill()
        NSRect(x: x - 14, y: 27, width: 28, height: 3).fill()
    }

    private static func text(_ string: String, size: Double, y: Double, color: NSColor = .white, right: Bool = false) {
        let text = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: color])
        text.draw(at: NSPoint(x: right ? 124 - text.size().width : 64 - text.size().width / 2, y: y))
    }
}
