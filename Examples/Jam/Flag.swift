import Dispatch
import Synchronization

/// Remembers that one of these signals arrived, instead of letting it end the program.
final class Flag: Sendable {
    private let raised = Atomic(false)
    private let sources: [any DispatchSourceSignal]
    var isRaised: Bool { raised.load(ordering: .relaxed) }

    init(raisedBy signals: [Int32]) {
        sources = signals.map { number in
            signal(number, SIG_IGN)
            return DispatchSource.makeSignalSource(signal: number, queue: .global())
        }
        for source in sources {
            source.setEventHandler { [weak self] in self?.raised.store(true, ordering: .relaxed) }
            source.resume()
        }
    }
}
