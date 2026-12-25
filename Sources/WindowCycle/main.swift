import CycleCore
import Cocoa
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let switcher = Switcher()
    private var item: NSStatusItem!
    private var timer: Timer?
    private var recording: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "WindowCycle")
            ?? NSImage(systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: "WindowCycle")
        item.button?.toolTip = "WindowCycle"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        switcher.start()
        if !AXIsProcessTrusted() {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "允许 WindowCycle 切换窗口"
            alert.informativeText = "在系统设置的“隐私与安全性 → 辅助功能”中启用 WindowCycle。授权后，按 ⌘ 加反引号切换窗口。缩略图权限可稍后从菜单栏开启。"
            alert.addButton(withTitle: "打开辅助功能设置")
            alert.addButton(withTitle: "稍后")
            if alert.runModal() == .alertFirstButtonReturn { accessibility() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.switcher.start()
                self?.switcher.sample()
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, checked: Bool = false) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.state = checked ? .on : .off
        }
        if let app = NSWorkspace.shared.frontmostApplication, Settings.excluded(app) {
            add("WindowCycle  ·  当前应用已暂停切换")
        } else if !WindowAccess.system.allows(NSWorkspace.shared.frontmostApplication?.bundleIdentifier) {
            add("WindowCycle  ·  当前应用未授权")
            add("管理辅助功能权限…", #selector(accessibility))
        } else {
            add(switcher.enabled ? "WindowCycle  ·  已启用" : "WindowCycle  ·  快捷键未生效")
            if !switcher.enabled { add("检查输入监控权限…", #selector(input)) }
        }
        if CGPreflightScreenCaptureAccess() { add("窗口预览已授权") }
        else { add("开启窗口缩略图…", #selector(previews)) }
        menu.addItem(.separator())
        add("更改快捷键…       " + Settings.label, #selector(shortcut))
        add("恢复默认快捷键", #selector(reset))
        add("包含最小化窗口", #selector(minimized), checked: Settings.includeMinimized)
        add("登录时启动", #selector(login), checked: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("排除应用…", #selector(exclude))
        for id in Settings.exclusions {
            add("取消排除  " + id, #selector(remove(_:)))
            menu.items.last?.representedObject = id
        }
        menu.addItem(.separator())
        add("退出 WindowCycle", #selector(quit))
    }

    private func privacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func accessibility() {
        privacy("Accessibility")
    }
    @objc private func input() { privacy("ListenEvent") }
    @objc private func previews() {
        if !CGRequestScreenCaptureAccess() { privacy("ScreenCapture") }
    }
    @objc private func minimized() { Settings.defaults.set(!Settings.includeMinimized, forKey: "minimized") }
    @objc private func reset() {
        for key in ["key","flags","label"] { Settings.defaults.removeObject(forKey: key) }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func login() {
        do {
            let service = SMAppService.mainApp
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch { NSAlert(error: error).runModal() }
    }

    @objc private func exclude() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "排除"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        Settings.defaults.set(Array(Set(Settings.exclusions + [id])).sorted(), forKey: "excluded")
    }
    @objc private func remove(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Settings.defaults.set(Settings.exclusions.filter { $0 != id }, forKey: "excluded")
    }

    @objc private func shortcut() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "按下新的快捷键"
        alert.informativeText = "按住 ⌘、⌥ 或 ⌃，再按一个字符键。Shift 保留给反向切换。"
        alert.addButton(withTitle: "取消")
        recording = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { NSApp.abortModal(); return nil }
            let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)).intersection(Settings.modifiers)
            guard !flags.isEmpty, !event.modifierFlags.contains(.shift),
                  let text = event.charactersIgnoringModifiers, text.count == 1,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty else { return event }
            let label = (flags.contains(.maskControl) ? "⌃" : "") + (flags.contains(.maskAlternate) ? "⌥" : "")
                + (flags.contains(.maskCommand) ? "⌘" : "") + " " + text.uppercased()
            Settings.defaults.set(Int(event.keyCode), forKey: "key")
            Settings.defaults.set(NSNumber(value: flags.rawValue), forKey: "flags")
            Settings.defaults.set(label, forKey: "label")
            NSApp.abortModal()
            return nil
        }
        alert.runModal()
        if let recording { NSEvent.removeMonitor(recording) }
        recording = nil
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
