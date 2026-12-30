import Foundation

@MainActor
public final class AfterSheet {
    private let patience: TimeInterval
    private var isUp = false
    private var waiting: [@MainActor () -> Void] = []

    public init(patience: TimeInterval = 1.5) {
        self.patience = patience
    }

    public func opened() {
        isUp = true
    }

    public func closed() {
        isUp = false
        let work = waiting
        waiting = []
        work.forEach { $0() }
    }

    public func run(closing close: @MainActor () -> Void, _ work: @escaping @MainActor () -> Void) {
        guard isUp else {
            work()
            return
        }
        waiting.append(work)
        close()
        Task { @MainActor [weak self, patience] in
            try? await Task.sleep(for: .seconds(patience))
            guard let self, !self.waiting.isEmpty else { return }
            self.closed()
        }
    }
}
