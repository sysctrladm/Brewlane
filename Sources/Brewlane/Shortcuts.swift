import AppKit
import SwiftUI

enum ShortcutAction: String, CaseIterable, Identifiable {
    case search, refresh, settings, close, quit
    var id: String { rawValue }
    var title: String {
        switch self {
        case .search: return "Search packages"
        case .refresh: return "Refresh"
        case .settings: return "Settings"
        case .close: return "Close window"
        case .quit: return "Quit"
        }
    }
    var standard: LaneShortcut {
        let key: String
        switch self {
        case .search: key = "f"
        case .refresh: key = "r"
        case .settings: key = ","
        case .close: key = "w"
        case .quit: key = "q"
        }
        return LaneShortcut(key:key,modifiers:NSEvent.ModifierFlags.command.rawValue)
    }
}
struct LaneShortcut: Codable, Equatable {
    let key: String
    let modifiers: UInt
    var flags: NSEvent.ModifierFlags { .init(rawValue:modifiers) }
    var title: String {
        (flags.contains(.control) ? "⌃ " : "") +
        (flags.contains(.option) ? "⌥ " : "") +
        (flags.contains(.shift) ? "⇧ " : "") +
        (flags.contains(.command) ? "⌘ " : "") + key.uppercased()
    }
    static func capture(_ event: NSEvent) -> LaneShortcut? {
        let flags = event.modifierFlags.intersection([.command,.control,.option,.shift])
        guard !flags.intersection([.command,.control,.option]).isEmpty,
              let key = event.charactersIgnoringModifiers?.lowercased(),key.count == 1,
              let scalar = key.unicodeScalars.first, scalar.value >= 33,scalar.value <= 126 else { return nil }
        return LaneShortcut(key:key,modifiers:flags.rawValue)
    }
    var reserved: Bool {
        // Keep the existing native editing and window-management shortcuts.
        let command = NSEvent.ModifierFlags.command
        return (flags == command && ["a","c","v","x","z","h","m"].contains(key))
            || (flags == [command,.shift] && key == "z")
    }
}
