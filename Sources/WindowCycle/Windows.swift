import Cocoa

extension AXUIElement {
    func read<T>(_ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    func set(_ name: String, _ flag: Bool) {
        AXUIElementSetAttributeValue(self, name as CFString, flag ? kCFBooleanTrue : kCFBooleanFalse)
    }

    var windowID: CGWindowID? {
        var number: CGWindowID = 0
        guard WindowBridge.number?(self, &number) == .success, number != 0 else { return nil }
        return number
    }

    var position: CGPoint? {
        guard let value: AXValue = read(kAXPositionAttribute) else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }
}

// AX does not publicly expose the corresponding ScreenCaptureKit window ID.
enum WindowBridge {
    typealias NumberFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    static let number = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: NumberFunction.self) }
}

struct Target {
    let app: NSRunningApplication
    let element: AXUIElement
    let id: CGWindowID
    var title: String {
        let title: String = element.read(kAXTitleAttribute) ?? ""
        return title.isEmpty ? (app.localizedName ?? "窗口") + " · \(id)" : title
    }

    // Used exclusively on the serial window worker. Keep recently focused
    // objects available even after AXWindows stops reporting their Space.
    private static var recent = [Target]()

    static func focused(_ app: NSRunningApplication) -> AXUIElement? {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.15)
        guard let window: AXUIElement = root.read(kAXFocusedWindowAttribute) else { return nil }
        if let id = window.windowID, recent.first?.id != id {
            recent.removeAll { $0.id == id || $0.app.isTerminated }
            recent.insert(Target(app: app, element: window, id: id), at: 0)
            if recent.count > 128 { recent.removeLast() }
        }
        return window
    }

    static func list(_ app: NSRunningApplication, includeMinimized: Bool) -> [Target] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.25)
        var windows: [AXUIElement] = root.read(kAXWindowsAttribute) ?? []
        let info = CGWindowListCopyWindowInfo(.optionAll, 0) as? [[String:Any]] ?? []
        let ids = info.compactMap { row -> CGWindowID? in
            guard row["kCGWindowOwnerPID"] as? pid_t == app.processIdentifier,
                  row["kCGWindowLayer"] as? Int == 0,
                  let bounds = row["kCGWindowBounds"] as? [String:CGFloat],
                  (bounds["Height"] ?? 0) > 60 else { return nil }
            return row["kCGWindowNumber"] as? CGWindowID
        }
        let known = Set(windows.compactMap(\.windowID))
        var missing = Set(ids).subtracting(known)
        for target in recent where target.app == app && !known.contains(target.id) {
            if target.element.windowID == target.id,
               missing.contains(target.id) || target.element.read("AXFullScreen") == true {
                windows.append(target.element)
                missing.remove(target.id)
            }
        }
        if !missing.isEmpty {
            let children: [AXUIElement] = root.read(kAXChildrenAttribute) ?? []
            for child in children where child.read(kAXRoleAttribute) as String? == kAXWindowRole {
                if let id = child.windowID, missing.remove(id) != nil { windows.append(child) }
            }
        }
        windows += OtherSpaces.elements(app.processIdentifier, missing: missing)
        return windows.compactMap { window in
            guard window.read(kAXSubroleAttribute) as String? == kAXStandardWindowSubrole,
                  includeMinimized || window.read(kAXMinimizedAttribute) != true,
                  let id = window.windowID else { return nil }
            return Target(app: app, element: window, id: id)
        }
    }

    func activate() {
        if element.read(kAXMinimizedAttribute) == true { element.set(kAXMinimizedAttribute, false) }
        element.set(kAXMainAttribute, true)
        if !app.isActive { app.activate(options: []) }
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }
}
