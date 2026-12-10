import Foundation

// The web layer's `DailyAction` and `HabitAction` (src/lib/itemActions.ts) as
// the native side receives them: from the `Items` bridge (P3-02, the web
// store's daily and habit actions forwarded on iOS) and from the shared
// fixture `src/lib/__fixtures__/item-rules.json`, so both go through the same
// decoding. A member that is missing or of the wrong type, a type this build
// does not know, or an item that does not read as one: an error, so the
// caller refuses the call and nothing is stored. What is extra is ignored, as
// a newer web layer's field would be.

extension ItemRules.DailyFields: Decodable {
    /// `Omit<Daily, 'id' | 'completedDates'>`. `time` and `barcode` the form
    /// leaves out are `undefined` on the web side, which the spread writes as
    /// "no time" and "no barcode", so an absent member clears them here too.
    /// `frozenDates` is never in the form: absent keeps the stored days.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        self.init(
            title: try c.required("title"),
            emoji: try c.required("emoji"),
            targetDays: try c.required("targetDays"),
            time: try c.optional("time"),
            isLocking: try c.required("isLocking"),
            barcode: try c.optional("barcode"),
            frozenDates: try c.optional("frozenDates")
        )
    }
}

extension ItemRules.HabitFields: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        self.init(title: try c.required("title"), emoji: try c.required("emoji"), color: try c.required("color"), targetDays: try c.required("targetDays"))
    }
}

private func actionType(_ c: KeyedDecodingContainer<AnyKey>, _ what: String) throws -> String {
    guard let type = try c.optional("type", as: String.self) else {
        throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "a \(what) action needs a type")
    }
    return type
}

extension ItemRules.DailyAction: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        switch try actionType(c, "daily") {
        case "add":
            self = .add(id: try c.required("id"), fields: try c.required("daily"), source: try c.required("source"), userSet: try c.required("userSet"))
        case "edit":
            self = .edit(id: try c.required("id"), fields: try c.required("daily"))
        case "toggle":
            self = .toggle(id: try c.required("id"), today: try c.required("today"))
        case "complete":
            self = .complete(id: try c.required("id"), today: try c.required("today"))
        case "delete":
            self = .delete(id: try c.required("id"))
        case "undo_delete":
            self = .undoDelete(try c.required("daily", as: Daily.self))
        case "apply_freeze":
            self = .applyFreeze(id: try c.required("id"), date: try c.required("date"))
        default:
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "not a daily action this build knows")
        }
    }
}

extension ItemRules.HabitAction: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        switch try actionType(c, "habit") {
        case "add":
            self = .add(id: try c.required("id"), fields: try c.required("habit"))
        case "edit":
            self = .edit(id: try c.required("id"), fields: try c.required("habit"))
        case "toggle":
            self = .toggle(id: try c.required("id"), date: try c.required("date"))
        case "delete":
            self = .delete(id: try c.required("id"))
        case "undo_delete":
            self = .undoDelete(try c.required("habit", as: Habit.self))
        case "apply_freeze":
            self = .applyFreeze(id: try c.required("id"), date: try c.required("date"))
        default:
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "not a habit action this build knows")
        }
    }
}
