import PinoutKit

// Lists the I²C devices that answer.
var found = 0
for address in 0x08...0x77 {
    do {
        _ = try I2C(address).read(1)
        print("Device at 0x" + String(address, radix: 16))
        found += 1
    } catch PinoutError.noAnswer {}
}
if found == 0 { print("No I²C device answers.") }
