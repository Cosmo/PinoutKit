import AppKit
import SceneKit

// The Raspberry Pi in the window moves like the modules in your hand. An MPU6050 turns it, a BMP180 lifts it
// and an LCD1602 shows the numbers. All are on the same two wires. A click or any key makes this the new start.
// tilt check      prints the readings instead, to test the wires
if CommandLine.arguments.dropFirst().first == "check" {
    setlinebuf(stdout)
    let bus = Bus()
    var air: Barometer.Reading?
    while true {
        for _ in 0..<10 {
            _ = try bus.look()
            if let new = bus.ask(\.barometer, { try $0.poll() }) { air = new }
            usleep(50_000)
        }
        if bus.barometer == nil { air = nil }
        let motion = bus.ask(\.motion) { try $0.read() }
        print("MPU6050", motion.map { String(format: "gravity %5.2f %5.2f %5.2f g, rotation %6.1f %6.1f %6.1f °/s", $0.acceleration.x, $0.acceleration.y,
                                             $0.acceleration.z, $0.rotation.x, $0.rotation.y, $0.rotation.z) } ?? "does not answer",
              "  LCD1602", bus.ask(\.display) { try $0.show(["Hello from Swift", "on this display"]) } == nil ? "does not answer" : "shows a text",
              "  BMP180", air.map { String(format: "%.1f °C, %.2f hPa", $0.temperature, $0.pressure) } ?? "does not answer")
    }
}

@MainActor final class Tilt: NSObject, NSApplicationDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    let label = NSTextField(labelWithString: "")
    let (scene, board) = Board.scene()
    let bus = Bus()
    var attitude = Attitude(), climb = Climb(), air: Barometer.Reading?
    var last = ContinuousClock.now, shown = ContinuousClock.now

    func applicationDidFinishLaunching(_: Notification) {
        let view = SCNView(frame: window.contentLayoutRect)
        view.scene = scene
        view.antialiasingMode = .multisampling4X
        label.font = .monospacedDigitSystemFont(ofSize: 20, weight: .medium)
        label.textColor = .darkGray
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 24, width: view.frame.width, height: 28)
        label.autoresizingMask = .width
        view.addSubview(label)
        window.contentView = view
        window.title = "Tilt"
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            guard event.type == .leftMouseDown || !event.modifierFlags.contains(.command) else { return event }
            self.attitude.straighten()
            self.climb = Climb()
            return event.type == .keyDown ? nil : event // without the beep
        }
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in MainActor.assumeIsolated { self.update() } }
    }

    func update() {
        do { if try bus.look() { attitude = Attitude() } } catch {
            label.stringValue = "\(error)"
            return
        }
        let now = ContinuousClock.now, seconds = min(0.1, last.duration(to: now) / .seconds(1))
        last = now
        if let motion = bus.ask(\.motion, { try $0.read() }) {
            attitude.update(acceleration: motion.acceleration, rotation: motion.rotation, seconds: seconds)
            board.simdOrientation = Board.orientation(attitude.orientation)
        }
        if let new = bus.ask(\.barometer, { try $0.poll() }) {
            air = new
            climb.update(pressure: new.pressure)
        }
        if bus.barometer == nil { (air, climb) = (nil, Climb()) }
        // Two meters fill the window.
        board.position.y = max(-45, min(65, climb.height * 50))

        let turning = bus.motion == nil ? "MPU6050 does not answer" : attitude.isCalibrated ? "" : "Leave the modules still for a moment"
        let lifting = air.map { String(format: "%.1f °C   %.1f hPa   %+.1f m", $0.temperature, $0.pressure, climb.height) } ?? "BMP180 does not answer"
        if now >= shown + .milliseconds(250) {
            shown = now
            _ = bus.ask(\.display) { try $0.show(Self.lines(air, bus.motion == nil ? nil : attitude)) }
        }
        label.stringValue = [turning, lifting].filter { !$0.isEmpty }.joined(separator: "   ·   ")
    }

    static func lines(_ air: Barometer.Reading?, _ attitude: Attitude?) -> [String] {
        [air.map { String(format: "%.1f°C %6.1fhPa", $0.temperature, $0.pressure) } ?? "Pectin",
         attitude.map { String(format: "Tilt %4.0f° %4.0f°", $0.right, $0.front) } ?? ""]
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}

let app = NSApplication.shared, tilt = Tilt()
app.delegate = tilt
app.setActivationPolicy(.regular)
app.run()
