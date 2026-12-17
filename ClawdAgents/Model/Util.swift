import AppKit

extension NSColor {
    /// 0xRRGGBB
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Geometry helpers

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
    var length: CGFloat { hypot(x, y) }
    var normalized: CGPoint { let l = length; return l > 0.0001 ? CGPoint(x: x / l, y: y / l) : .zero }
    func distance(to p: CGPoint) -> CGFloat { (self - p).length }
}

func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t)) }
func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

func quadBezier(_ p0: CGPoint, _ c: CGPoint, _ p1: CGPoint, _ t: CGFloat) -> CGPoint {
    let u = 1 - t
    return p0 * (u * u) + c * (2 * u * t) + p1 * (t * t)
}

func easeInOut(_ t: CGFloat) -> CGFloat { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }
func easeIn(_ t: CGFloat) -> CGFloat { t * t }
func easeOut(_ t: CGFloat) -> CGFloat { 1 - (1 - t) * (1 - t) }

func rnd(_ r: ClosedRange<CGFloat>) -> CGFloat { CGFloat.random(in: r) }

// MARK: - Paths

enum Paths {
    static let fm = FileManager.default
    static let support: URL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ClawdAgents", isDirectory: true)
    static let statusDir = support.appendingPathComponent("status", isDirectory: true)
    static let promptsDir = support.appendingPathComponent("prompts", isDirectory: true)
    static let hooksJSON = support.appendingPathComponent("hooks.json")
    static let statusScript = support.appendingPathComponent("clawd-status.sh")
    static let sessionsFile = support.appendingPathComponent("sessions.json")
    static let settingsFile = support.appendingPathComponent("settings.json")
    static let agentsRoot = fm.homeDirectoryForCurrentUser.appendingPathComponent("ClawdAgents", isDirectory: true)

    static func agentFolder(_ id: AgentID) -> URL { agentsRoot.appendingPathComponent(id.rawValue, isDirectory: true) }
    static func persona(_ id: AgentID) -> URL { agentFolder(id).appendingPathComponent("CLAUDE.md") }
}

/// Wraps a string in single quotes for /bin/sh.
func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
