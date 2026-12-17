import SpriteKit

/// Base class for an agent's drag effect and return-home move.
class Power {
    /// Nodes this power created that must go away on cancel.
    var transient: [SKNode] = []
    var acc: CGFloat = 0

    @discardableResult
    func track<T: SKNode>(_ n: T, in s: HomeScene) -> T {
        s.fx.effects.addChild(n)
        transient.append(n)
        return n
    }

    func fadeTransient(_ d: TimeInterval = 0.15) {
        for n in transient { n.run(.sequence([.fadeOut(withDuration: d), .removeFromParent()])) }
        transient.removeAll()
    }

    func speed(_ v: CGVector) -> CGFloat { hypot(v.dx, v.dy) }

    /// Fires `count` events per second, scaled by dt.
    func every(_ rate: CGFloat, _ dt: CGFloat, _ body: () -> Void) {
        acc += rate * dt
        while acc >= 1 { acc -= 1; body() }
    }

    func dragBegan(_ a: AgentNode, _ s: HomeScene) {}
    func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {}
    func dragEnded(_ a: AgentNode, _ s: HomeScene) { fadeTransient() }

    /// Must call `done` once the agent is at `a.home`.
    func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        a.run(.sequence([.move(to: a.home, duration: 0.3), .run(done)]), withKey: "return")
    }
    func returnTick(_ a: AgentNode, _ s: HomeScene, dt: CGFloat) {}

    func cancel(_ a: AgentNode, _ s: HomeScene) {
        for n in transient { n.removeFromParent() }
        transient.removeAll()
    }
}

enum Powers {
    static func make(_ id: AgentID) -> Power {
        switch id {
        case .scholar: return ScholarPower()
        case .sensei: return SenseiPower()
        case .patch: return PatchPower()
        case .webby: return WebbyPower()
        case .bolt: return BoltPower()
        case .hex: return HexPower()
        case .nox: return NoxPower()
        case .ember: return EmberPower()
        }
    }
}

// MARK: - Scholar: rune circles → portal

final class ScholarPower: Power {
    private var rings: [SKShapeNode] = []
    static let gold: UInt32 = 0xFFD866, violet: UInt32 = 0xA77BFF

    private func runeRing(radius r: CGFloat, color: UInt32, dashes: Int) -> SKShapeNode {
        let path = CGMutablePath()
        let step = 2 * CGFloat.pi / CGFloat(dashes)
        for i in 0..<dashes {
            let a0 = CGFloat(i) * step
            path.move(to: CGPoint(x: cos(a0) * r, y: sin(a0) * r))
            path.addArc(center: .zero, radius: r, startAngle: a0, endAngle: a0 + step * 0.6, clockwise: false)
            // tiny glyph tick
            path.move(to: CGPoint(x: cos(a0) * (r - 6), y: sin(a0) * (r - 6)))
            path.addLine(to: CGPoint(x: cos(a0) * (r + 6), y: sin(a0) * (r + 6)))
        }
        let n = SKShapeNode(path: path)
        n.strokeColor = NSColor(hex: color)
        n.lineWidth = 3
        n.isAntialiased = false
        return n
    }

    private func portal(at p: CGPoint) -> SKShapeNode {
        let n = SKShapeNode(ellipseOf: CGSize(width: 80, height: 20))
        n.strokeColor = NSColor(hex: Self.gold)
        n.lineWidth = 4
        n.fillColor = NSColor(hex: 0x3A1F66, alpha: 0.85)
        n.isAntialiased = false
        n.position = p
        n.zPosition = 5
        n.xScale = 0.01
        return n
    }

    override func dragBegan(_ a: AgentNode, _ s: HomeScene) {
        rings = [runeRing(radius: 46, color: Self.gold, dashes: 10), runeRing(radius: 34, color: Self.violet, dashes: 7)]
        for r in rings {
            r.position = a.center
            r.setScale(0.2)
            r.run(.scale(to: 1, duration: 0.18))
            track(r, in: s)
        }
    }

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        guard rings.count == 2 else { return }
        rings[0].position = a.center; rings[0].zRotation += 2.4 * dt
        rings[1].position = a.center; rings[1].zRotation -= 3.6 * dt
        every(8 + speed(velocity) / 120, dt) {
            let ang = rnd(0...(2 * .pi))
            let p = a.center + CGPoint(x: cos(ang) * 46, y: sin(ang) * 46)
            s.fx.spawn(p, [Self.gold, Self.violet, 0xFFF4C2].randomElement()!, size: 4,
                       v: CGVector(dx: cos(ang) * 50, dy: sin(ang) * 50 + 20), drag: 2, life: rnd(0.3...0.6))
        }
    }

    override func dragEnded(_ a: AgentNode, _ s: HomeScene) {
        rings = []
        fadeTransient()
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.position, home = a.home
        let p1 = track(portal(at: start), in: s)
        let p2 = track(portal(at: home), in: s)
        p1.run(.scaleX(to: 1, duration: 0.14))
        a.run(.sequence([
            .wait(forDuration: 0.14),
            .run { a.sprite.run(.scaleY(to: 0.01, duration: 0.22)) },
            .wait(forDuration: 0.22),
            .run {
                s.fx.burst(at: start + CGPoint(x: 0, y: 4), colors: [Self.gold, Self.violet], count: 14, speed: 60...140, life: 0.3...0.5)
                p1.run(.sequence([.scaleX(to: 0.01, duration: 0.12), .removeFromParent()]))
                a.position = home
                p2.run(.scaleX(to: 1, duration: 0.14))
            },
            .wait(forDuration: 0.16),
            .run { a.sprite.run(.scaleY(to: 1, duration: 0.22)) },
            .wait(forDuration: 0.24),
            .run { [weak self] in
                s.fx.burst(at: home + CGPoint(x: 0, y: 6), colors: [Self.gold, 0xFFF4C2], count: 12, speed: 50...120, life: 0.3...0.5, up: 40)
                p2.run(.sequence([.scaleX(to: 0.01, duration: 0.12), .removeFromParent()]))
                self?.transient.removeAll()
                done()
            },
        ]), withKey: "return")
    }
}

// MARK: - Sensei: shadow clones → kunai teleport

final class SenseiPower: Power {
    private var clones: [SKSpriteNode] = []
    private var history: [CGPoint] = []
    static let flash: UInt32 = 0xFFE45C

    override func dragBegan(_ a: AgentNode, _ s: HomeScene) {
        history = []
        clones = [0.42, 0.26, 0.14].map { alpha in
            let c = SKSpriteNode(texture: a.sprite.texture)
            c.size = a.sprite.size
            c.anchorPoint = a.sprite.anchorPoint
            c.color = NSColor(hex: 0x7A2E0E)
            c.colorBlendFactor = 0.65
            c.alpha = alpha
            c.position = a.position
            return track(c, in: s)
        }
        s.fx.burst(at: a.center, colors: [0xE8E8EC, 0xB8B8C0], count: 16, speed: 40...110, life: 0.3...0.5, size: [4, 8], drag: 3)
    }

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        history.insert(a.position, at: 0)
        if history.count > 24 { history.removeLast() }
        for (i, c) in clones.enumerated() {
            let idx = min((i + 1) * 5, history.count - 1)
            c.position = history[idx]
            c.texture = a.sprite.texture
            c.zRotation = a.zRotation
            c.isHidden = Int.random(in: 0..<12) == 0 // flicker
        }
    }

    override func dragEnded(_ a: AgentNode, _ s: HomeScene) {
        for c in clones { c.run(.group([.move(to: a.position, duration: 0.1), .fadeOut(withDuration: 0.1)])) }
        clones = []
        fadeTransient(0.1)
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.center
        let target = a.home + CGPoint(x: 22, y: 2)
        let kunai = track(Props.sprite(Props.kunai), in: s)
        kunai.position = start
        kunai.zRotation = atan2(target.y - start.y, target.x - start.x)
        kunai.zPosition = 6
        let dur = clamp(Double(start.distance(to: target) / 1700), 0.1, 0.32)
        kunai.run(.sequence([
            .move(to: target, duration: dur),
            .run {
                s.fx.ring(at: target, from: 4, to: 22, color: Self.flash, width: 2, duration: 0.2)
                s.fx.burst(at: target, colors: [0xD6DEE8, 0xFFFFFF], count: 5, speed: 30...70, life: 0.15...0.25)
            },
        ]))
        a.run(.sequence([
            .wait(forDuration: dur + 0.14),
            .run { [weak self] in
                let home = a.home
                s.fx.afterimage(of: a, tint: Self.flash, alpha: 0.75, duration: 0.35)
                s.fx.flash(at: a.center, radius: 30, color: Self.flash)
                let streak = FX.line(from: a.center, to: home + CGPoint(x: 0, y: 30), color: Self.flash, width: 4)
                s.fx.effects.addChild(streak)
                streak.run(.sequence([.fadeOut(withDuration: 0.16), .removeFromParent()]))
                a.position = home
                s.fx.flash(at: home + CGPoint(x: 0, y: 30), radius: 36, color: Self.flash)
                s.fx.ring(at: home + CGPoint(x: 0, y: 30), from: 10, to: 54, color: Self.flash, width: 4, duration: 0.25)
                s.fx.burst(at: home + CGPoint(x: 0, y: 30), colors: [Self.flash, 0xFFFFFF], count: 14, speed: 80...180, life: 0.2...0.35)
                kunai.run(.sequence([.wait(forDuration: 0.1), .fadeOut(withDuration: 0.15), .removeFromParent()]))
                self?.transient.removeAll()
            },
            .wait(forDuration: 0.05),
            .run(done),
        ]), withKey: "return")
    }
}

// MARK: - Patch: repulsors + HUD → jet flight

final class PatchPower: Power {
    private var brackets: [SKShapeNode] = []
    private var flying = false
    private var lastPos: CGPoint = .zero
    static let cyan: UInt32 = 0x6FF3FF

    private func bracket(_ sx: CGFloat, _ sy: CGFloat) -> SKShapeNode {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 12 * sy))
        path.addLine(to: .zero)
        path.addLine(to: CGPoint(x: 12 * sx, y: 0))
        let n = SKShapeNode(path: path)
        n.strokeColor = NSColor(hex: Self.cyan)
        n.lineWidth = 3
        n.isAntialiased = false
        return n
    }

    override func dragBegan(_ a: AgentNode, _ s: HomeScene) {
        brackets = [bracket(1, 1), bracket(-1, 1), bracket(1, -1), bracket(-1, -1)].map { track($0, in: s) }
    }

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        let r: CGFloat = 40 + CGFloat(sin(time * 10)) * 3
        let corners = [CGPoint(x: -r, y: -r), CGPoint(x: r, y: -r), CGPoint(x: -r, y: r), CGPoint(x: r, y: r)]
        for (b, c) in zip(brackets, corners) {
            b.position = a.center + c
            b.alpha = Int(time * 8) % 5 == 0 ? 0.4 : 1
        }
        every(14 + speed(velocity) / 100, dt) {
            let side: CGFloat = Bool.random() ? 1 : -1
            let hand = a.center + CGPoint(x: 34 * side, y: -6)
            for _ in 0..<3 {
                s.fx.spawn(hand, [Self.cyan, 0xFFFFFF, 0xB8FBFF].randomElement()!, size: 4,
                           v: CGVector(dx: side * rnd(60...160), dy: rnd(-50...50)), drag: 3, life: rnd(0.1...0.22))
            }
        }
    }

    override func dragEnded(_ a: AgentNode, _ s: HomeScene) {
        brackets = []
        fadeTransient()
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.position, home = a.home
        let path = CGMutablePath()
        path.move(to: start)
        path.addCurve(to: home, control1: start + CGPoint(x: 0, y: 180), control2: home + CGPoint(x: 70, y: 200))
        let dur = clamp(Double(start.distance(to: home) / 900), 0.55, 1.1)
        flying = true
        lastPos = start
        s.fx.burst(at: start, colors: [0xFFD23F, 0xFF8C1A, 0xFFFFFF], count: 10, speed: 60...140, life: 0.2...0.3)
        let follow = SKAction.follow(path, asOffset: false, orientToPath: false, duration: dur)
        follow.timingMode = .easeInEaseOut
        a.run(.sequence([
            follow,
            .run { [weak self] in
                self?.flying = false
                a.zRotation = 0
                // Brake burst.
                for _ in 0..<16 {
                    let side: CGFloat = Bool.random() ? 1 : -1
                    s.fx.spawn(home + CGPoint(x: rnd(-10...10), y: 2), [0xFFD23F, 0xFF8C1A, 0xFFFFFF].randomElement()!, size: 4,
                               v: CGVector(dx: side * rnd(60...180), dy: rnd(0...60)), drag: 3, life: rnd(0.2...0.4))
                }
            },
            .wait(forDuration: 0.06),
            .run(done),
        ]), withKey: "return")
    }

    override func returnTick(_ a: AgentNode, _ s: HomeScene, dt: CGFloat) {
        guard flying else { return }
        let d = a.position - lastPos
        lastPos = a.position
        if dt > 0 { a.zRotation += (clamp(-d.x * 0.03, -0.5, 0.5) - a.zRotation) * min(1, dt * 10) }
        for side: CGFloat in [-10, 10] {
            let foot = a.position + CGPoint(x: side, y: 0)
            s.fx.spawn(foot, [0xFFD23F, 0xFF8C1A, 0xFFFFFF].randomElement()!, size: 4,
                       v: CGVector(dx: rnd(-20...20), dy: rnd(-200...(-120))), life: rnd(0.08...0.18))
        }
        s.fx.spawn(a.position + CGPoint(x: rnd(-6...6), y: -6), [0xC8CCD4, 0xE6E8EE].randomElement()!, size: [4, 8].randomElement()!,
                   v: CGVector(dx: rnd(-8...8), dy: rnd(4...16)), life: rnd(0.6...1.0), alpha: 0.7)
    }

    override func cancel(_ a: AgentNode, _ s: HomeScene) {
        flying = false
        super.cancel(a, s)
    }
}

// MARK: - Webby: web strands → swing home

final class WebbyPower: Power {
    private var strands: [SKShapeNode] = []
    private var snapped = false
    private var swingLine: SKShapeNode?
    private var swingAnchor: CGPoint = .zero
    static let web: UInt32 = 0xF5F5F5

    override func dragBegan(_ a: AgentNode, _ s: HomeScene) {
        snapped = false
        strands = (0..<2).map { _ in track(FX.line(from: a.center, to: a.home, color: Self.web, width: 2), in: s) }
    }

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        guard !snapped else { return }
        let anchors = [a.home + CGPoint(x: -30, y: 0), a.home + CGPoint(x: 30, y: 0)]
        let hands = [a.center + CGPoint(x: -26, y: -6), a.center + CGPoint(x: 26, y: -6)]
        for i in 0..<2 { FX.setLine(strands[i], hands[i], anchors[i]) }
        let d = a.position.distance(to: a.home)
        for st in strands { st.alpha = clamp(1.2 - d / 360, 0.35, 1) }
        if d > 320 {
            snapped = true
            for i in 0..<2 {
                for k in 0..<10 {
                    let p = lerp(hands[i], anchors[i], CGFloat(k) / 10)
                    s.fx.spawn(p, Self.web, size: 4, v: CGVector(dx: rnd(-30...30), dy: rnd(0...60)), g: 700, life: rnd(0.4...0.8))
                }
            }
            for st in strands { st.removeFromParent() }
            strands = []
            transient.removeAll()
        }
    }

    override func dragEnded(_ a: AgentNode, _ s: HomeScene) {
        strands = []
        fadeTransient(0.1)
    }

    private func arc(_ a: AgentNode, _ s: HomeScene, from p0: CGPoint, to p1: CGPoint, dip: CGFloat, duration: TimeInterval) -> SKAction {
        let top = s.size.height - 4
        let ctrl = lerp(p0, p1, 0.5) - CGPoint(x: 0, y: dip)
        return .sequence([
            .run { [weak self] in
                guard let self else { return }
                self.swingAnchor = CGPoint(x: lerp(p0.x, p1.x, 0.55), y: top)
                let l = self.track(FX.line(from: a.center, to: self.swingAnchor, color: Self.web, width: 2), in: s)
                self.swingLine = l
                s.fx.burst(at: self.swingAnchor, colors: [Self.web], count: 6, speed: 30...70, life: 0.15...0.3)
            },
            .customAction(withDuration: duration) { [weak self] _, elapsed in
                guard let self else { return }
                let t = easeInOut(clamp(elapsed / CGFloat(duration), 0, 1))
                let prev = a.position
                a.position = quadBezier(p0, ctrl, p1, t)
                if let l = self.swingLine { FX.setLine(l, a.center + CGPoint(x: 0, y: 26), self.swingAnchor) }
                a.zRotation = clamp((a.position.x - prev.x) * -0.02, -0.35, 0.35)
            },
            .run { [weak self] in
                self?.swingLine?.run(.sequence([.fadeOut(withDuration: 0.1), .removeFromParent()]))
                self?.swingLine = nil
            },
        ])
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.position, home = a.home
        let mid = lerp(start, home, 0.55) + CGPoint(x: 0, y: 50)
        let flip = SKAction.run {
            a.sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            a.sprite.position = CGPoint(x: 0, y: 32)
            a.sprite.run(.sequence([.rotate(byAngle: .pi * 2, duration: 0.2), .run {
                a.sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
                a.sprite.position = .zero
                a.sprite.zRotation = 0
            }]))
        }
        a.run(.sequence([
            arc(a, s, from: start, to: mid, dip: 110, duration: 0.42),
            flip,
            .moveBy(x: 0, y: 18, duration: 0.1),
            .wait(forDuration: 0.1),
            arc(a, s, from: mid + CGPoint(x: 0, y: 18), to: home, dip: 90, duration: 0.42),
            .run { [weak self] in
                a.zRotation = 0
                self?.transient.removeAll()
            },
            .run(done),
        ]), withKey: "return")
    }

    override func cancel(_ a: AgentNode, _ s: HomeScene) {
        swingLine = nil
        super.cancel(a, s)
    }
}

// MARK: - Bolt: static → lightning dash

final class BoltPower: Power {
    private var afterAcc: CGFloat = 0
    static let yellow: UInt32 = 0xFFE14D

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        let sp = speed(velocity)
        every(10 + sp / 150, dt) {
            let ang = rnd(0...(2 * .pi))
            let r0 = rnd(24...30), r1 = rnd(44...64)
            let p0 = a.center + CGPoint(x: cos(ang) * r0, y: sin(ang) * r0)
            let p1 = a.center + CGPoint(x: cos(ang) * r1, y: sin(ang) * r1)
            s.fx.lightning(from: p0, to: p1, color: Bool.random() ? Self.yellow : 0xFFFFFF, width: 2, jag: 6, life: 0.08)
        }
        if sp > 250 {
            let back = CGPoint(x: -velocity.dx, y: -velocity.dy).normalized
            for _ in 0..<2 {
                s.fx.spawn(a.center + back * 20 + CGPoint(x: rnd(-16...16), y: rnd(-20...20)), [Self.yellow, 0xFFFFFF].randomElement()!,
                           size: 4, v: CGVector(dx: back.x * 80, dy: back.y * 80), drag: 3, life: rnd(0.15...0.3))
            }
        }
        afterAcc += dt
        if sp > 900 && afterAcc > 0.04 {
            afterAcc = 0
            s.fx.afterimage(of: a, tint: Self.yellow, alpha: 0.4, duration: 0.2)
        }
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.position, home = a.home
        let dir = (home - start).normalized
        let perp = CGPoint(x: -dir.y, y: dir.x)
        var targets: [CGPoint] = []
        for i in 1...3 {
            let t = CGFloat(i) / 3
            let off: CGFloat = i == 3 ? 0 : (i % 2 == 1 ? 70 : -70)
            targets.append(lerp(start, home, t) + perp * off)
        }
        var steps: [SKAction] = []
        for p in targets {
            steps.append(.run {
                s.fx.afterimage(of: a, tint: Self.yellow, alpha: 0.6, duration: 0.3)
                let from = a.center, to = p + CGPoint(x: 0, y: 30)
                s.fx.lightning(from: from, to: to, color: Self.yellow, width: 4, jag: 10, life: 0.22)
                s.fx.lightning(from: from, to: to, color: 0xFFFFFF, width: 2, jag: 6, life: 0.16)
                a.position = p
                s.fx.burst(at: to, colors: [Self.yellow, 0xFFFFFF], count: 8, speed: 60...160, life: 0.15...0.3)
            })
            steps.append(.wait(forDuration: 0.09))
        }
        steps.append(.run {
            s.fx.ring(at: home + CGPoint(x: 0, y: 30), from: 10, to: 48, color: Self.yellow, width: 3, duration: 0.2)
        })
        steps.append(.run(done))
        a.run(.sequence(steps), withKey: "return")
    }
}

// MARK: - Hex: cursed wisps → domain bubble

final class HexPower: Power {
    static let colors: [UInt32] = [0x2A0B4A, 0x6A2BD9, 0x9A6BFF, 0x14061F]

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        every(30 + speed(velocity) / 60, dt) {
            let p = a.center + CGPoint(x: rnd(-32...32), y: rnd(-28...30))
            s.fx.spawn(p, Self.colors.randomElement()!, size: [4, 4, 8].randomElement()!,
                       v: CGVector(dx: rnd(-20...20), dy: rnd(30...90)), drag: 1, life: rnd(0.45...0.9), shrink: true)
        }
        if Int.random(in: 0..<40) == 0 {
            s.fx.spawn(a.center + CGPoint(x: rnd(-8...8), y: 8), 0x7FD4FF, size: 4, life: 0.15)
        }
    }

    private func dome(radius: CGFloat, at p: CGPoint) -> SKShapeNode {
        let n = SKShapeNode(circleOfRadius: radius)
        n.fillColor = NSColor(hex: 0x0A0412, alpha: 0.88)
        n.strokeColor = NSColor(hex: 0x9A6BFF)
        n.lineWidth = 4
        n.isAntialiased = false
        n.position = p
        n.zPosition = 20
        n.setScale(0.05)
        return n
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let c = a.center
        let d1 = track(dome(radius: 120, at: c), in: s)
        s.fx.flash(at: c, radius: 44, color: 0xFFFFFF, duration: 0.08)
        let grow = SKAction.scale(to: 1, duration: 0.22); grow.timingMode = .easeOut
        let shrink = SKAction.scale(to: 0.02, duration: 0.18); shrink.timingMode = .easeIn
        d1.run(.sequence([grow, .run {
            // Starfield inside the domain.
            for _ in 0..<24 {
                let ang = rnd(0...(2 * .pi)), r = rnd(10...100)
                s.fx.spawn(c + CGPoint(x: cos(ang) * r, y: sin(ang) * r), [0x9A6BFF, 0xFFFFFF, 0x7FD4FF].randomElement()!,
                           size: 4, life: rnd(0.2...0.4))
            }
        }, .wait(forDuration: 0.2), shrink, .removeFromParent()]))
        a.run(.sequence([
            .wait(forDuration: 0.2),
            .run { a.sprite.alpha = 0; a.position = a.home },
            .wait(forDuration: 0.4),
            .run { [weak self] in
                guard let self else { return }
                let hc = a.home + CGPoint(x: 0, y: 30)
                let d2 = self.track(self.dome(radius: 56, at: hc), in: s)
                let g = SKAction.scale(to: 1, duration: 0.14); g.timingMode = .easeOut
                d2.run(.sequence([g, .run { a.sprite.alpha = 1 }, .scale(to: 0.02, duration: 0.14), .removeFromParent()]))
            },
            .wait(forDuration: 0.3),
            .run { [weak self] in
                s.fx.burst(at: a.home + CGPoint(x: 0, y: 30), colors: Self.colors, count: 16, speed: 60...150, life: 0.3...0.5)
                self?.transient.removeAll()
            },
            .run(done),
        ]), withKey: "return")
    }
}

// MARK: - Nox: cape + bats → grapple and glide

final class NoxPower: Power {
    private var batCooldown: CGFloat = 0

    static func spawnBat(at p: CGPoint, in s: HomeScene) {
        let frames = Props.bat
        let b = Props.sprite(frames[0])
        b.position = p
        b.zPosition = 8
        s.fx.effects.addChild(b)
        b.run(.repeatForever(.animate(with: frames, timePerFrame: 0.07)))
        let dx = rnd(-170...170), dy = rnd(60...190)
        b.run(.sequence([.group([.moveBy(x: dx, y: dy, duration: 1.0),
                                 .sequence([.wait(forDuration: 0.7), .fadeOut(withDuration: 0.3)])]),
                         .removeFromParent()]))
    }

    override func dragBegan(_ a: AgentNode, _ s: HomeScene) {
        for _ in 0..<4 { Self.spawnBat(at: a.center + CGPoint(x: rnd(-20...20), y: rnd(-10...20)), in: s) }
        a.variantOverride = 2
    }

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        let sp = speed(velocity)
        a.variantOverride = sp > 150 ? (Int(time * 9) % 2 == 0 ? 2 : 0) : 2
        batCooldown -= dt
        if sp > 1300 && batCooldown <= 0 {
            batCooldown = 0.4
            Self.spawnBat(at: a.center, in: s)
        }
    }

    override func dragEnded(_ a: AgentNode, _ s: HomeScene) {
        a.variantOverride = nil
        super.dragEnded(a, s)
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.center
        let anchor = CGPoint(x: a.home.x + 10, y: min(a.home.y + 110, s.size.height - 8))
        let line = track(FX.line(from: start, to: start, color: 0xB8BCC8, width: 2), in: s)
        let hook = track(Props.sprite(Props.hook), in: s)
        hook.position = start
        let shoot: TimeInterval = 0.14, yank: TimeInterval = 0.3, glide: TimeInterval = 0.42
        let pullTo = anchor - CGPoint(x: 0, y: 60)
        var startFeet = a.position
        a.run(.sequence([
            .customAction(withDuration: shoot) { _, e in
                let t = clamp(e / CGFloat(shoot), 0, 1)
                let tip = lerp(start, anchor, t)
                FX.setLine(line, a.center, tip)
                hook.position = tip
            },
            .run { startFeet = a.position; s.fx.burst(at: anchor, colors: [0xB8BCC8, 0xFFFFFF], count: 6, speed: 30...70, life: 0.15...0.25) },
            .customAction(withDuration: yank) { _, e in
                let t = easeIn(clamp(e / CGFloat(yank), 0, 1))
                a.position = lerp(startFeet, pullTo, t)
                FX.setLine(line, a.center, anchor)
            },
            .run { [weak self] in
                line.removeFromParent(); hook.removeFromParent()
                self?.transient.removeAll()
                a.variantOverride = 2
            },
            .customAction(withDuration: glide) { _, e in
                let t = easeOut(clamp(e / CGFloat(glide), 0, 1))
                a.position = lerp(pullTo, a.home, t) + CGPoint(x: sin(t * .pi * 2) * 10 * (1 - t), y: 0)
                a.zRotation = sin(t * .pi * 2) * 0.12 * (1 - t)
            },
            .run {
                a.variantOverride = nil
                a.zRotation = 0
                for _ in 0..<2 { Self.spawnBat(at: a.center, in: s) }
            },
            .run(done),
        ]), withKey: "return")
    }
}

// MARK: - Ember: embers → fireball rocket

final class EmberPower: Power {
    private var fireball: SKSpriteNode?
    static let flame: [UInt32] = [0xFFD23F, 0xFF8C1A, 0xE0301E, 0xFFF1A8]

    override func dragTick(_ a: AgentNode, _ s: HomeScene, velocity: CGVector, dt: CGFloat, time: TimeInterval) {
        every(26 + speed(velocity) / 50, dt) {
            if Int.random(in: 0..<10) < 7 {
                s.fx.spawn(a.center + CGPoint(x: rnd(-26...26), y: rnd(0...34)), Self.flame.randomElement()!, size: 4,
                           v: CGVector(dx: rnd(-20...20), dy: rnd(50...140)), drag: 1, life: rnd(0.5...1.0))
            } else {
                s.fx.spawn(a.center + CGPoint(x: rnd(-20...20), y: rnd(-28...(-10))), Self.flame.randomElement()!, size: 4,
                           v: CGVector(dx: rnd(-10...10), dy: -20), g: 420, life: rnd(0.4...0.7))
            }
        }
    }

    override func returnHome(_ a: AgentNode, _ s: HomeScene, done: @escaping () -> Void) {
        let start = a.center
        let end = a.home + CGPoint(x: 0, y: 30)
        let ctrl = lerp(start, end, 0.5) + CGPoint(x: 0, y: 170)
        let fb = track(Props.sprite(Props.fireball), in: s)
        fb.position = start
        fb.zPosition = 9
        fireball = fb
        s.fx.flash(at: start, radius: 30, color: 0xFF8C1A)
        a.sprite.alpha = 0
        let dur = clamp(Double(start.distance(to: end) / 1100), 0.4, 0.75)
        a.run(.sequence([
            .customAction(withDuration: dur) { _, e in
                let t = easeInOut(clamp(e / CGFloat(dur), 0, 1))
                let p = quadBezier(start, ctrl, end, t)
                fb.position = CGPoint(x: p.x.rounded(), y: p.y.rounded())
                fb.zRotation += 0.3
                a.position = p - CGPoint(x: 0, y: 30)
            },
            .run { [weak self] in
                self?.fireball = nil
                fb.removeFromParent()
                self?.transient.removeAll()
                a.position = a.home
                a.sprite.alpha = 1
                // Smoke puff + embers.
                for _ in 0..<16 {
                    let ang = rnd(0...(2 * .pi)), sp = rnd(40...100)
                    s.fx.spawn(end, [0x8A8A92, 0xB5B5BC, 0x5E5E66].randomElement()!, size: 8,
                               v: CGVector(dx: cos(ang) * sp, dy: sin(ang) * sp + 30), drag: 2.5, life: rnd(0.5...0.9), shrink: true)
                }
                s.fx.burst(at: end, colors: Self.flame, count: 10, speed: 60...140, life: 0.2...0.4, up: 40)
            },
            .run(done),
        ]), withKey: "return")
    }

    override func returnTick(_ a: AgentNode, _ s: HomeScene, dt: CGFloat) {
        guard let fb = fireball else { return }
        for _ in 0..<3 {
            s.fx.spawn(fb.position + CGPoint(x: rnd(-10...10), y: rnd(-10...10)), Self.flame.randomElement()!, size: [4, 8].randomElement()!,
                       v: CGVector(dx: rnd(-30...30), dy: rnd(-10...40)), life: rnd(0.2...0.4), shrink: true)
        }
    }

    override func cancel(_ a: AgentNode, _ s: HomeScene) {
        fireball = nil
        super.cancel(a, s)
    }
}
