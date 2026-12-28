import AppKit
import SceneKit

// The Raspberry Pi in the window moves like the MPU6050 in your hand. A click or any key makes it look straight ahead.
// tilt check      prints the readings instead, to test the wires
if CommandLine.arguments.dropFirst().first == "check" {
    let sensor = try MotionSensor()
    while true {
        let now = try sensor.read()
        print(String(format: "gravity %5.2f %5.2f %5.2f g   rotation %6.1f %6.1f %6.1f °/s   %4.1f °C", now.acceleration.x, now.acceleration.y,
                     now.acceleration.z, now.rotation.x, now.rotation.y, now.rotation.z, now.temperature))
        usleep(200_000)
    }
}

@MainActor final class Tilt: NSObject, NSApplicationDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    let label = NSTextField(labelWithString: "")
    let (scene, board) = Board.scene()
    var sensor: MotionSensor?, attitude = Attitude()
    var last = ContinuousClock.now, retry = ContinuousClock.now

    func applicationDidFinishLaunching(_: Notification) {
        let view = SCNView(frame: window.contentLayoutRect)
        view.scene = scene
        view.antialiasingMode = .multisampling4X
        label.font = .systemFont(ofSize: 20, weight: .medium)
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
            return event.type == .keyDown ? nil : event // without the beep
        }
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in MainActor.assumeIsolated { self.update() } }
    }

    func update() {
        let now = ContinuousClock.now
        do {
            if sensor == nil {
                guard now >= retry else { return }
                retry = now + .seconds(1)
                sensor = try MotionSensor()
                attitude = Attitude()
                last = .now
                return
            }
            let reading = try sensor!.read()
            attitude.update(acceleration: reading.acceleration, rotation: reading.rotation, seconds: min(0.1, last.duration(to: now) / .seconds(1)))
            last = now
            board.simdOrientation = Board.orientation(attitude.orientation)
            label.stringValue = attitude.isCalibrated ? "" : "Leave the sensor still for a moment"
        } catch {
            sensor = nil // a loose wire: try again until it answers
            label.stringValue = "\(error)"
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}

let app = NSApplication.shared, tilt = Tilt()
app.delegate = tilt
app.setActivationPolicy(.regular)
app.run()
