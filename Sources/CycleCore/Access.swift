import ApplicationServices

public struct WindowAccess {
    private let global: () -> Bool
    private let specific: ((String) -> Bool)?

    init(global: @escaping () -> Bool, specific: ((String) -> Bool)?) {
        self.global = global
        self.specific = specific
    }

    public func allows(_ bundleID: String?) -> Bool {
        // On 27.3 general trust can mean that just one unrelated app is allowed.
        guard let specific else { return global() }
        guard let bundleID, !bundleID.isEmpty else { return false }
        return specific(bundleID)
    }

    public static var system: WindowAccess {
        if #available(macOS 27.3, *) {
            return WindowAccess(global: AXIsProcessTrusted, specific: { bundleID in
                let options = [kAXTrustedCheckOptionTargetBundleIdentifier as String: bundleID]
                return AXIsProcessTrustedWithOptions(options as CFDictionary)
            })
        }
        return WindowAccess(global: AXIsProcessTrusted, specific: nil)
    }
}
