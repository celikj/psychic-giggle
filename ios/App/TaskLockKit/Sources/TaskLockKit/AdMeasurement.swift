import Foundation

public enum AdConversion: String, CaseIterable, Codable, Sendable {
    case install
    case setupFinished = "setup_finished"
    case trialStarted = "trial_started"
    case purchase

    public enum Coarse: String, Sendable {
        case low, medium, high
    }

    public var postbackValue: Int {
        switch self {
        case .install: return 0
        case .setupFinished: return 1
        case .trialStarted: return 2
        case .purchase: return 3
        }
    }

    public var coarse: Coarse {
        switch self {
        case .install, .setupFinished: return .low
        case .trialStarted: return .medium
        case .purchase: return .high
        }
    }
}

public struct AdDevice: Equatable, Sendable {
    public static let noAdvertisingId = "00000000-0000-0000-0000-000000000000"

    public let advertisingId: String
    public let vendorId: String

    public init?(advertisingId: String?, vendorId: String?) {
        guard let advertisingId, let vendorId, !advertisingId.isEmpty, !vendorId.isEmpty, advertisingId != Self.noAdvertisingId else { return nil }
        self.advertisingId = advertisingId
        self.vendorId = vendorId
    }
}

public struct AdPurchase: Codable, Equatable, Sendable {
    public let productId: String
    public let price: String
    public let currency: String

    public init?(productId: String, price: Decimal, currency: String?, sandbox: Bool) {
        guard !sandbox, !productId.isEmpty, price > 0, let currency,
              currency.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil else { return nil }
        self.productId = productId
        self.price = "\(price)"
        self.currency = currency
    }
}

public struct AdPartnerClient: Sendable {
    public static let endpoint = URL(string: "https://track.tenjin.com/v0/event")!
    public static let purchaseEndpoint = URL(string: "https://track.tenjin.com/v0/purchase")!
    public static let allowedFields: Set<String> = [
        "api_key", "analytics_installation_id", "advertising_id", "developer_device_id",
        "bundle_id", "platform", "os_version", "sdk_version", "event", "tracking_status",
        "product_id", "price", "currency", "quantity",
    ]

    private static let trackingAllowed = "3"

    private let sdkKey: String
    private let bundleId: String
    private let osVersion: String
    private let transport: MessagingTransport

    public init?(sdkKey: String?, bundleId: String?, osVersion: String, transport: MessagingTransport) {
        guard let sdkKey, Self.isUsableKey(sdkKey), let bundleId, !bundleId.isEmpty else { return nil }
        self.sdkKey = sdkKey
        self.bundleId = bundleId
        self.osVersion = osVersion
        self.transport = transport
    }

    public static func isUsableKey(_ key: String) -> Bool {
        key.range(of: #"^[A-Za-z0-9]{16,64}$"#, options: .regularExpression) != nil
    }

    func fields(for conversion: AdConversion, purchase: AdPurchase?, installationId: String, device: AdDevice) -> [String: String] {
        var fields = [
            "api_key": sdkKey,
            "analytics_installation_id": installationId,
            "advertising_id": device.advertisingId,
            "developer_device_id": device.vendorId,
            "bundle_id": bundleId,
            "platform": "ios",
            "os_version": osVersion,
            "sdk_version": "server",
        ]
        if conversion != .install { fields["tracking_status"] = Self.trackingAllowed }
        if let purchase {
            fields["product_id"] = purchase.productId
            fields["price"] = purchase.price
            fields["currency"] = purchase.currency
            fields["quantity"] = "1"
        } else if conversion != .install {
            fields["event"] = conversion.rawValue
        }
        return fields
    }

    func send(_ conversion: AdConversion, purchase bought: AdPurchase?, installationId: String, device: AdDevice) async -> Bool {
        let purchase = conversion == .purchase ? bought : nil
        var form = URLComponents()
        form.queryItems = fields(for: conversion, purchase: purchase, installationId: installationId, device: device)
            .filter { Self.allowedFields.contains($0.key) }
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: purchase == nil ? Self.endpoint : Self.purchaseEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedQuery.map { Data($0.utf8) }
        guard let reply = await transport.send(request), reply.accepted else { return false }
        let answer = (try? JSONSerialization.jsonObject(with: reply.body)) as? [String: Any]
        return (answer?["code"] as? Int ?? 200) == 200
    }
}

@MainActor
public final class AdMeasurement {
    public enum Permission: Equatable, Sendable {
        case undecided, allowed, refused
    }

    struct Record: Codable, Equatable {
        var newcomer: Bool
        var installationId: String
        var reached: [AdConversion] = []
        var posted: AdConversion?
        var sent: [AdConversion] = []
        var bought: AdPurchase?
    }

    public static let defaultsKey = "tasklock.ads.record"
    public static let askWithinDays = 7

    private let partner: AdPartnerClient
    private let defaults: UserDefaults
    private let store: PersistedStore
    private let permission: @MainActor () -> Permission
    private let device: @MainActor () -> AdDevice?
    private let postback: @MainActor (AdConversion) async -> Bool
    private let now: @MainActor () -> Date
    private var delivering = false
    private var deliverAgain = false

    public init(
        partner: AdPartnerClient,
        defaults: UserDefaults,
        store: PersistedStore,
        permission: @escaping @MainActor () -> Permission,
        device: @escaping @MainActor () -> AdDevice?,
        postback: @escaping @MainActor (AdConversion) async -> Bool,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.partner = partner
        self.defaults = defaults
        self.store = store
        self.permission = permission
        self.device = device
        self.postback = postback
        self.now = now
    }

    var record: Record? {
        defaults.data(forKey: Self.defaultsKey).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    private func change(_ edit: (inout Record) -> Void) {
        guard var next = record else { return }
        edit(&next)
        save(next)
    }

    private func save(_ record: Record) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    public func launched() async {
        if record == nil {
            let id = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
            save(Record(newcomer: daysSinceInstall == 0, installationId: id))
        }
        await reached(.install)
    }

    public func reached(_ conversion: AdConversion, buying purchase: AdPurchase? = nil) async {
        guard let record, record.newcomer else { return }
        if let purchase, !record.reached.contains(.purchase) {
            change { $0.bought = purchase }
        }
        if !record.reached.contains(conversion) {
            change { $0.reached.append(conversion) }
        }
        await deliver()
    }

    public func trialBecamePaid() async {
        guard let record, record.reached.contains(.trialStarted), !record.reached.contains(.purchase) else { return }
        await reached(.purchase)
    }

    public var wantsToAsk: Bool {
        guard let record, record.newcomer, permission() == .undecided, let days = daysSinceInstall else { return false }
        return (0...Self.askWithinDays).contains(days)
    }

    public func deliver() async {
        guard !delivering else {
            deliverAgain = true
            return
        }
        delivering = true
        defer { delivering = false }
        repeat {
            deliverAgain = false
            await updatePostback()
            await tellPartner()
        } while deliverAgain
    }

    private func updatePostback() async {
        guard let record, let furthest = record.reached.max(by: { $0.postbackValue < $1.postbackValue }) else { return }
        if let posted = record.posted, posted.postbackValue >= furthest.postbackValue { return }
        guard await postback(furthest) else { return }
        change { $0.posted = furthest }
    }

    private func tellPartner() async {
        for conversion in AdConversion.allCases {
            guard permission() == .allowed, let device = device(), let record else { return }
            guard record.reached.contains(conversion), !record.sent.contains(conversion) else { continue }
            guard await partner.send(conversion, purchase: record.bought, installationId: record.installationId, device: device) else { return }
            change { $0.sent.append(conversion) }
        }
    }

    private var daysSinceInstall: Int? {
        guard let day = store.value(String.self, for: .installDate), TelemetryBuckets.isDayKey(day) else { return nil }
        return TelemetryBuckets.daysBetween(from: day, to: TelemetryBuckets.localDay(now()))
    }
}
