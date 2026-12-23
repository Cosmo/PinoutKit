# PinoutKit

Use the 40-pin header of your Raspberry Pi from Swift. LEDs, buttons, sensors and displays, on macOS with [Pectin](https://github.com/Cosmo/pectin).

```swift
import PinoutKit

let led = try Output(17)
let button = try Input(23, pull: .up)

while true {
    try button.wait(for: false) // pressed
    try led.toggle()
    try button.wait(for: true)  // let go
}
```

No `sudo`, no setup. Log in on the Pi's desktop and run your program. When it ends, every pin goes back to how it was.

## See your header

```sh
swift run pinout
```

This lists every pin with its position and whether it is free. It changes nothing.

## Pins

Use **GPIO numbers** in Swift and **positions** when you plug in wires. GPIO17 is at position 11.

| | |
| --- | --- |
| `Output(17)` | `on()`, `off()`, `toggle()`, `set(_:)` |
| `Input(23, pull: .up)` | `isHigh()`, `wait(for:timeout:)` |
| `SPI(.ce0, speed: 1_000_000)` | `transfer(_:)` sends and receives, `write(_:)` sends any amount |
| `I2C(0x77)` | `read(_:from:)`, `read(_:)`, `write(_:)` |

Waiting blocks its thread, so keep it off the main thread in an app with windows.

**Disconnect power before you change wires.** Pins work with 3.3 V. Never connect 5 V to a GPIO, and give every LED a resistor. The [Pectin guide](https://github.com/Cosmo/pectin/blob/main/docs/header.md) shows how to turn on I²C and SPI.

## E-paper

`EPaper` draws on the first version of Waveshare's 2.9 inch black and white module. Anything AppKit can draw works.

```swift
import AppKit
import EPaper

let page = Page { _ in
    NSString("Hello").draw(at: NSPoint(x: 20, y: 50), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 40)])
}
let display = try EPaper()
try display.show(page)
try display.sleep()
```

| Display | Position | GPIO |
| --- | --- | --- |
| VCC | 17 | 3.3 V |
| GND | 20 | ground |
| DIN | 19 | 10 |
| CLK | 23 | 11 |
| CS | 24 | 8 |
| DC | 22 | 25 |
| RST | 11 | 17 |
| BUSY | 18 | 24 |

`.full` gives the cleanest page and flashes. `.quick` changes only what differs. `.fast(pushes:)` trades contrast for speed:

| Refresh | Pages per second |
| --- | --- |
| `.quick` | 2.3 |
| `.fast(pushes: 10)` | 3.9 |
| `.fast(pushes: 6)` | 5.8 |
| `.fast(pushes: 3)` | 9.0 |

Measured on a Raspberry Pi 5 with the `jam` example. Finish with a full refresh, and do not animate all day. The maker expects the display to last about a million refreshes.

## Color screen with joystick

`LCDHat` draws on Waveshare's 1.44 inch LCD HAT and reads its joystick and buttons. Plug it on, no wires needed.

```swift
import AppKit
import LCDHat

let hat = try LCDHat()
while try !hat.isPressed(.key3) {
    let color: NSColor = try hat.isPressed(.press) ? .red : .blue
    try hat.show { area in
        color.setFill()
        area.fill()
    }
}
try hat.off()
```

**Remove other parts first.** The HAT covers the whole header and shares pins with the e-paper display.

## Examples

| | |
| --- | --- |
| `swift run hello` | One line of text on the e-paper display |
| `swift run jam 1 6` | The Pectin logo fills with jam, one round with 6 pushes |
| `swift run berries` | A game for the LCD HAT. Catch the berries with the joystick |
| `swift run scan` | Lists the I²C devices that answer |

Needs macOS 15 and Swift 6.
