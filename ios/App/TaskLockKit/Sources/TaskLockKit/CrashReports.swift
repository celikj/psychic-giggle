import Foundation
import MetricKit

/// Crashes, from iOS's own reports (roadmap P3-29). MetricKit hands a crash over
/// at a later launch, so no crash SDK is needed. Only the kind of crash and the
/// build it happened in are sent: never the call stack, the termination text or
/// anything else of the report.
public final class CrashReports: NSObject, MXMetricManagerSubscriber {
    /// Kept for the life of the process: MetricKit does not hold its subscribers.
    public static let shared = CrashReports()

    /// At most this many crashes of one delivery are sent, so a crash loop can't flood the events.
    static let maxPerDelivery = 10

    private var started = false

    /// Starts listening. Once per process, from the main thread.
    public func start() {
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
    }

    /// Called by MetricKit on a thread of its own.
    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }.prefix(Self.maxPerDelivery).map {
            Self.props(signal: $0.signal?.intValue, termination: $0.terminationReason, build: $0.metaData.applicationBuildVersion)
        }
        guard !crashes.isEmpty else { return }
        DispatchQueue.main.async {
            for props in crashes { Telemetry.shared.track(.appCrashed, props) }
        }
    }

    /// The event's properties, from the three facts read off a report.
    public static func props(signal: Int?, termination: String?, build: String) -> [String: TelemetryProp?] {
        ["kind": .string(kind(signal: signal, termination: termination)), "crashed_build": .string(buildLabel(build))]
    }

    /// The crash as one of a fixed set of words. The termination text is only searched for the watchdog's code, never passed on.
    static func kind(signal: Int?, termination: String?) -> String {
        // 0x8BADF00D, in hexadecimal or as the decimal number.
        if let text = termination?.lowercased(), text.contains("8badf00d") || text.contains("2343432205") { return "watchdog" }
        switch signal {
        case 4: return "sigill"
        case 5: return "sigtrap"
        case 6: return "sigabrt"
        case 9: return "sigkill"
        case 10: return "sigbus"
        case 11: return "sigsegv"
        default: return "other"
        }
    }

    /// A build number (`28`, `1.2`) as it is, anything else as `unknown`.
    static func buildLabel(_ build: String) -> String {
        let plain = !build.isEmpty && build.count <= 12 && build.allSatisfy { ("0"..."9").contains($0) || $0 == "." }
        return plain ? build : "unknown"
    }
}
