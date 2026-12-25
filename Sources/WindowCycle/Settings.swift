import Cocoa

enum Settings {
    static let defaults = UserDefaults.standard
    static let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl]
    static var key: Int { defaults.object(forKey: "key") as? Int ?? 50 }
    static var flags: CGEventFlags {
        CGEventFlags(rawValue: (defaults.object(forKey: "flags") as? NSNumber)?.uint64Value ?? CGEventFlags.maskCommand.rawValue)
    }
    static var label: String { defaults.string(forKey: "label") ?? "⌘ `" }
    static var includeMinimized: Bool { defaults.bool(forKey: "minimized") }
    static var exclusions: [String] { defaults.stringArray(forKey: "excluded") ?? [] }
    static func excluded(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == getpid() || exclusions.contains(app.bundleIdentifier ?? "")
    }
}
