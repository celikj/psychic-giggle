import Foundation

extension ItemRules.DailyFields: Decodable {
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
