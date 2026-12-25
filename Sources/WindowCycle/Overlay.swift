import Cocoa
import ScreenCaptureKit

@MainActor
final class Overlay {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                backing: .buffered, defer: false)
    private var pictures: Task<Void,Never>?
    private var visibleIDs: [CGWindowID] = []
    private var cards = [NSView]()

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
    }

    func hide() {
        pictures?.cancel()
        visibleIDs = []
        cards = []
        panel.orderOut(nil)
        panel.contentView = nil
    }

    func present(_ targets: [Target], index: Int, screen: NSScreen) {
        let area = screen.visibleFrame
        let count = min(targets.count, max(1, Int((area.width-50)/210)))
        let start = min(max(0,index-count/2), targets.count-count)
        let page = Array(targets[start..<(start+count)])
        if visibleIDs != page.map(\.id) {
            hide()
            visibleIDs = page.map(\.id)
            let size = NSSize(width: 24+CGFloat(count)*210, height: 186)
            let glass = NSVisualEffectView(frame: NSRect(origin: .zero,size: size))
            glass.material = .hudWindow
            glass.state = .active
            glass.wantsLayer = true
            glass.layer?.cornerRadius = 24
            glass.layer?.masksToBounds = true
            panel.setFrame(NSRect(x: area.midX-size.width/2, y: area.midY-size.height/2,
                                  width: size.width, height: size.height), display: false)
            panel.contentView = glass
            var images = [CGWindowID:NSImageView]()
            for (i,target) in page.enumerated() {
                let card = NSView(frame: NSRect(x: 15+CGFloat(i)*210,y: 14,width: 204,height: 158))
                card.wantsLayer = true
                card.layer?.cornerRadius = 14
                let image = NSImageView(frame: NSRect(x: 10,y: 37,width: 184,height: 111))
                image.imageScaling = .scaleProportionallyUpOrDown
                image.image = target.app.icon
                let title = NSTextField(labelWithString: target.title)
                title.frame = NSRect(x: 8,y: 10,width: 188,height: 20)
                title.alignment = .center
                title.lineBreakMode = .byTruncatingMiddle
                card.addSubview(image)
                card.addSubview(title)
                glass.addSubview(card)
                cards.append(card)
                images[target.id] = image
            }
            if CGPreflightScreenCaptureAccess() {
                pictures = Task {
                    guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
                    for window in content.windows {
                        guard !Task.isCancelled else { return }
                        guard let view = images[window.windowID], window.frame.width > 0 else { continue }
                        let config = SCStreamConfiguration()
                        config.width = 400
                        config.height = max(2,min(800,Int(400*window.frame.height/window.frame.width)))
                        config.showsCursor = false
                        let filter = SCContentFilter(desktopIndependentWindow: window)
                        if let cg = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
                           !Task.isCancelled {
                            view.image = NSImage(cgImage: cg, size: .zero)
                        }
                    }
                }
            }
        }
        for (i,card) in cards.enumerated() {
            card.layer?.borderColor = NSColor.controlAccentColor.cgColor
            card.layer?.borderWidth = i+start == index ? 3 : 0
            card.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(i+start == index ? 0.19 : 0).cgColor
        }
        panel.orderFrontRegardless()
    }
}
