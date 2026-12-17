import SpriteKit

final class HomeScene: SKScene {
    weak var controller: HomeWindowController?

    let fx = FX()
    private(set) var agents: [AgentID: AgentNode] = [:]
    private var ledges: [AgentID: LedgeNode] = [:]
    private var lastTime: TimeInterval = 0
    private(set) var slotHeight: CGFloat = 88

    // Drag state
    private var pressed: AgentNode?
    private var pressPoint: CGPoint = .zero
    private var grabOffset: CGPoint = .zero
    private(set) var dragging: AgentNode?
    private var lastDragPoint: CGPoint = .zero
    private var lastDragTime: TimeInterval = 0
    private var velocity = CGVector.zero
    private(set) var returning: Set<AgentID> = []
    private var hovered: AgentID?

    var isInteracting: Bool { pressed != nil || dragging != nil }
    var isAnimating: Bool { dragging != nil || !returning.isEmpty || fx.busy }

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        anchorPoint = .zero
        addChild(fx.effects)
        addChild(fx.particles)
        for def in Roster.all {
            let a = AgentNode(def: def)
            let l = LedgeNode(accent: def.accent)
            agents[def.id] = a
            ledges[def.id] = l
            addChild(l)
            addChild(a)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Layout

    /// `area` is the usable column area (below the menu bar, above the Dock) in scene coordinates.
    func layout(area: CGRect, animated: Bool = false) {
        let shown = SettingsStore.shared.shownAgents
        let n = max(1, shown.count)
        // Spread evenly from just under the menu bar to just above the Dock:
        // the first agent's head sits 12pt below the top, the last ledge 20pt above the bottom.
        let top = area.maxY - 12, bottomFeet = area.minY + 20 + 16
        let span = (top - 64) - bottomFeet
        slotHeight = n > 1 ? max(80, (span / CGFloat(n - 1)).rounded(.down)) : 88
        let x = (area.minX + 16 + LedgeNode.width / 2).rounded()
        for def in Roster.all {
            let a = agents[def.id]!, l = ledges[def.id]!
            guard let i = shown.firstIndex(of: def.id) else {
                a.isHidden = true; l.isHidden = true
                continue
            }
            a.isHidden = false; l.isHidden = false
            let feetY = (top - 64 - CGFloat(i) * slotHeight).rounded()
            let home = CGPoint(x: x, y: feetY)
            let moved = a.home != home
            a.home = home
            l.position = home
            if a.mode == .home && moved && a.perch == nil && !a.away {
                if animated && a.position != .zero { a.hop(to: home) } else { a.position = home }
            }
        }
    }

    func agentAt(_ p: CGPoint) -> AgentNode? {
        for a in agents.values where !a.isHidden && !a.away && a.hitRect.contains(p) { return a }
        return nil
    }

    func screenRect(of id: AgentID) -> CGRect? {
        guard let a = agents[id], let w = view?.window else { return nil }
        let r = a.hitRect
        return CGRect(x: r.minX + w.frame.minX, y: r.minY + w.frame.minY, width: r.width, height: r.height)
    }

    // MARK: Hover

    func setHovered(_ id: AgentID?) {
        guard id != hovered else { return }
        hovered = id
        if let id { agents[id]?.hoverReact() }
    }

    // MARK: Sessions → ledges

    /// Replies already shown, so each finished turn speaks once.
    private var spoken: Set<String> = []
    private var seededSpoken = false

    func bubbleAt(_ p: CGPoint) -> AgentNode? {
        agents.values.first { !$0.isHidden && ($0.speechRect?.contains(p) ?? false) }
    }

    private func updateSpeech() {
        let m = SessionManager.shared
        for (id, a) in agents {
            let mine = m.sessions.filter { $0.agent == id }
            // Done sessions that haven't been looked at get a bubble, once per finished turn.
            if let s = mine.filter({ $0.state == .done && $0.reply != nil }).max(by: { $0.lastStatus < $1.lastStatus }) {
                let key = "\(s.id)@\(s.lastStatus.timeIntervalSince1970)"
                if !spoken.contains(key) {
                    spoken.insert(key)
                    if seededSpoken && !a.isHidden && !a.away, controller?.popup.agent != id {
                        a.say(s.reply!, sid: s.id, sceneWidth: size.width)
                    }
                }
            }
            // Bubble goes away once its session is viewed, working again, or gone.
            if let b = a.speech, mine.first(where: { $0.id == b.sid })?.state != .done { a.hush() }
        }
        seededSpoken = true
    }

    func applySessions() {
        updateSpeech()
        let m = SessionManager.shared
        for id in AgentID.allCases {
            let states = m.litStates(for: id)
            ledges[id]?.setStates(states)
            agents[id]?.working = states.contains(.working) || states.contains(.needs)
            agents[id]?.needsInput = states.contains(.needs)
        }
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastTime))
        lastTime = currentTime
        fx.update(dt)
        let t = CACurrentMediaTime()
        for a in agents.values where !a.isHidden {
            a.update(dt: dt, time: t, fx: fx)
            switch a.mode {
            case .grabbed:
                // Dangle: tilt against horizontal velocity, spring back upright.
                let target = clamp(-velocity.dx * 0.0011, -0.38, 0.38)
                a.zRotation += (target - a.zRotation) * min(1, dt * 12)
                a.power.dragTick(a, self, velocity: velocity, dt: dt, time: t)
                velocity.dx *= max(0, 1 - dt * 6)
                velocity.dy *= max(0, 1 - dt * 6)
            case .returning:
                a.power.returnTick(a, self, dt: dt)
                // Watchdog: a return move should never take this long. Put the agent back.
                if t - a.returnStarted > 5 { forceLand(a) }
            case .home:
                break
            }
        }
        for l in ledges.values where !l.isHidden { l.update(time: t) }
        // If the mouse-up got lost (released over another app's window), finish the drag anyway.
        if let a = dragging, NSEvent.pressedMouseButtons & 1 == 0 {
            if releasedAt == 0 { releasedAt = t } else if t - releasedAt > 0.25 {
                dragging = nil
                pressed = nil
                endDrag(a, at: a.position - grabOffset)
            }
        } else {
            releasedAt = 0
        }
        controller?.setActive(isAnimating)
    }

    private var releasedAt: TimeInterval = 0

    private func forceLand(_ a: AgentNode) {
        a.power.cancel(a, self)
        a.cancelTransient()
        returning.remove(a.def.id)
        a.land(fx: fx)
        controller?.updateLevel()
    }

    /// Puts every agent back on its ledge right away (menu: Bring Everyone Home).
    func bringEveryoneHome() {
        for a in agents.values where !a.isHidden {
            a.perch = nil
            a.away = false
            a.alpha = 1
            if a.mode != .home || a.position != a.home { forceLand(a) }
        }
    }

    /// Sends an agent that is resting on the Dock back to its ledge.
    func sendHome(_ id: AgentID) {
        guard let a = agents[id], a.perch != nil, a.mode == .home else { return }
        a.perch = nil
        a.mode = .returning
        a.returnStarted = CACurrentMediaTime()
        returning.insert(id)
        controller?.updateLevel()
        a.power.returnHome(a, self) { [weak self, weak a] in
            guard let self, let a else { return }
            a.land(fx: self.fx)
            self.returning.remove(a.def.id)
            self.controller?.updateLevel()
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let p = event.location(in: self)
        if agentAt(p) == nil, let a = bubbleAt(p), let sid = a.speech?.sid {
            // Click the bubble: open that session's Terminal window.
            a.hush()
            if let s = SessionManager.shared.sessions.first(where: { $0.id == sid }) { SessionManager.shared.jump(s) }
            return
        }
        guard let a = agentAt(p) else { return }
        pressed = a
        pressPoint = p
        grabOffset = a.position - p
        lastDragPoint = p
        lastDragTime = event.timestamp
    }

    override func mouseDragged(with event: NSEvent) {
        let p = event.location(in: self)
        if dragging == nil, let a = pressed, p.distance(to: pressPoint) > 4 {
            beginDrag(a)
        }
        guard let a = dragging else { return }
        let dtE = max(0.001, event.timestamp - lastDragTime)
        let inst = CGVector(dx: (p.x - lastDragPoint.x) / dtE, dy: (p.y - lastDragPoint.y) / dtE)
        velocity = CGVector(dx: velocity.dx * 0.6 + inst.dx * 0.4, dy: velocity.dy * 0.6 + inst.dy * 0.4)
        lastDragPoint = p
        lastDragTime = event.timestamp
        a.position = p + grabOffset
    }

    override func mouseUp(with event: NSEvent) {
        let p = event.location(in: self)
        if let a = dragging {
            dragging = nil
            pressed = nil
            endDrag(a, at: p)
        } else if let a = pressed {
            pressed = nil
            if agentAt(p) === a { controller?.openPopup(for: a.def.id) }
        }
    }

    private func beginDrag(_ a: AgentNode) {
        controller?.closePopup()
        if a.mode == .returning {
            // Caught mid-air: cancel the return move.
            a.power.cancel(a, self)
            returning.remove(a.def.id)
        }
        a.cancelTransient()
        a.mode = .grabbed
        a.zPosition = 100
        dragging = a
        velocity = .zero
        controller?.updateLevel()
        a.power.dragBegan(a, self)
    }

    private func endDrag(_ a: AgentNode, at p: CGPoint) {
        a.power.dragEnded(a, self)
        a.mode = .returning
        a.pose.armsUp = false
        a.pose.legs = 0
        a.returnStarted = CACurrentMediaTime()
        returning.insert(a.def.id)

        // Dropped onto the Dock: stand on it and rest there until dragged off.
        // The cursor has to be over the Dock itself and clear of the agent column.
        if let dock = controller?.dockRect, p.x > dock.minX, p.x < dock.maxX, p.x > a.home.x + 110,
           p.y < dock.maxY + 24 {
            let spot = CGPoint(x: clamp(a.position.x, dock.minX + 24, dock.maxX - 24).rounded(), y: dock.maxY)
            a.perch = spot
            let start = a.position
            let fall = TimeInterval(clamp(sqrt(max(0, start.y - spot.y)) / 30, 0.12, 0.45))
            a.run(.sequence([
                .group([.rotate(toAngle: 0, duration: 0.1),
                        .customAction(withDuration: fall) { node, e in
                            let t = clamp(e / CGFloat(fall), 0, 1)
                            node.position = CGPoint(x: lerp(start.x, spot.x, t), y: lerp(start.y, spot.y, t * t))
                        }]),
                .run { [weak self, weak a] in
                    guard let self, let a else { return }
                    a.land(fx: self.fx)
                    self.returning.remove(a.def.id)
                    self.controller?.updateLevel()
                },
            ]), withKey: "return")
            return
        }
        a.perch = nil

        // Dropped onto another agent's spot in the column: swap places.
        if let other = agents.values.first(where: { $0 !== a && !$0.isHidden && $0.mode == .home
                && abs($0.home.x - p.x) < 50 && p.y > $0.home.y - 20 && p.y < $0.home.y + 80 }) {
            SettingsStore.shared.swap(a.def.id, other.def.id)
            controller?.relayout(animated: true)
        }

        let tilt = a.zRotation
        a.run(.sequence([
            .rotate(toAngle: tilt * 0.3, duration: 0.12),
            .run { [weak self, weak a] in
                guard let self, let a else { return }
                a.zRotation = 0
                a.power.returnHome(a, self) { [weak self, weak a] in
                    guard let self, let a else { return }
                    a.land(fx: self.fx)
                    self.returning.remove(a.def.id)
                    self.controller?.updateLevel()
                }
            },
        ]), withKey: "return")
    }
}
