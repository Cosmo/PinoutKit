import PinoutKit

/// The modules on the bus. Whatever answers takes part, also when it is plugged in later.
final class Bus {
    var motion: MotionSensor?, barometer: Barometer?, display: TextDisplay?
    private var retry = ContinuousClock.now

    /// Looks once a second for the modules that are missing. Returns true if the motion sensor is new.
    func look() throws -> Bool {
        guard ContinuousClock.now >= retry else { return false }
        retry = .now + .seconds(1)
        barometer = try barometer ?? find { try Barometer() }
        display = try display ?? find { try TextDisplay() }
        guard motion == nil else { return false }
        motion = try find { try MotionSensor() }
        return motion != nil
    }

    /// Asks a module. If it no longer answers, it counts as missing.
    func ask<Module, Value>(_ module: ReferenceWritableKeyPath<Bus, Module?>, _ question: (Module) throws -> Value?) -> Value? {
        guard let found = self[keyPath: module] else { return nil }
        do { return try question(found) } catch {
            self[keyPath: module] = nil
            return nil
        }
    }

    private func find<Module>(_ connect: () throws -> Module) throws -> Module? {
        do { return try connect() } catch let error as PinoutError {
            switch error {
            case .noAnswer, .driver: return nil
            default: throw error // the bus itself does not work
            }
        } catch is WrongChip { return nil }
    }
}
