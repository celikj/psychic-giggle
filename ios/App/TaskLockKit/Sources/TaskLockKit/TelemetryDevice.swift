import Foundation

/// The kind of device the app runs on, as its web view named it to both
/// providers in its user agent. Each client says about the device what the web
/// SDK read from that string, so a device counts as the same one after the
/// move to native.
public enum TelemetryDevice: Equatable, Sendable {
    case phone
    case tablet
    /// The iPhone or iPad app running on a Mac.
    case mac

    /// What Foundation can tell on its own: a Mac, or else a phone until the app target reports a tablet.
    public static var thisProcess: TelemetryDevice {
        resolve(isTablet: false, onMac: ProcessInfo.processInfo.isiOSAppOnMac)
    }

    /// The device this process runs on. Only UIKit knows a tablet, so the app target says so.
    public static func current(isTablet: Bool) -> TelemetryDevice {
        resolve(isTablet: isTablet, onMac: ProcessInfo.processInfo.isiOSAppOnMac)
    }

    /// A Mac is a Mac whatever UIKit reports: an iPad app running on one says tablet.
    public static func resolve(isTablet: Bool, onMac: Bool) -> TelemetryDevice {
        if onMac { return .mac }
        return isTablet ? .tablet : .phone
    }

    /// The `User-Agent` both clients send: the web view's string for this
    /// device, without the OS version. Aptabase's server reads the system from
    /// it (`ipad`, `iphone`, `macintosh`). The system's own header, the app's
    /// name with `CFNetwork` and `Darwin` versions, holds none of them.
    public var userAgent: String {
        switch self {
        case .phone:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
        case .tablet:
            return "Mozilla/5.0 (iPad; CPU OS like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
        case .mac:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)"
        }
    }

    /// PostHog's `$os`, as its web SDK read it from the same string.
    public var postHogOS: String {
        self == .mac ? "Mac OS X" : "iOS"
    }

    /// PostHog's `$device_type`: what its web SDK read from the same string for a phone and a tablet. A Mac is a `Desktop`; what its web SDK said for one depended on the web view's own string (`docs/telemetry.md`).
    public var postHogDeviceType: String {
        switch self {
        case .phone: return "Mobile"
        case .tablet: return "Tablet"
        case .mac: return "Desktop"
        }
    }
}
