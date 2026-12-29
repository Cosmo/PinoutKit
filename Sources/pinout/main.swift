import Foundation
import PinoutKit

do {
    print("Position   GPIO   State")
    for pin in try Header.pins() {
        print(String(format: "%8d   %4d   ", pin.position, pin.gpio) + pin.state.rawValue + (pin.program.map { ", " + $0 } ?? ""))
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
