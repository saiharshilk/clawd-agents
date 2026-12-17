import AppKit
import SpriteKit
import Combine

/// Borderless, non-activating, click-through panel that never takes focus.
final class HomePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class FirstMouseSKView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the desktop-level window that holds the agent column and all drag effects.
final class HomeWindowController {
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    static let raisedLevel = NSWindow.Level.floating

    let panel: HomePanel
    let skView: FirstMouseSKView
    let scene: HomeScene
    let popup = PopupController()
    let roam = RoamController()
    /// Estimated Dock bar in scene coordinates (nil when hidden or on the side).
    private(set) var dockRect: CGRect?
    private var nextExplore = Date().addingTimeInterval(.random(in: 45...90))
    private var exploreTimer: Timer?

    private var pollTimer: Timer?
    private var hoverAgent: AgentID?
    private var hoverSince: Date?
    private var outsideSince: Date?
    private var hotkeyRaised = false
    private var clickMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []
    private var active = false
    private var columnArea: CGRect = .zero

    init() {
        panel = HomePanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = Self.desktopLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false

        skView = FirstMouseSKView(frame: panel.contentView!.bounds)
        skView.allowsTransparency = true
        skView.autoresizingMask = [.width, .height]
        skView.preferredFramesPerSecond = 20
        skView.ignoresSiblingOrder = true
        panel.contentView = skView

        scene = HomeScene(size: CGSize(width: 100, height: 100))
        scene.controller = self

        popup.onClose = { [weak self] in self?.outsideSince = nil }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.relayout() }
        SessionManager.shared.$sessions
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.scene.applySessions() } }
            .store(in: &cancellables)
        SettingsStore.shared.$data
            .map(\.visible).removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in DispatchQueue.main.async { visible ? self?.show() : self?.hide() } }
            .store(in: &cancellables)
        SettingsStore.shared.$data
            .map { d in d.order.filter { id in !d.disabled.contains(id) } }.removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.relayout(animated: true) } }
            .store(in: &cancellables)
    }

    // MARK: Screen

    static var builtInScreen: NSScreen? {
        NSScreen.screens.first { s in
            guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            return CGDisplayIsBuiltin(CGDirectDisplayID(n.uint32Value)) != 0
        }
    }

    func show() {
        guard SettingsStore.shared.data.visible else { return }
        relayout()
        if skView.scene == nil { skView.presentScene(scene) }
        panel.orderFrontRegardless()
        scene.applySessions()
        if exploreTimer == nil {
            exploreTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.maybeExplore() }
        }
        if pollTimer == nil {
            pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.poll() }
            RunLoop.main.add(pollTimer!, forMode: .common)
        }
    }

    func hide() {
        popup.close()
        panel.orderOut(nil)
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func relayout(animated: Bool = false) {
        guard let screen = Self.builtInScreen else { panel.orderOut(nil); return }
        let f = screen.frame, vf = screen.visibleFrame
        let frame = NSRect(x: f.minX, y: f.minY, width: f.width, height: vf.maxY - f.minY)
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
            scene.size = frame.size
        }
        columnArea = CGRect(x: vf.minX - frame.minX, y: vf.minY - frame.minY, width: vf.width, height: vf.height)
        updateDock(screen)
        scene.layout(area: columnArea, animated: animated)
        if SettingsStore.shared.data.visible && !panel.isVisible { panel.orderFrontRegardless() }
    }

    // MARK: Level / frame rate

    func updateLevel() {
        let raised = hotkeyRaised || scene.dragging != nil || !scene.returning.isEmpty
        let level = raised ? Self.raisedLevel : Self.desktopLevel
        if panel.level != level { panel.level = level }
    }

    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        skView.preferredFramesPerSecond = on ? 120 : 20
    }

    func toggleRaised() {
        hotkeyRaised.toggle()
        updateLevel()
        if hotkeyRaised {
            for a in scene.agents.values where !a.isHidden { a.hoverReact() }
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.lowerFromHotkey()
            }
        } else {
            lowerFromHotkey()
        }
    }

    private func lowerFromHotkey() {
        hotkeyRaised = false
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        updateLevel()
    }

    // MARK: Hover polling

    /// True when the agent column is actually visible at this screen point (not covered by another window).
    private func columnVisible(at m: NSPoint) -> Bool {
        if panel.level != Self.desktopLevel { return true }
        let num = NSWindow.windowNumber(at: m, belowWindowWithWindowNumber: 0)
        if num == panel.windowNumber || num == 0 { return true }
        if let popupNum = popup.windowNumber, num == popupNum { return true }
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(num)) as? [[String: Any]],
              let layer = info.first?[kCGWindowLayer as String] as? Int else { return true }
        return layer <= Int(CGWindowLevelForKey(.desktopIconWindow))
    }

    private func poll() {
        guard panel.isVisible else { return }
        let m = NSEvent.mouseLocation
        let p = CGPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY)

        if scene.isInteracting {
            panel.ignoresMouseEvents = false
            return
        }

        var hit = scene.agentAt(p)
        if hit != nil && !columnVisible(at: m) { hit = nil }
        let onBubble = hit == nil && scene.bubbleAt(p) != nil && columnVisible(at: m)
        panel.ignoresMouseEvents = (hit == nil && !onBubble)

        let now = Date()
        let id = (hit?.mode == .home) ? hit?.def.id : nil
        scene.setHovered(id)
        if let id {
            if hoverAgent != id { hoverAgent = id; hoverSince = now }
            if popup.agent != id, let since = hoverSince, now.timeIntervalSince(since) > 0.25,
               popup.agent == nil || popup.canAutoClose {
                openPopup(for: id)
            }
        } else {
            hoverAgent = nil
            hoverSince = nil
        }

        if popup.isOpen, let pa = popup.agent {
            let inside = (id == pa) || popup.frame.insetBy(dx: -6, dy: -6).contains(m)
            if inside {
                outsideSince = nil
            } else {
                if outsideSince == nil { outsideSince = now }
                if let s = outsideSince, now.timeIntervalSince(s) > 0.4, popup.canAutoClose { popup.close() }
            }
        }
    }

    private func updateDock(_ screen: NSScreen) {
        dockRect = DockInfo.rect(on: screen).map {
            CGRect(x: $0.minX - panel.frame.minX, y: $0.minY - panel.frame.minY, width: $0.width, height: $0.height)
        }
    }

    // MARK: Exploring

    private func maybeExplore() {
        guard SettingsStore.shared.exploreEnabled, Date() > nextExplore else { return }
        nextExplore = Date().addingTimeInterval(.random(in: 90...240))
        let candidates = scene.agents.values.filter { !$0.isHidden && !$0.away && !$0.working && $0.mode == .home && $0.perch == nil }
        guard let a = candidates.randomElement() else { return }
        explore(a.def.id)
    }

    /// Sends one agent to walk along the front window's top edge (or the Dock), then parachute home.
    func explore(_ id: AgentID) {
        guard panel.isVisible, !roam.busy, !hotkeyRaised, !scene.isInteracting, popup.agent != id,
              let a = scene.agents[id], !a.isHidden, !a.away, a.mode == .home,
              let screen = Self.builtInScreen else { return }
        if let s = Self.builtInScreen { updateDock(s) }
        var edge: WindowEdge.Edge?
        if let e = WindowEdge.frontWindowTop(on: screen) {
            edge = WindowEdge.Edge(minX: e.minX - panel.frame.minX, maxX: e.maxX - panel.frame.minX, y: e.y - panel.frame.minY)
        } else if let d = dockRect {
            edge = WindowEdge.Edge(minX: d.minX + 30, maxX: d.maxX - 30, y: d.maxY)
        }
        guard let edge else { return }
        roam.explore(a, frame: panel.frame, edge: edge) { [weak self] in
            a.land(fx: self?.scene.fx ?? FX())
        }
    }

    func openPopup(for id: AgentID) {
        guard let r = scene.screenRect(of: id) else { return }
        outsideSince = nil
        scene.agents[id]?.hush()
        popup.show(agent: id, anchor: r)
    }

    func closePopup() { popup.close() }
}
