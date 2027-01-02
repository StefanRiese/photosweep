/// What can be done with a key while cleaning up.
public enum KeyAction: String, CaseIterable, Codable, Sendable {
    case previousPhoto, nextPhoto, selectPrevious, selectNext
    case toggle, keep, delete
    case previousStack, nextStack, keepAll, deleteAll, skip, confirm
    case zoomIn, zoomOut, wholePhoto
}

/// A key, with or without Shift.
public struct Shortcut: Codable, Hashable, Sendable {
    /// Keys that type nothing visible.
    public enum Special: String, CaseIterable, Sendable {
        case left, right, up, down, space, enter, backspace, forwardDelete, home, end, pageUp, pageDown
        case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    }

    /// The name of a special key, or one character, letters in lower case.
    public let key: String
    /// Always false for characters such as "+", where the keyboard decides whether they need Shift.
    public let shift: Bool

    public var special: Special? { Special(rawValue: key) }

    public init(_ key: Special, shift: Bool = false) {
        self.key = key.rawValue
        self.shift = shift
    }

    /// Nil for what is not one visible character.
    public init?(typed: String, shift: Bool) {
        let typed = typed.lowercased()
        guard typed.count == 1, let character = typed.first, !character.isWhitespace,
              typed.unicodeScalars.allSatisfy({ scalar in
                  switch scalar.properties.generalCategory {
                  case .control, .privateUse, .unassigned, .format, .surrogate: false
                  default: true
                  }
              }) else { return nil }
        key = typed
        self.shift = shift && character.isLetter
    }
}

/// Which key does what. No key is used twice.
public struct KeyMap: Equatable, Sendable {
    private var keys: [KeyAction: Shortcut]

    public init() { keys = Self.standard }

    private static let standard: [KeyAction: Shortcut] = [
        .previousPhoto: Shortcut(.left), .nextPhoto: Shortcut(.right),
        .selectPrevious: Shortcut(.left, shift: true), .selectNext: Shortcut(.right, shift: true),
        .toggle: Shortcut(.space), .keep: character("k"), .delete: character("x"),
        .previousStack: Shortcut(.up), .nextStack: Shortcut(.down),
        .keepAll: character("k", shift: true), .deleteAll: character("x", shift: true),
        .skip: character("s"), .confirm: Shortcut(.enter),
        .zoomIn: character("+"), .zoomOut: character("-"), .wholePhoto: character("0"),
    ]

    private static func character(_ key: String, shift: Bool = false) -> Shortcut {
        Shortcut(typed: key, shift: shift)!
    }

    /// Nil only if a later version adds an action whose key is taken already.
    public subscript(action: KeyAction) -> Shortcut? { keys[action] }

    public func action(for shortcut: Shortcut) -> KeyAction? {
        if let found = keys.first(where: { $0.value == shortcut })?.key { return found }
        // On many keyboards "+" is Shift and "=". It should zoom without Shift too.
        return shortcut.key == "=" ? action(for: Self.character("+")) : nil
    }

    /// If another action has the key, the two swap, so that none is left without one.
    public mutating func set(_ action: KeyAction, to shortcut: Shortcut) {
        let old = keys[action]
        if let other = keys.first(where: { $0.value == shortcut })?.key { keys[other] = old }
        keys[action] = shortcut
    }
}

/// Saved by name, so that other versions can still read the rest if actions are added or removed.
extension KeyMap: Codable {
    public init(from decoder: Decoder) throws {
        let saved = try decoder.singleValueContainer().decode([String: Shortcut].self)
        keys = [:]
        var used: Set<Shortcut> = []
        for action in KeyAction.allCases {
            if let key = saved[action.rawValue], used.insert(key).inserted { keys[action] = key }
        }
        for action in KeyAction.allCases where keys[action] == nil {
            if let key = Self.standard[action], used.insert(key).inserted { keys[action] = key }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: keys.map { ($0.key.rawValue, $0.value) }))
    }
}
