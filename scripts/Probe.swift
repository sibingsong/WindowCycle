import Cocoa

@main
struct Probe {
    static func main() {
        guard CommandLine.arguments.count >= 2, let pid = Int32(CommandLine.arguments[1]),
              let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == "local.windowcycle.fixture",
              AXIsProcessTrusted() else { exit(2) }
        if CommandLine.arguments.contains("--cold") {
            Thread.sleep(forTimeInterval: 8.8)
        } else {
            for _ in 0..<22 {
                _ = Target.focused(app)
                Thread.sleep(forTimeInterval: 0.4)
            }
        }
        let windows = Target.list(app, includeMinimized: false)
        print("IDs",windows.map(\.id))
        guard windows.count == 2, windows.allSatisfy({ $0.element.read("AXFullScreen") == true }) else {
            print("Missing full-screen windows")
            exit(3)
        }
        for name in ["A","B"] {
            guard let w = windows.first(where: { $0.title == "WindowCycle Test " + name }) else { exit(4) }
            w.activate()
            Thread.sleep(forTimeInterval: 2)
            let actual = Target.focused(app)?.windowID
            print("expected",w.id,"focused",actual as Any)
            guard actual == w.id, windows.allSatisfy({ $0.element.read("AXFullScreen") == true }) else { exit(5) }
        }
    }
}
