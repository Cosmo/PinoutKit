import AppKit

// The first card becomes the key. It gets a welcome, every other card is refused.
// card check      prints the number of each card instead, to test the wires
if CommandLine.arguments.dropFirst().first == "check" {
    let reader = try CardReader()
    print("The reader answers. Hold a card in front of it.")
    var last: [UInt8]?
    while true {
        let card = try reader.card()
        if let card, card != last { print(card.map { String(format: "%02X", $0) }.joined(separator: " ")) }
        last = card
        usleep(100_000)
    }
}

enum Event: Sendable { case ready, card([UInt8]), problem(String) }

/// Asks the reader in the background, because each question takes a moment.
func cards() -> AsyncStream<Event> {
    AsyncStream { stream in
        Thread.detachNewThread {
            while true {
                do {
                    let reader = try CardReader()
                    stream.yield(.ready)
                    var last: [UInt8]?, misses = 0
                    while true {
                        if let card = try reader.card() {
                            if card != last { stream.yield(.card(card)) }
                            last = card
                            misses = 0
                        } else {
                            misses += 1
                            if misses == 3 { last = nil } // one miss can happen while the card lies still
                        }
                        usleep(50_000)
                    }
                } catch {
                    stream.yield(.problem("\(error)")) // a loose wire: try again until it answers
                    sleep(1)
                }
            }
        }
    }
}

@MainActor final class Door: NSObject, NSApplicationDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    let symbol = NSImageView(), label = NSTextField(wrappingLabelWithString: "")
    var key: [UInt8]?, back: Task<Void, Never>?

    func applicationDidFinishLaunching(_: Notification) {
        label.font = .systemFont(ofSize: 40, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        symbol.contentTintColor = .white
        symbol.symbolConfiguration = .init(pointSize: 150, weight: .regular)
        let stack = NSStackView(views: [symbol, label])
        stack.orientation = .vertical
        stack.spacing = 30
        stack.translatesAutoresizingMaskIntoConstraints = false
        let view = window.contentView!
        view.wantsLayer = true
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor), stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.85)
        ])
        window.title = "Card"
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        wait()
        Task { for await event in cards() { handle(event) } }
    }

    func show(_ name: String, _ text: String, _ color: NSColor) {
        symbol.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        label.stringValue = text
        window.contentView!.layer!.backgroundColor = color.cgColor
    }

    func wait() { show("wave.3.right.circle", key == nil ? "Hold a card to the reader.\nIt becomes your key." : "Hold a card to the reader.", .systemIndigo) }

    func handle(_ event: Event) {
        back?.cancel()
        switch event {
        case .ready: return wait()
        case .problem(let text): return show("cable.connector.slash", text, .darkGray)
        case .card(let card):
            if key == nil {
                key = card
                show("key.fill", "This card is now your key.", .systemBlue)
                NSSound(named: "Glass")?.play()
            } else if key == card {
                show("lock.open.fill", "Welcome!", .systemGreen)
                NSSound(named: "Glass")?.play()
            } else {
                show("lock.fill", "This card does not open the door.", .systemRed)
                NSSound(named: "Basso")?.play()
            }
        }
        back = Task { try? await Task.sleep(for: .seconds(2.5)); if !Task.isCancelled { wait() } }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}

let app = NSApplication.shared, door = Door()
app.delegate = door
app.setActivationPolicy(.regular)
app.run()
