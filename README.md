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
| `PWM(18, hertz: 1000)` | `set(0.25)` for a quarter of the time, `set(.microseconds(1500))` for a servo. GPIO 12, 13, 18 and 19 |
| `ClockOutput(4, hertz: 1_000_000)` | Gives a steady clock to another chip. `set(hertz:)` changes it, `hertz` is the exact rate. GPIO 4, 5, 6, 18, 20 and 21 |
| `Input(23, pull: .up)` | `isHigh()`, `wait(for:timeout:)`, `changes(timeout:)` with the time of each |
| `SPI(.ce0, speed: 1_000_000)` | `transfer(_:)` sends and receives, `write(_:)` sends any amount |
| `SPI(chipSelect: 18, speed: 1_000_000)` | The same on GPIO 19 to 21, with any other free pin as chip select. Nothing to turn on in `config.txt` |
| `I2C(0x77)` | `read(_:from:)`, `read(_:)`, `write(_:)` |
| `I2C(0x77, sda: 4, scl: 5)` | The same on other pins, for example for a second device with the same address. GPIO 4 and 5, 6 and 7, 12 and 13, or 22 and 23 |

Waiting blocks its thread, so keep it off the main thread in an app with windows.

**Disconnect power before you change wires.** Pins work with 3.3 V. Never connect 5 V to a GPIO, and give every LED a resistor. The [Pectin guide](https://github.com/Cosmo/pectin/blob/main/docs/header.md) shows how to turn on I²C and SPI.

## Examples

PinoutKit contains only the header itself: pins, PWM, clocks, SPI and I²C. Code for a certain display or sensor is in [Examples](Examples), ready to copy into your project.

### Three demos for a starter kit

They use parts from the [Freenove Complete Starter Kit](Examples/Freenove-Kit.md) and different pins, so all three can stay connected.

| | | |
| --- | --- | --- |
| `swift run simon` | Pins | Watch the lights and repeat them with the buttons. [Wiring](Examples/Wiring/1-simon.png) |
| `swift run tilt` | I²C | A Raspberry Pi on the screen moves like the modules in your hand. An MPU6050 turns it, a BMP180 lifts it and an LCD1602 shows the numbers. Wiring: [1](Examples/Wiring/2-tilt-1.png), [2](Examples/Wiring/2-tilt-2.png), [3](Examples/Wiring/2-tilt-3.png) |
| `swift run card` | SPI | Your card gets a welcome, others are refused, with an RC522. [Wiring](Examples/Wiring/3-card.png) |

Add `check` to test the wires first, for example `swift run simon check`.

### Displays

| | |
| --- | --- |
| `swift run hello` | One line of text on the e-paper display |
| `swift run jam 1 6` | The Pectin logo fills with jam, one round with 6 pushes |
| `swift run berries` | Catch the berries with the joystick of the LCD HAT |

**Connect only one of these displays, and remove it before the demos above.** They share pins.

`berries` is for Waveshare's 1.44 inch LCD HAT with the ST7735S. Plug it on, no wires needed. `hello` and `jam` are for the first version of Waveshare's 2.9 inch black and white e-paper module:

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

Measured on a Raspberry Pi 5 with `jam`. Do not animate all day. The maker expects the display to last about a million refreshes.

### Your I²C devices

`swift run scan` lists the I²C devices that answer.

Needs macOS 15 and Swift 6.
