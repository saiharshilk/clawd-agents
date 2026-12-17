import SpriteKit

/// Pixel-style speech bubble an agent shows when a session finishes.
final class SpeechBubble: SKNode {
    let sid: String
    private(set) var size: CGSize = .zero
    /// True when the bubble opens to the left of the agent (no room on the right).
    let flipped: Bool

    init(text: String, sid: String, accent: NSColor, flipped: Bool) {
        self.sid = sid
        self.flipped = flipped
        super.init()

        let label = SKLabelNode(fontNamed: "Menlo")
        label.text = text
        label.fontSize = 11
        label.fontColor = NSColor(white: 1, alpha: 0.92)
        label.numberOfLines = 3
        label.preferredMaxLayoutWidth = 220
        label.lineBreakMode = .byWordWrapping
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .center

        let hint = SKLabelNode(fontNamed: "Menlo-Bold")
        hint.text = "click to open ›"
        hint.fontSize = 9
        hint.fontColor = accent
        hint.horizontalAlignmentMode = .left
        hint.verticalAlignmentMode = .bottom

        let pad: CGFloat = 10
        let tb = label.frame
        let w = max(tb.width, hint.frame.width) + pad * 2
        let h = tb.height + 14 + pad * 2
        size = CGSize(width: w.rounded(), height: h.rounded())

        // Body: square corners cut by one pixel step, like the sprites.
        let body = SKShapeNode(path: Self.pixelRect(size))
        body.fillColor = NSColor(hex: 0x1B1B22)
        body.strokeColor = accent
        body.lineWidth = 2
        body.isAntialiased = false
        addChild(body)

        // Tail pointing at the agent's head.
        let tail = CGMutablePath()
        let ty = size.height * 0.35
        if flipped {
            tail.move(to: CGPoint(x: size.width - 1, y: ty + 6))
            tail.addLine(to: CGPoint(x: size.width + 9, y: ty - 4))
            tail.addLine(to: CGPoint(x: size.width - 1, y: ty - 4))
        } else {
            tail.move(to: CGPoint(x: 1, y: ty + 6))
            tail.addLine(to: CGPoint(x: -9, y: ty - 4))
            tail.addLine(to: CGPoint(x: 1, y: ty - 4))
        }
        let t = SKShapeNode(path: tail)
        t.fillColor = NSColor(hex: 0x1B1B22)
        t.strokeColor = accent
        t.lineWidth = 2
        t.isAntialiased = false
        t.zPosition = -1
        addChild(t)

        label.position = CGPoint(x: pad, y: pad + 14 + tb.height / 2)
        hint.position = CGPoint(x: pad, y: pad - 2)
        addChild(label)
        addChild(hint)
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func pixelRect(_ s: CGSize) -> CGPath {
        let p = CGMutablePath(), c: CGFloat = 4
        p.move(to: CGPoint(x: c, y: 0))
        p.addLine(to: CGPoint(x: s.width - c, y: 0))
        p.addLine(to: CGPoint(x: s.width - c, y: c)); p.addLine(to: CGPoint(x: s.width, y: c))
        p.addLine(to: CGPoint(x: s.width, y: s.height - c)); p.addLine(to: CGPoint(x: s.width - c, y: s.height - c))
        p.addLine(to: CGPoint(x: s.width - c, y: s.height)); p.addLine(to: CGPoint(x: c, y: s.height))
        p.addLine(to: CGPoint(x: c, y: s.height - c)); p.addLine(to: CGPoint(x: 0, y: s.height - c))
        p.addLine(to: CGPoint(x: 0, y: c)); p.addLine(to: CGPoint(x: c, y: c))
        p.closeSubpath()
        return p
    }
}
