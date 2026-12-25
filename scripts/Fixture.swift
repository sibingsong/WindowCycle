import Cocoa

// Independent target process. Only create and manipulate these two test windows.
class Reporter: NSObject, NSWindowDelegate {
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { print("failed", window.title) }
    func windowDidEnterFullScreen(_ note: Notification) { print("entered") }
    func windowDidExitFullScreen(_ note: Notification) { print("exited") }
}
private let reporter = Reporter()
@main
struct Fixture {
    static func main() {
        let app = NSApplication.shared
        NSWindow.allowsAutomaticWindowTabbing = false
        app.setActivationPolicy(.regular)
        let windows = ["A","B"].map { label -> NSWindow in
            let w = NSWindow(contentRect: NSRect(x: 100,y: 100,width: 680,height: 430),
                             styleMask: [.titled,.closable,.resizable], backing: .buffered,defer: false)
            w.title = "WindowCycle Test " + label
            w.delegate = reporter
            w.collectionBehavior = [.fullScreenPrimary, .fullScreenDisallowsTiling]
            w.isReleasedWhenClosed = false
            let title = NSTextField(labelWithString: w.title)
            title.font = .systemFont(ofSize: 36,weight: .medium)
            title.frame = NSRect(x: 50,y: 120,width: 600,height: 80)
            w.contentView?.addSubview(title)
            return w
        }
        app.activate(ignoringOtherApps: true)
        windows.reversed().forEach { $0.makeKeyAndOrderFront(nil) }
        for (i,w) in windows.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + Double(i)*5.0) {
                w.makeKeyAndOrderFront(nil)
                DispatchQueue.main.asyncAfter(deadline: .now()+0.6) { w.toggleFullScreen(nil) }
            }
        }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            let state = windows.map { "\($0.windowNumber):\($0.isKeyWindow):\($0.styleMask.contains(.fullScreen)):\($0.isOnActiveSpace)" }.joined(separator: " ")
            print(state)
            fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline: .now()+19) { app.terminate(nil) }
        app.run()
    }
}
