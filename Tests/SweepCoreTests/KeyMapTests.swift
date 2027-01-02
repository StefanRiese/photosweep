import Foundation
import SweepCore
import Testing

@Suite struct KeyMapTests {
    let k = Shortcut(typed: "k", shift: false)!
    let x = Shortcut(typed: "x", shift: false)!

    @Test func everyActionHasItsOwnKey() {
        let keys = KeyAction.allCases.compactMap { KeyMap()[$0] }
        #expect(Set(keys).count == KeyAction.allCases.count)
        for action in KeyAction.allCases { #expect(KeyMap().action(for: KeyMap()[action]!) == action) }
    }

    @Test func readsTypedKeys() {
        #expect(Shortcut(typed: "K", shift: false) == k)
        #expect(Shortcut(typed: "K", shift: true) != k)
        // The same key with Shift on one keyboard and without on another.
        #expect(Shortcut(typed: "+", shift: true) == Shortcut(typed: "+", shift: false))
        #expect(Shortcut(typed: "ö", shift: true)?.shift == true)
        for other in ["", " ", "\t", "\u{1b}", "\u{7f}", "\u{F704}", "ab"] {
            #expect(Shortcut(typed: other, shift: false) == nil)
        }
    }

    @Test func aNewKeyReplacesTheOldOne() {
        var map = KeyMap()
        map.set(.delete, to: Shortcut(.backspace))
        #expect(map.action(for: Shortcut(.backspace)) == .delete)
        #expect(map.action(for: x) == nil)
        #expect(map.action(for: Shortcut(typed: "x", shift: true)!) == .deleteAll)
    }

    @Test func aUsedKeySwaps() {
        var map = KeyMap()
        map.set(.keep, to: x)
        #expect(map[.keep] == x)
        #expect(map[.delete] == k)
        map.set(.keep, to: x)
        #expect(map[.keep] == x)
        #expect(map[.delete] == k)
    }

    @Test func equalsZoomsUnlessItIsUsed() {
        let equals = Shortcut(typed: "=", shift: false)!
        var map = KeyMap()
        #expect(map.action(for: equals) == .zoomIn)
        map.set(.skip, to: equals)
        #expect(map.action(for: equals) == .skip)
    }

    @Test func isSavedAndRead() throws {
        var map = KeyMap()
        map.set(.keep, to: Shortcut(.left))
        #expect(try JSONDecoder().decode(KeyMap.self, from: JSONEncoder().encode(map)) == map)
        // From a version with other actions, and with a key used twice.
        let other = #"{"fly": {"key": "f", "shift": false}, "skip": {"key": "k", "shift": false}, "zoomIn": {"key": "k", "shift": false}}"#
        let read = try JSONDecoder().decode(KeyMap.self, from: Data(other.utf8))
        #expect(read.action(for: k) == .skip)
        #expect(read[.keep] == nil)
        #expect(read[.zoomIn] == KeyMap()[.zoomIn])
        #expect(read[.confirm] == KeyMap()[.confirm])
    }
}
