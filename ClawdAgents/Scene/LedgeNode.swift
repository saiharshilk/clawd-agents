import SpriteKit

/// The little platform each agent stands on. Its front edge is the status light bar.
final class LedgeNode: SKNode {
    static let width: CGFloat = 72
    private let strip: SKSpriteNode
    private var segmentNodes: [SKSpriteNode] = []
    private(set) var states: [SessionState] = []

    init(accent: UInt32) {
        let w = LedgeNode.width
        let top = SKSpriteNode(color: NSColor(hex: accent).blended(withFraction: 0.45, of: NSColor(hex: 0x1A1A1E))!,
                               size: CGSize(width: w, height: 4))
        top.anchorPoint = CGPoint(x: 0.5, y: 1)
        top.position = CGPoint(x: 0, y: 0)
        let slab = SKSpriteNode(color: NSColor(hex: 0x2A2A31), size: CGSize(width: w, height: 4))
        slab.anchorPoint = CGPoint(x: 0.5, y: 1)
        slab.position = CGPoint(x: 0, y: -4)
        strip = SKSpriteNode(color: NSColor(hex: 0x1C1C21), size: CGSize(width: w, height: 4))
        strip.anchorPoint = CGPoint(x: 0.5, y: 1)
        strip.position = CGPoint(x: 0, y: -8)
        let shadow = SKSpriteNode(color: NSColor(white: 0, alpha: 0.25), size: CGSize(width: w - 8, height: 4))
        shadow.anchorPoint = CGPoint(x: 0.5, y: 1)
        shadow.position = CGPoint(x: 0, y: -12)
        super.init()
        for n in [shadow, top, slab, strip] { addChild(n) }
        zPosition = 5
    }

    required init?(coder: NSCoder) { fatalError() }

    func setStates(_ s: [SessionState]) {
        guard s != states else { return }
        states = s
        segmentNodes.forEach { $0.removeFromParent() }
        segmentNodes = []
        let shown = Array(s.prefix(5))
        guard !shown.isEmpty else { return }
        let inset: CGFloat = 4, gap: CGFloat = 4
        let n = CGFloat(shown.count)
        let total = LedgeNode.width - inset * 2
        let segW = ((total - gap * (n - 1)) / n).rounded(.down)
        var x = -LedgeNode.width / 2 + inset
        for st in shown {
            let seg = SKSpriteNode(color: st.color, size: CGSize(width: segW, height: 4))
            seg.anchorPoint = CGPoint(x: 0, y: 1)
            seg.position = CGPoint(x: x, y: -8)
            seg.zPosition = 1
            addChild(seg)
            segmentNodes.append(seg)
            x += segW + gap
        }
        if s.count > 5 { // "+n" marker: a brighter last pixel column
            segmentNodes.last?.color = segmentNodes.last!.color.blended(withFraction: 0.4, of: .white)!
        }
    }

    func update(time: TimeInterval) {
        for (i, seg) in segmentNodes.enumerated() {
            switch states[i] {
            case .working:
                let phase = sin(time * 3 + Double(i))
                seg.alpha = CGFloat(0.65 + 0.35 * phase)
            case .needs:
                seg.alpha = Int(time * 4) % 2 == 0 ? 1 : 0.3
            default:
                seg.alpha = 1
            }
        }
    }
}
