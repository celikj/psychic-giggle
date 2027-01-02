import Foundation

struct ShieldSnapshot: Decodable {
    static let storageKey = "tasklock.shieldState"
    static let supportedVersion = 1

    struct Item: Decodable {
        let title: String?
        let from: String?
        let id: String?
        let proof: Bool?
    }

    struct Day: Decodable {
        let items: [Item]?
        let streak: Int?
    }

    struct Schedule: Decodable {
        let label: String?
        let start: String?
        let end: String?
        let days: [Int]?
    }

    struct Window: Decodable {
        let from: Double?
        let to: Double?
    }

    struct Style: Decodable {
        let theme: String?
        let message: String?
    }

    let v: Int?
    let writtenAt: String?
    let days: [String: Day]?
    let focusEndsAt: Double?
    let schedules: [Schedule]?
    let events: [Window]?
    let strict: Bool?
    let style: Style?
    let hat: String?

    static func decode(_ data: Data) -> ShieldSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(ShieldSnapshot.self, from: data) else { return nil }
        guard let version = snapshot.v, version >= 1, version <= supportedVersion else { return nil }
        return snapshot
    }
}

extension TaskLockShared {
    static func loadShieldSnapshot() -> ShieldSnapshot? {
        guard let data = defaults?.data(forKey: ShieldSnapshot.storageKey) else { return nil }
        return ShieldSnapshot.decode(data)
    }

    @discardableResult
    static func saveShieldSnapshot(json: String) -> Bool {
        let data = Data(json.utf8)
        guard ShieldSnapshot.decode(data) != nil, let store = defaults else { return false }
        store.set(data, forKey: ShieldSnapshot.storageKey)
        return true
    }
}
