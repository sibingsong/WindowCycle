import Cocoa
import CycleCore

@MainActor private final class Selection {
    let app: NSRunningApplication
    var screen: NSScreen
    var steps: [Bool]
    var targets = [CGWindowID:Target]()
    var cycle: Cycle<CGWindowID>?
    var show = false
    var released = false
    init(_ app: NSRunningApplication, _ screen: NSScreen, _ reverse: Bool) {
        self.app = app
        self.screen = screen
        steps = [reverse]
    }
}

@MainActor
final class Switcher {
    private let keys = HotKeys()
    private var releaseTimer: Timer?
    private var observer: NSObjectProtocol?
    private var tap: CFMachPort?
    private var selection: Selection?
    private let worker = DispatchQueue(label: "local.windowcycle.windows", qos: .userInitiated)
    private var recency = Recency<CGWindowID>()
    private let overlay = Overlay()
    private var sampling = false
    private var swallowed = Set<Int>()
    var enabled: Bool { keys.registered || (tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false) }

    init() {
        keys.pressed = { [weak self] reverse in
            guard let self, self.begin(reverse: reverse), self.releaseTimer == nil else { return }
            self.keys.trackEscape(true)
            let timer = Timer(timeInterval: 0.016, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    if !CGEventSource.flagsState(.combinedSessionState).contains(Settings.flags) {
                        self?.release()
                    }
                }
            }
            self.releaseTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        keys.cancelled = { [weak self] in self?.cancel() }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.cancel()
                self?.start()
            }
        }
    }

    private func stopTracking() {
        releaseTimer?.invalidate()
        releaseTimer = nil
        keys.trackEscape(false)
    }

    private func release() {
        stopTracking()
        guard let session = selection else { return }
        session.released = true
        if session.cycle != nil { commit(session) }
    }

    private func canSwitch(_ app: NSRunningApplication) -> Bool {
        !Settings.excluded(app) && WindowAccess.system.allows(app.bundleIdentifier)
    }

    func start() {
        let active = NSWorkspace.shared.frontmostApplication.map(canSwitch) == true
        if !active && selection != nil { cancel() }
        keys.configure(active: active)
        if keys.registered || !active {
            if let tap { CFMachPortInvalidate(tap); self.tap = nil }
            return
        }
        guard tap == nil else { return }
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(UInt64(0)) { $0 | (1 << $1.rawValue) }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                let owner = Unmanaged<Switcher>.fromOpaque(context!).takeUnretainedValue()
                return owner.handle(type,event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        if let tap {
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil,tap,0), .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    func sample() {
        guard enabled, !sampling, selection == nil, let app = NSWorkspace.shared.frontmostApplication,
              canSwitch(app) else { return }
        sampling = true
        worker.async {
            let id = WindowAccess.system.allows(app.bundleIdentifier) ? Target.focused(app)?.windowID : nil
            DispatchQueue.main.async {
                self.sampling = false
                if let id, self.selection == nil, app.isActive { self.recency.focus(id) }
            }
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancel()
            swallowed.removeAll()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        if type == .flagsChanged {
            if selection != nil, !event.flags.contains(Settings.flags) {
                release()
            }
            return false
        }
        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        if type == .keyUp { return swallowed.remove(key) != nil }
        if key == 53 && selection != nil {
            cancel()
            swallowed.insert(key)
            return true
        }
        guard key == Settings.key, event.flags.intersection(Settings.modifiers) == Settings.flags,
              begin(reverse: event.flags.contains(.maskShift)) else { return false }
        swallowed.insert(key)
        return true
    }

    private func begin(reverse: Bool) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, canSwitch(app),
              let screen = NSScreen.main ?? NSScreen.screens.first else { return false }
        if let session = selection, session.app == app, !session.released {
            if session.cycle == nil { session.steps.append(reverse) }
            else {
                session.cycle?.advance(reverse: reverse)
                if session.show { display(session) }
            }
        } else {
            cancel()
            let session = Selection(app, screen, reverse)
            selection = session
            DispatchQueue.main.asyncAfter(deadline: .now()+0.2) {
                guard self.selection === session, !session.released else { return }
                session.show = true
                self.display(session)
            }
            load(session)
        }
        return true
    }

    private func load(_ session: Selection) {
        let app = session.app
        let history = recency.history
        let minimized = Settings.includeMinimized
        worker.async {
            guard WindowAccess.system.allows(app.bundleIdentifier) else {
                DispatchQueue.main.async { if self.selection === session { self.cancel() } }
                return
            }
            let focused = Target.focused(app)
            let current = focused?.windowID
            let position = focused?.position
            var apps = [app]
            if let bundle = app.bundleIdentifier {
                apps += NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                    .filter { $0.processIdentifier != app.processIdentifier }
            }
            let targets = apps.flatMap { Target.list($0, includeMinimized: minimized) }
            DispatchQueue.main.async {
                guard self.selection === session else { return }
                guard app.isActive, let current,
                      var cycle = Cycle(targets.map(\.id), current: current, history: history,
                                        reverse: session.steps[0]) else { self.cancel(); return }
                for step in session.steps.dropFirst() { cycle.advance(reverse: step) }
                session.cycle = cycle
                session.targets = Dictionary(targets.map { ($0.id,$0) }, uniquingKeysWith: { old,_ in old })
                if let position, let primary = NSScreen.screens.first {
                    let point = NSPoint(x: position.x+10, y: primary.frame.maxY-position.y-10)
                    session.screen = NSScreen.screens.first { $0.frame.contains(point) } ?? session.screen
                }
                if session.released { self.commit(session) }
                else if session.show { self.display(session) }
            }
        }
    }

    private func display(_ session: Selection) {
        guard let cycle = session.cycle, session.app.isActive, canSwitch(session.app) else { return }
        overlay.present(cycle.order.compactMap { session.targets[$0] }, index: cycle.index, screen: session.screen)
    }

    private func cancel() {
        stopTracking()
        selection = nil
        overlay.hide()
    }

    private func commit(_ session: Selection) {
        cancel()
        guard session.app.isActive, let cycle = session.cycle, cycle.index != 0,
              let target = session.targets[cycle.target] else { return }
        recency.focus(cycle.order[0])
        let source = session.app
        worker.async {
            guard source.isActive, WindowAccess.system.allows(target.app.bundleIdentifier),
                  target.element.windowID == target.id else { return }
            target.activate()
        }
    }
}
