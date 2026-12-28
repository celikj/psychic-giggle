import Foundation

public enum TelemetryDevice: Equatable, Sendable {
    case phone
    case tablet
    case mac

    public static var thisProcess: TelemetryDevice {
        resolve(isTablet: false, onMac: ProcessInfo.processInfo.isiOSAppOnMac)
    }

    public static func current(isTablet: Bool) -> TelemetryDevice {
        resolve(isTablet: isTablet, onMac: ProcessInfo.processInfo.isiOSAppOnMac)
    }

    public static func resolve(isTablet: Bool, onMac: Bool) -> TelemetryDevice {
        if onMac { return .mac }
        return isTablet ? .tablet : .phone
    }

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

    public var postHogOS: String {
        self == .mac ? "Mac OS X" : "iOS"
    }

    public var postHogDeviceType: String {
        switch self {
        case .phone: return "Mobile"
        case .tablet: return "Tablet"
        case .mac: return "Desktop"
        }
    }
}
