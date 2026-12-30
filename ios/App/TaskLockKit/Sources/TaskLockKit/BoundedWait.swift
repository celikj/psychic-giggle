import Foundation

@MainActor
public enum BoundedWait {
    private final class Gate {
        var continuation: CheckedContinuation<Void, Never>?

        func open() {
            continuation?.resume()
            continuation = nil
        }
    }

    public static func run(seconds: Double, _ work: @escaping @MainActor () async -> Void) async {
        let gate = Gate()
        await withCheckedContinuation { continuation in
            gate.continuation = continuation
            Task { @MainActor in
                await work()
                gate.open()
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                gate.open()
            }
        }
    }
}
