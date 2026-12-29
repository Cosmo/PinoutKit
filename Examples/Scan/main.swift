import PinoutKit

// Lists the I²C devices that answer. With "4" it looks on GPIO 4 and 5 instead of GPIO 2 and 3.
let sda = CommandLine.arguments.dropFirst().first.flatMap(Int.init)
var found = 0
for address in 0x08...0x77 {
    do {
        let device = try sda.map { try I2C(address, sda: $0, scl: $0 + 1) } ?? I2C(address)
        _ = try device.read(1)
        print("Device at 0x" + String(address, radix: 16))
        found += 1
    } catch PinoutError.noAnswer {}
}
if found == 0 { print("No I²C device answers.") }
