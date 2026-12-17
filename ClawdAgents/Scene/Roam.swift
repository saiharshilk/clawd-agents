import AppKit
import SpriteKit

/// Where the Dock bar is. macOS doesn't expose the bar's frame, so it is estimated from the space
/// the Dock reserves at the bottom of the screen and from how many icons it shows.
enum DockInfo {
    private static func pref(_ key: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString)
    }

    /// Dock bar rect in screen (Cocoa) coordinates, or nil when the Dock is hidden or on the side.
    static func rect(on screen: NSScreen) -> CGRect? {
        let f = screen.frame, vf = screen.visibleFrame
        let reserved = vf.minY - f.minY
        guard reserved > 24 else { return nil }
        let tile = CGFloat((pref("tilesize") as? NSNumber)?.doubleValue ?? 48)
        let pinned = pref("persistent-apps") as? [[String: Any]] ?? []
        let pinnedIDs = Set(pinned.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String })
        let others = (pref("persistent-others") as? [Any])?.count ?? 0
        let showRecents = (pref("show-recents") as? Bool) ?? true
        let recents = showRecents ? ((pref("recent-apps") as? [Any])?.count ?? 0) : 0
        let runningUnpinned = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder"
                && !pinnedIDs.contains($0.bundleIdentifier ?? "")
        }.count
        let icons = 1 + pinned.count + max(recents, runningUnpinned) + others + 1 // Finder … Trash
        let width = min(f.width - 20, CGFloat(icons) * tile * 1.09 + 24)
        return CGRect(x: f.midX - width / 2, y: f.minY, width: width, height: reserved)
    }
}

/// The frontmost app's main window, as a flat edge an agent can stand on.
enum WindowEdge {
    struct Edge { let minX: CGFloat; let maxX: CGFloat; let y: CGFloat }

    /// Top edge of the frontmost app's front window on `screen`, in screen (Cocoa) coordinates.
    static func frontWindowTop(on screen: NSScreen) -> Edge? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let b = CGRect(dictionaryRepresentation: bd),
                  b.width >= 260, b.height >= 140 else { continue }
            let r = CGRect(x: b.minX, y: primaryHeight - b.maxY, width: b.width, height: b.height)
            guard screen.frame.contains(CGPoint(x: r.midX, y: r.maxY - 2)) else { return nil }
            // Needs room above the window for a 64pt agent.
            guard r.maxY + 70 < screen.visibleFrame.maxY else { return nil }
            let minX = max(r.minX, screen.frame.minX) + 36, maxX = min(r.maxX, screen.frame.maxX) - 36
            guard maxX - minX > 120 else { return nil }
            return Edge(minX: minX, maxX: maxX, y: r.maxY.rounded())
        }
        return nil
    }
}

final class RoamScene: SKScene {
    let fx = FX()
    var agent: AgentNode?
    private var last: TimeInterval = 0

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        anchorPoint = .zero
        addChild(fx.effects)
        addChild(fx.particles)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(last == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - last))
        last = currentTime
        fx.update(dt)
        agent?.update(dt: dt, time: CACurrentMediaTime(), fx: fx)
    }
}

/// A click-through window above all apps where one agent at a time goes exploring.
final class RoamController {
    private let panel: HomePanel
    private let view: SKView
    private let scene = RoamScene(size: CGSize(width: 100, height: 100))
    private(set) var busy = false

    init() {
        panel = HomePanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        view = SKView(frame: panel.contentView!.bounds)
        view.allowsTransparency = true
        view.autoresizingMask = [.width, .height]
        view.preferredFramesPerSecond = 60
        panel.contentView = view
    }

    /// Sends a copy of `home` out to walk along `edge` (scene coordinates), then parachutes it back.
    func explore(_ home: AgentNode, frame: NSRect, edge: WindowEdge.Edge, done: @escaping () -> Void) {
        guard !busy else { return }
        busy = true
        panel.setFrame(frame, display: false)
        scene.size = frame.size
        if view.scene == nil { view.presentScene(scene) }
        view.isPaused = false
        panel.orderFrontRegardless()

        let a = AgentNode(def: home.def)
        // SpriteKit actions pause if the overlay stops rendering (sleep, Space switch).
        // Whatever happens, the agent is home within 30 s.
        var finished = false
        let complete = { [weak self] in
            guard !finished else { return }
            finished = true
            a.removeAllActions()
            a.removeFromParent()
            home.alpha = 1
            home.away = false
            self?.finish()
            done()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: complete)
        a.mode = .returning
        a.position = home.position
        scene.addChild(a)
        scene.agent = a
        home.away = true
        home.alpha = 0

        let start = home.position
        let landX = rnd(edge.minX...edge.maxX)
        let land = CGPoint(x: landX, y: edge.y)
        let dir: CGFloat = Bool.random() ? 1 : -1
        var walkTo = landX + dir * rnd(90...220)
        if walkTo < edge.minX || walkTo > edge.maxX { walkTo = landX - dir * rnd(90...160) }
        walkTo = clamp(walkTo, edge.minX, edge.maxX)
        let backTo = lerp(walkTo, landX, 0.5)

        a.run(.sequence([
            jump(a, from: start, to: land),
            squash(a),
            walk(a, from: landX, to: walkTo),
            .wait(forDuration: 0.5),
            .run { [weak self] in if let self { a.fidget(fx: self.scene.fx) } },
            .wait(forDuration: 1.8),
            walk(a, from: walkTo, to: backTo),
            .wait(forDuration: 0.4),
            parachute(a, home: start),
            .run { complete() },
        ]))
    }

    private func finish() {
        scene.agent = nil
        scene.fx.clearAll()
        panel.orderOut(nil)
        view.isPaused = true
        busy = false
    }

    private func jump(_ a: AgentNode, from p0: CGPoint, to p1: CGPoint) -> SKAction {
        let peak = max(p0.y, p1.y) + 110
        let ctrl = CGPoint(x: (p0.x + p1.x) / 2, y: 2 * peak - (p0.y + p1.y) / 2)
        let dur = TimeInterval(clamp(p0.distance(to: p1) / 900, 0.55, 1.0))
        return .sequence([
            .run { a.pose.armsUp = true; a.pose.legs = 3; a.sprite.xScale = p1.x >= p0.x ? 1 : -1 },
            .customAction(withDuration: dur) { node, e in
                let t = easeInOut(clamp(e / CGFloat(dur), 0, 1))
                node.position = quadBezier(p0, ctrl, p1, t)
            },
            .run { a.pose.armsUp = false; a.pose.legs = 0 },
        ])
    }

    private func squash(_ a: AgentNode) -> SKAction {
        .run {
            a.sprite.run(.sequence([
                .group([.scaleX(to: 1.15 * (a.sprite.xScale < 0 ? -1 : 1), duration: 0.06), .scaleY(to: 0.75, duration: 0.06)]),
                .group([.scaleX(to: a.sprite.xScale < 0 ? -1 : 1, duration: 0.12), .scaleY(to: 1, duration: 0.12)]),
            ]))
        }
    }

    private func walk(_ a: AgentNode, from startX: CGFloat, to x: CGFloat) -> SKAction {
        let dur = TimeInterval(max(0.1, abs(x - startX) / 70))
        return .sequence([
            .run { a.sprite.xScale = x >= startX ? 1 : -1 },
            .customAction(withDuration: dur) { node, e in
                let t = clamp(e / CGFloat(dur), 0, 1)
                node.position.x = lerp(startX, x, t).rounded()
                a.pose.legs = t >= 1 ? 0 : (Int(e * 8) % 2 == 0 ? 1 : 2)
            },
            .run { a.pose.legs = 0; a.sprite.xScale = 1 },
        ])
    }

    private func parachute(_ a: AgentNode, home: CGPoint) -> SKAction {
        let canopy = Props.sprite(Props.parachute)
        canopy.anchorPoint = CGPoint(x: 0.5, y: 0)
        canopy.position = CGPoint(x: 0, y: 40)
        canopy.zPosition = 4
        var top: CGPoint = .zero
        let drift: TimeInterval = 2.8
        return .sequence([
            .run { a.pose.armsUp = true; a.pose.legs = 3; top = a.position },
            .customAction(withDuration: 0.45) { node, e in
                let start = top
                let peakY = max(start.y, home.y) + 120
                let t = easeOut(clamp(e / 0.45, 0, 1))
                node.position = CGPoint(x: start.x, y: lerp(start.y, peakY, t))
            },
            .run {
                top = a.position
                canopy.setScale(0.2)
                a.addChild(canopy)
                canopy.run(.scale(to: 1, duration: 0.18))
                a.pose.legs = 0
            },
            .customAction(withDuration: drift) { node, e in
                let t = clamp(e / CGFloat(drift), 0, 1)
                let k = easeInOut(t)
                let sway = sin(t * .pi * 3) * (1 - t)
                node.position = CGPoint(x: (lerp(top.x, home.x, k) + sway * 16).rounded(), y: lerp(top.y, home.y, k).rounded())
                node.zRotation = sway * 0.14
                a.pose.legs = Int(e * 3) % 2 == 0 ? 0 : 3
            },
            .run {
                a.zRotation = 0
                a.pose.armsUp = false
                a.pose.legs = 0
                canopy.run(.sequence([.group([.scaleY(to: 0.1, duration: 0.15), .fadeOut(withDuration: 0.15)]), .removeFromParent()]))
            },
            squash(a),
            .wait(forDuration: 0.2),
        ])
    }
}
