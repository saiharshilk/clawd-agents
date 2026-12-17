import SpriteKit

/// Lightweight pixel particles plus one-shot effect nodes (rings, flashes, lightning, afterimages).
final class FX {
    let particles = SKNode()
    let effects = SKNode()

    private struct P {
        let node: SKSpriteNode
        var v: CGVector
        var g: CGFloat
        var drag: CGFloat
        var life: CGFloat
        let maxLife: CGFloat
        let fade: Bool
        let shrink: Bool
        let baseSize: CGFloat
        var exact: CGPoint
    }

    private var ps: [P] = []
    private var pool: [SKSpriteNode] = []

    init() {
        particles.zPosition = 120
        effects.zPosition = 110
    }

    var busy: Bool { !ps.isEmpty || !effects.children.isEmpty }

    func spawn(_ pos: CGPoint, _ color: UInt32, size: CGFloat = 4, v: CGVector = .zero, g: CGFloat = 0,
               drag: CGFloat = 0, life: CGFloat = 0.6, fade: Bool = true, shrink: Bool = false, alpha: CGFloat = 1) {
        guard ps.count < 900 else { return }
        let n = pool.popLast() ?? {
            let s = SKSpriteNode(texture: Props.pixel)
            s.colorBlendFactor = 1
            return s
        }()
        n.color = NSColor(hex: color)
        n.size = CGSize(width: size, height: size)
        n.alpha = alpha
        n.position = CGPoint(x: pos.x.rounded(), y: pos.y.rounded())
        particles.addChild(n)
        ps.append(P(node: n, v: v, g: g, drag: drag, life: life, maxLife: life, fade: fade, shrink: shrink,
                    baseSize: size, exact: pos))
    }

    func burst(at p: CGPoint, colors: [UInt32], count: Int, speed: ClosedRange<CGFloat>, life: ClosedRange<CGFloat> = 0.3...0.6,
               g: CGFloat = 0, size: [CGFloat] = [4], drag: CGFloat = 1.5, up: CGFloat = 0) {
        for _ in 0..<count {
            let a = rnd(0...(2 * .pi))
            let s = rnd(speed)
            spawn(p, colors.randomElement()!, size: size.randomElement()!,
                  v: CGVector(dx: cos(a) * s, dy: sin(a) * s + up), g: g, drag: drag, life: rnd(life))
        }
    }

    func update(_ dt: CGFloat) {
        var i = 0
        while i < ps.count {
            ps[i].life -= dt
            if ps[i].life <= 0 {
                let n = ps[i].node
                n.removeFromParent()
                pool.append(n)
                ps.swapAt(i, ps.count - 1)
                ps.removeLast()
                continue
            }
            var p = ps[i]
            let k = max(0, 1 - p.drag * dt)
            p.v.dx *= k; p.v.dy *= k
            p.v.dy -= p.g * dt
            p.exact.x += p.v.dx * dt
            p.exact.y += p.v.dy * dt
            p.node.position = CGPoint(x: p.exact.x.rounded(), y: p.exact.y.rounded())
            let t = p.life / p.maxLife
            if p.fade { p.node.alpha = min(1, t * 1.6) }
            if p.shrink {
                let s = max(2, (p.baseSize * t / 2).rounded() * 2)
                p.node.size = CGSize(width: s, height: s)
            }
            ps[i] = p
            i += 1
        }
    }

    func clearAll() {
        for p in ps { p.node.removeFromParent() }
        ps.removeAll()
        effects.removeAllChildren()
    }

    // MARK: One-shot effects

    @discardableResult
    func ring(at p: CGPoint, from r0: CGFloat, to r1: CGFloat, color: UInt32, width: CGFloat = 4, duration: TimeInterval = 0.25) -> SKShapeNode {
        let n = SKShapeNode(circleOfRadius: r1)
        n.strokeColor = NSColor(hex: color)
        n.lineWidth = width
        n.fillColor = .clear
        n.isAntialiased = false
        n.position = p
        n.setScale(max(0.01, r0 / r1))
        effects.addChild(n)
        n.run(.sequence([.group([.scale(to: 1, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        return n
    }

    func flash(at p: CGPoint, radius: CGFloat, color: UInt32, duration: TimeInterval = 0.12) {
        let n = SKShapeNode(circleOfRadius: radius)
        n.fillColor = NSColor(hex: color)
        n.strokeColor = .clear
        n.isAntialiased = false
        n.position = p
        n.blendMode = .add
        effects.addChild(n)
        n.run(.sequence([.group([.scale(to: 1.4, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
    }

    func afterimage(of a: AgentNode, tint: UInt32, alpha: CGFloat = 0.5, duration: TimeInterval = 0.3) {
        let s = SKSpriteNode(texture: a.sprite.texture)
        s.size = a.sprite.size
        s.anchorPoint = a.sprite.anchorPoint
        s.position = a.position + a.sprite.position
        s.zRotation = a.zRotation
        s.color = NSColor(hex: tint)
        s.colorBlendFactor = 0.7
        s.alpha = alpha
        effects.addChild(s)
        s.run(.sequence([.fadeOut(withDuration: duration), .removeFromParent()]))
    }

    static func jaggedPath(from a: CGPoint, to b: CGPoint, segments: Int, jag: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: a)
        let d = b - a
        let perp = CGPoint(x: -d.y, y: d.x).normalized
        for i in 1..<segments {
            let t = CGFloat(i) / CGFloat(segments)
            let p = lerp(a, b, t) + perp * rnd(-jag...jag)
            path.addLine(to: CGPoint(x: p.x.rounded(), y: p.y.rounded()))
        }
        path.addLine(to: b)
        return path
    }

    func lightning(from a: CGPoint, to b: CGPoint, color: UInt32, width: CGFloat = 3, jag: CGFloat = 8, life: TimeInterval = 0.12) {
        let segs = max(3, Int(a.distance(to: b) / 14))
        let n = SKShapeNode(path: FX.jaggedPath(from: a, to: b, segments: segs, jag: jag))
        n.strokeColor = NSColor(hex: color)
        n.lineWidth = width
        n.isAntialiased = false
        n.lineJoin = .miter
        n.glowWidth = 0
        effects.addChild(n)
        n.run(.sequence([.wait(forDuration: life * 0.5), .fadeOut(withDuration: life * 0.5), .removeFromParent()]))
    }

    static func line(from a: CGPoint, to b: CGPoint, color: UInt32, width: CGFloat) -> SKShapeNode {
        let path = CGMutablePath()
        path.move(to: a)
        path.addLine(to: b)
        let n = SKShapeNode(path: path)
        n.strokeColor = NSColor(hex: color)
        n.lineWidth = width
        n.isAntialiased = false
        return n
    }

    static func setLine(_ n: SKShapeNode, _ a: CGPoint, _ b: CGPoint) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: a.x.rounded(), y: a.y.rounded()))
        path.addLine(to: CGPoint(x: b.x.rounded(), y: b.y.rounded()))
        n.path = path
    }
}
