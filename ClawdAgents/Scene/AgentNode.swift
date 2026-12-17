import SpriteKit

final class AgentNode: SKNode {
    enum Mode { case home, grabbed, returning }

    let def: AgentDef
    let sprite: SKSpriteNode
    let power: Power
    var home: CGPoint = .zero
    var mode: Mode = .home
    /// Where the agent rests when it isn't on its ledge (e.g. standing on the Dock).
    var perch: CGPoint?
    var restPoint: CGPoint { perch ?? home }
    /// True while a copy of this agent is out exploring in the roam window.
    var away = false
    /// When the current return move started; a watchdog lands agents that get stuck.
    var returnStarted: TimeInterval = 0
    /// Offset for the accessory sway loop so agents don't sway in sync.
    let swayPhase = Int.random(in: 0...1)
    private var laptop: SKSpriteNode?
    private(set) var speech: SpeechBubble?

    var pose = Pose() {
        didSet { if pose != oldValue { sprite.texture = AgentArt.texture(def, pose) } }
    }

    /// Variant set by fidgets/powers; overrides the idle variant while non-nil.
    var variantOverride: Int?

    var working = false
    var needsInput = false { didSet { if needsInput != oldValue { updateBubble() } } }

    private var blinkUntil: TimeInterval = 0
    private var nextBlink: TimeInterval = 0
    private var nextFidget: TimeInterval = 0
    private var fidgeting = false
    private var workAcc: CGFloat = 0
    private var bubble: SKSpriteNode?
    private var legsOverrideUntil: TimeInterval = 0

    var center: CGPoint { position + CGPoint(x: 0, y: 30) }

    init(def: AgentDef) {
        self.def = def
        sprite = SKSpriteNode(texture: AgentArt.texture(def, Pose()))
        sprite.size = AgentArt.size
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        power = Powers.make(def.id)
        super.init()
        addChild(sprite)
        zPosition = 10
        let now = CACurrentMediaTime()
        nextBlink = now + Double.random(in: 1...4)
        nextFidget = now + Double.random(in: 6...20)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Hit box in scene coordinates (agent plus the ledge under it).
    var hitRect: CGRect {
        let onLedge = mode == .home && perch == nil
        return CGRect(x: position.x - 36, y: position.y - (onLedge ? 14 : 0), width: 72, height: onLedge ? 80 : 66)
    }

    func update(dt: CGFloat, time: TimeInterval, fx: FX) {
        switch mode {
        case .grabbed:
            pose.armsUp = true
            pose.legs = Int(time * 10) % 2 == 0 ? 3 : (Int(time * 5) % 2 == 0 ? 1 : 2)
            pose.blink = false
            applyVariant(time)
            setLaptop(false)
            return
        case .returning:
            applyVariant(time)
            setLaptop(false)
            return
        case .home:
            break
        }

        pose.armsUp = false
        if time > nextBlink {
            blinkUntil = time + 0.12
            nextBlink = time + Double.random(in: 2.5...6)
        }
        pose.blink = time < blinkUntil
        if time >= legsOverrideUntil { pose.legs = 0 }

        setLaptop(working)
        if working {
            // Types on a tiny laptop with a stepped bob, plus a trickle of themed particles.
            sprite.position.y = Int(time * 3.3) % 2 == 0 ? 0 : 4
            workAcc += dt * 2
            while workAcc >= 1 {
                workAcc -= 1
                let p = position + CGPoint(x: rnd(-26...26), y: rnd(44...60))
                fx.spawn(p, def.workColors.randomElement()!, size: [4, 4, 8].randomElement()!,
                         v: CGVector(dx: rnd(-10...10), dy: rnd(20...45)), life: rnd(0.7...1.2))
            }
        } else if !fidgeting {
            sprite.position.y = 0
        }

        if !fidgeting && !working && time > nextFidget {
            nextFidget = time + Double.random(in: 20...60)
            fidget(fx: fx)
        }
        applyVariant(time)
    }

    private func applyVariant(_ time: TimeInterval) {
        // Accessories sway on a slow 2-frame loop.
        pose.sway = (Int(time * 2.5) + swayPhase) % 2 == 1
        if let v = variantOverride { pose.variant = v; return }
        // Ember's hair flickers all the time.
        pose.variant = def.id == .ember ? (Int(time * 5) % 2) : 0
    }

    private func setLaptop(_ on: Bool) {
        if on, laptop == nil {
            let frames = Props.laptop(accent: def.accent)
            let l = Props.sprite(frames[0])
            l.anchorPoint = CGPoint(x: 0.5, y: 0)
            l.position = CGPoint(x: 20, y: 0)
            l.zPosition = 3
            l.setScale(0.01)
            l.run(.scale(to: 1, duration: 0.15))
            l.run(.repeatForever(.animate(with: frames, timePerFrame: 0.22)))
            addChild(l)
            laptop = l
        } else if !on, let l = laptop {
            laptop = nil
            l.run(.sequence([.scale(to: 0.01, duration: 0.12), .removeFromParent()]))
        }
    }

    // MARK: Speech

    /// Shows a reply in a speech bubble next to the agent, with a little cheer.
    func say(_ text: String, sid: String, sceneWidth: CGFloat) {
        hush(animated: false)
        let flip = position.x + 44 + 260 > sceneWidth
        let b = SpeechBubble(text: text, sid: sid, accent: def.accentColor, flipped: flip)
        b.position = CGPoint(x: flip ? -44 - b.size.width : 44, y: 34)
        b.zPosition = 50
        b.setScale(0.2)
        b.alpha = 0
        addChild(b)
        speech = b
        b.run(.sequence([
            .group([.fadeIn(withDuration: 0.12), .scale(to: 1.08, duration: 0.12)]),
            .scale(to: 1, duration: 0.08),
            .wait(forDuration: 20),
            .run { [weak self] in self?.hush() },
        ]))
        if mode == .home && !fidgeting && sprite.action(forKey: "hop") == nil {
            sprite.run(.sequence([.moveBy(x: 0, y: 12, duration: 0.1), .moveBy(x: 0, y: -12, duration: 0.1),
                                  .moveBy(x: 0, y: 6, duration: 0.07), .moveBy(x: 0, y: -6, duration: 0.07)]), withKey: "hop")
        }
    }

    func hush(animated: Bool = true) {
        guard let b = speech else { return }
        speech = nil
        b.removeAllActions()
        if animated {
            b.run(.sequence([.group([.fadeOut(withDuration: 0.15), .scale(to: 0.6, duration: 0.15)]), .removeFromParent()]))
        } else {
            b.removeFromParent()
        }
    }

    /// The bubble's rect in scene coordinates.
    var speechRect: CGRect? {
        guard let b = speech, !away else { return nil }
        return CGRect(origin: position + b.position, size: b.size).insetBy(dx: -4, dy: -4)
    }

    // MARK: Reactions

    func hoverReact() {
        guard mode == .home, !fidgeting, sprite.action(forKey: "hop") == nil else { return }
        sprite.run(.sequence([.moveBy(x: 0, y: 8, duration: 0.09), .moveBy(x: 0, y: -8, duration: 0.09)]), withKey: "hop")
        blinkUntil = 0
    }

    func land(fx: FX) {
        mode = .home
        zRotation = 0
        variantOverride = nil
        sprite.alpha = 1
        sprite.xScale = 1
        sprite.yScale = 1
        sprite.position = .zero
        position = restPoint
        zPosition = 10
        sprite.run(.sequence([
            .group([.scaleX(to: 1.15, duration: 0.06), .scaleY(to: 0.75, duration: 0.06)]),
            .group([.scaleX(to: 1, duration: 0.12), .scaleY(to: 1, duration: 0.12)]),
        ]))
        fx.burst(at: restPoint + CGPoint(x: 0, y: 2), colors: [0xD8D8DE, 0xA0A0A8], count: 6, speed: 40...90,
                 life: 0.2...0.35, size: [4])
    }

    func hop(to p: CGPoint) {
        let start = position
        run(.customAction(withDuration: 0.35) { node, t in
            let k = t / 0.35
            node.position = lerp(start, p, k) + CGPoint(x: 0, y: sin(k * .pi) * 30)
        })
    }

    private func updateBubble() {
        if needsInput {
            let b = Props.sprite(Props.question)
            b.position = CGPoint(x: 26, y: 74)
            b.zPosition = 2
            b.run(.repeatForever(.sequence([.moveBy(x: 0, y: 4, duration: 0.3), .moveBy(x: 0, y: -4, duration: 0.3)])))
            addChild(b)
            bubble = b
        } else {
            bubble?.removeFromParent()
            bubble = nil
        }
    }

    // MARK: Fidgets

    func fidget(fx: FX) {
        fidgeting = true
        let end = SKAction.run { [weak self] in self?.fidgeting = false; self?.variantOverride = nil }
        switch def.id {
        case .scholar:
            let book = Props.sprite(Props.book)
            book.position = CGPoint(x: 34, y: 54)
            book.setScale(0.01)
            addChild(book)
            let flip = SKAction.sequence([.scaleX(to: -1, duration: 0.14), .scaleX(to: 1, duration: 0.14)])
            book.run(.sequence([.scale(to: 1, duration: 0.15), .wait(forDuration: 0.4), flip, .wait(forDuration: 0.3), flip,
                                .wait(forDuration: 0.5), .scale(to: 0.01, duration: 0.12), .removeFromParent()]))
            run(.sequence([.wait(forDuration: 2.2), end]))
        case .sensei:
            let k = Props.sprite(Props.kunai)
            k.position = CGPoint(x: 0, y: 76)
            addChild(k)
            k.run(.sequence([
                .group([.rotate(byAngle: .pi * 6, duration: 0.9),
                        .sequence([.moveBy(x: 0, y: 26, duration: 0.45), .moveBy(x: 0, y: -26, duration: 0.45)])]),
                .removeFromParent()]))
            run(.sequence([.wait(forDuration: 0.95), end]))
        case .patch:
            variantOverride = 1
            run(.sequence([.wait(forDuration: 0.4), .run { [weak self] in self?.blinkUntil = CACurrentMediaTime() + 0.15 },
                           .wait(forDuration: 0.6), end]))
        case .webby:
            // Backflip off the ledge.
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            sprite.position = CGPoint(x: 0, y: 32)
            sprite.run(.sequence([
                .group([.rotate(byAngle: .pi * 2, duration: 0.5),
                        .sequence([.moveBy(x: 0, y: 26, duration: 0.25), .moveBy(x: 0, y: -26, duration: 0.25)])]),
                .run { [weak self] in
                    self?.sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
                    self?.sprite.position = .zero
                    self?.sprite.zRotation = 0
                }]))
            run(.sequence([.wait(forDuration: 0.55), end]))
        case .bolt:
            legsOverrideUntil = CACurrentMediaTime() + 0.8
            run(.repeat(.sequence([.run { [weak self] in self?.pose.legs = (self?.pose.legs == 1) ? 2 : 1 },
                                   .wait(forDuration: 0.05)]), count: 16))
            fx.burst(at: position + CGPoint(x: 0, y: 4), colors: [0xFFF27A, 0xFFFFFF], count: 6, speed: 60...120, life: 0.15...0.3)
            run(.sequence([.wait(forDuration: 0.85), end]))
        case .hex:
            variantOverride = 1
            run(.sequence([.wait(forDuration: 1.2), end]))
        case .nox:
            variantOverride = 1
            run(.sequence([.wait(forDuration: 1.5), .run { [weak self] in self?.variantOverride = 2 },
                           .wait(forDuration: 0.25), end]))
        case .ember:
            let f = Props.sprite(Props.fireball)
            f.setScale(0.6)
            f.position = CGPoint(x: 30, y: 40)
            addChild(f)
            let toss = SKAction.sequence([.moveBy(x: 0, y: 34, duration: 0.25), .moveBy(x: 0, y: -34, duration: 0.25)])
            toss.timingMode = .easeInEaseOut
            f.run(.sequence([.repeat(toss, count: 3), .removeFromParent()]))
            run(.sequence([.wait(forDuration: 1.55), end]))
        }
    }

    func cancelTransient() {
        removeAllActions()
        sprite.removeAllActions()
        for c in children where c !== sprite && c !== bubble && c !== speech { c.removeFromParent() }
        laptop = nil
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.position = .zero
        sprite.zRotation = 0
        sprite.alpha = 1
        sprite.xScale = 1
        sprite.yScale = 1
        fidgeting = false
        variantOverride = nil
    }
}
