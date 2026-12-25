import Cocoa

// Some apps omit other Spaces from AXWindows. Query only accessible standard
// windows of this process, matching their IDs against WindowServer's list.
enum OtherSpaces {
    private typealias MakeElement = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private static let make = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementCreateWithRemoteToken")
        .map { unsafeBitCast($0, to: MakeElement.self) }

    static func elements(_ pid: pid_t, missing: Set<CGWindowID>) -> [AXUIElement] {
        guard AXIsProcessTrusted(), let make, !missing.isEmpty else { return [] }
        var wanted = missing
        var found = [AXUIElement]()
        let prefix = [UInt32(bitPattern: pid), 0, 0x636f636f]
        var data = prefix.withUnsafeBytes { Data($0) }
        let start = CACurrentMediaTime()
        for index in UInt64(0)..<512 {
            if wanted.isEmpty || CACurrentMediaTime()-start > 0.18 { break }
            data.count = 12
            withUnsafeBytes(of: index) { data.append(contentsOf: $0) }
            guard let element = make(data as CFData)?.takeRetainedValue() else { continue }
            AXUIElementSetMessagingTimeout(element, 0.08)
            guard element.read(kAXRoleAttribute) as String? == kAXWindowRole,
                  let id = element.windowID, wanted.remove(id) != nil else { continue }
            found.append(element)
        }
        return found
    }
}
