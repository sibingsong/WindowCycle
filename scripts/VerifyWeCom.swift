import Cocoa

// Run explicitly with two independent full-screen WeCom windows.
// This test sends only the default switching shortcut and Escape.
@main
struct VerifyWeCom {
    static func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    static func main() {
        let runners = NSRunningApplication.runningApplications(withBundleIdentifier: "local.windowcycle.app")
        guard AXIsProcessTrusted(), runners.count == 1, let runner = runners.first,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.tencent.WeWorkMac").first,
              let source = CGEventSource(stateID: .privateState) else { exit(2) }
        let previous = NSWorkspace.shared.frontmostApplication
        app.activate(options: [])
        pause(1.6)
        let windows = Target.list(app, includeMinimized: false)
        guard app.isActive, windows.count == 2,
              windows.allSatisfy({ $0.element.read("AXFullScreen") == true }) else { exit(3) }
        print("WeCom", windows.map(\.id), "WindowCycle",runner.processIdentifier)

        func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
            let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
            e.flags = flags
            e.post(tap: .cghidEventTap)
        }

        for mode in ["quick","reverse","cancel","hold","quick"] {
            guard app.isActive, let before = Target.focused(app)?.windowID else { exit(4) }
            let reverse = mode == "reverse"
            let flags: CGEventFlags = reverse ? [.maskCommand,.maskShift] : .maskCommand
            key(55,true,.maskCommand)
            if reverse { key(56,true,flags) }
            key(50,true,flags)
            key(50,false,flags)
            pause(mode == "quick" ? 0.06 : 0.6)
            let rows = CGWindowListCopyWindowInfo(.optionOnScreenOnly,0) as? [[String:Any]] ?? []
            let shown = rows.contains { $0["kCGWindowOwnerPID"] as? pid_t == runner.processIdentifier }
            if mode == "cancel" && shown && app.isActive {
                key(53,true,flags)
                key(53,false,flags)
                pause(0.1)
            }
            if reverse { key(56,false,.maskCommand) }
            key(55,false,[])
            pause(1.6)
            let after = Target.focused(app)?.windowID
            print(mode, before, after as Any, "overlay", shown)
            guard app.isActive, let after, windows.contains(where: { $0.id == after }),
                  (after == before) == (mode == "cancel"), shown == (mode != "quick"),
                  windows.allSatisfy({ $0.element.read("AXFullScreen") == true }) else { exit(5) }
        }
        if previous != app { previous?.activate(options: []) }
    }
}
