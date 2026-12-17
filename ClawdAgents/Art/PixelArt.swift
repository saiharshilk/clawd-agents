import AppKit
import SpriteKit

/// A tiny RGBA canvas for building pixel art in code.
final class Canvas {
    let w: Int, h: Int
    private(set) var bytes: [UInt8]

    init(_ w: Int, _ h: Int) {
        self.w = w; self.h = h
        bytes = Array(repeating: 0, count: w * h * 4)
    }

    func set(_ x: Int, _ y: Int, _ rgb: UInt32, alpha: UInt8 = 255) {
        guard x >= 0, y >= 0, x < w, y < h else { return }
        let i = (y * w + x) * 4
        let a = Double(alpha) / 255
        bytes[i] = UInt8(Double((rgb >> 16) & 0xFF) * a)
        bytes[i + 1] = UInt8(Double((rgb >> 8) & 0xFF) * a)
        bytes[i + 2] = UInt8(Double(rgb & 0xFF) * a)
        bytes[i + 3] = alpha
    }

    func clear(_ x: Int, _ y: Int) {
        guard x >= 0, y >= 0, x < w, y < h else { return }
        let i = (y * w + x) * 4
        bytes[i] = 0; bytes[i + 1] = 0; bytes[i + 2] = 0; bytes[i + 3] = 0
    }

    /// Draws a grid of chars. '.' and ' ' are transparent; '_' erases.
    func draw(_ grid: [String], _ palette: [Character: UInt32], dx: Int = 0, dy: Int = 0) {
        for (y, row) in grid.enumerated() {
            for (x, ch) in row.enumerated() {
                if ch == "." || ch == " " { continue }
                if ch == "_" { clear(x + dx, y + dy); continue }
                if let c = palette[ch] { set(x + dx, y + dy, c) }
            }
        }
    }

    func cgImage() -> CGImage {
        let data = Data(bytes) as CFData
        let provider = CGDataProvider(data: data)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    func texture() -> SKTexture {
        let t = SKTexture(cgImage: cgImage())
        t.filteringMode = .nearest
        return t
    }
}

struct Pose: Hashable {
    /// 0 stand, 1 left legs lifted, 2 right legs lifted, 3 kick (spread)
    var legs = 0
    var blink = false
    var armsUp = false
    var variant = 0
    /// Second frame of the accessory sway loop.
    var sway = false
}

enum AgentArt {
    /// Points per sprite pixel on screen.
    static let scale: CGFloat = 4
    static let size = CGSize(width: 64, height: 64)

    private static var cache: [String: SKTexture] = [:]

    static func texture(_ def: AgentDef, _ pose: Pose) -> SKTexture {
        let key = "\(def.id.rawValue)-\(pose.legs)-\(pose.blink)-\(pose.armsUp)-\(pose.variant)-\(pose.sway)"
        if let t = cache[key] { return t }
        let t = canvas(def, pose).texture()
        cache[key] = t
        return t
    }

    static func icon(_ def: AgentDef) -> NSImage {
        let cg = canvas(def, Pose()).cgImage()
        return NSImage(cgImage: cg, size: NSSize(width: 16, height: 16))
    }

    static func canvas(_ def: AgentDef, _ pose: Pose) -> Canvas {
        let c = Canvas(16, 16)
        let p = def.palette
        let B = p["B"]!, D = p["D"]!, E = p["E"]!, L = p["L"] ?? p["B"]!

        if let back = def.backLayer { c.draw(back(pose.variant), p) }

        // Body
        for y in 7...13 { for x in 3...12 { c.set(x, y, y == 13 ? D : B) } }

        // Arms
        if pose.armsUp {
            for (x, y) in [(2, 9), (2, 8), (1, 7), (1, 6)] { c.set(x, y, B); c.set(15 - x, y, B) }
        } else {
            for x in [1, 2, 13, 14] { for y in 10...11 { c.set(x, y, B) } }
        }

        // Legs
        let legX = [4, 6, 9, 11]
        switch pose.legs {
        case 1:
            for x in legX { c.set(x, 14, L) }
            for x in [9, 11] { c.set(x, 15, L) }
        case 2:
            for x in legX { c.set(x, 14, L) }
            for x in [4, 6] { c.set(x, 15, L) }
        case 3:
            for (x, y) in [(4, 14), (3, 15), (6, 14), (6, 15), (9, 14), (9, 15), (11, 14), (12, 15)] { c.set(x, y, L) }
        default:
            for x in legX { c.set(x, 14, L); c.set(x, 15, L) }
        }

        // Eyes
        if pose.blink {
            c.set(5, 10, E); c.set(10, 10, E)
        } else {
            for y in 9...10 { c.set(5, y, E); c.set(10, y, E) }
        }

        c.draw(def.costume(pose.variant), p)
        if pose.sway, let sway = def.sway { c.draw(sway(pose.variant), p) }
        return c
    }
}

/// Small pixel props used by fidgets and powers.
enum Props {
    private static var cache: [String: SKTexture] = [:]

    static func tex(_ name: String, _ grid: [String], _ pal: [Character: UInt32]) -> SKTexture {
        if let t = cache[name] { return t }
        let w = grid.map(\.count).max() ?? 1
        let c = Canvas(w, grid.count)
        c.draw(grid, pal)
        let t = c.texture()
        cache[name] = t
        return t
    }

    static func sprite(_ t: SKTexture) -> SKSpriteNode {
        let s = SKSpriteNode(texture: t)
        s.size = CGSize(width: t.size().width * AgentArt.scale, height: t.size().height * AgentArt.scale)
        return s
    }

    static var book: SKTexture {
        tex("book", [".WWW.WWW.",
                     "VWWWVWWWV",
                     "VWKWVWKWV",
                     "VWWWVWWWV",
                     ".VVVVVVV."],
            ["W": 0xFFF8E6, "V": 0x6B3FA0, "K": 0x8C7A9E])
    }

    static var kunai: SKTexture {
        tex("kunai", ["K....SS..",
                      ".KKKSSSSS",
                      "K....SS.."],
            ["K": 0x2A2A33, "S": 0xD6DEE8])
    }

    static var fireball: SKTexture {
        tex("fireball", ["..RRR..",
                         ".ROOOR.",
                         "ROYYYOR",
                         "ROYWYOR",
                         "ROYYYOR",
                         ".ROOOR.",
                         "..RRR.."],
            ["R": 0xE0301E, "O": 0xFF8C1A, "Y": 0xFFD23F, "W": 0xFFF6D0])
    }

    static var bat: [SKTexture] {
        let pal: [Character: UInt32] = ["K": 0x15151A, "Y": 0xE8C547]
        return [tex("bat0", ["K.....K",
                             "KK.K.KK",
                             ".KYKYK.",
                             "...K..."], pal),
                tex("bat1", ["..K.K..",
                             ".KYKYK.",
                             "KK.K.KK",
                             "K.....K"], pal)]
    }

    static var question: SKTexture {
        tex("question", [".WWWWW.",
                         "WWKKKWW",
                         "WWWWKWW",
                         "WWWKKWW",
                         "WWWKWWW",
                         "WWWWWWW",
                         "WWWKWWW",
                         ".WWWWW.",
                         "..W...."],
            ["W": 0xFFF4D6, "K": 0x1A1A1A])
    }

    static var hook: SKTexture {
        tex("hook", [".K.K.",
                     "KK.KK",
                     "..K..",
                     "..K.."],
            ["K": 0xB8BCC8])
    }

    /// Tiny laptop shown while an agent works. Code lines (in the agent's accent color) scroll on 3 frames.
    static func laptop(accent: UInt32) -> [SKTexture] {
        let frames = [["GGCGC", "CGGGC", "GCCCC"],
                      ["CGGGC", "GCCCC", "GGGCC"],
                      ["GCCCC", "GGGCC", "GGCGC"]]
        let pal: [Character: UInt32] = ["K": 0x2B2B33, "C": 0x14161C, "G": accent, "S": 0xB8BCC8]
        return frames.enumerated().map { i, rows in
            tex("laptop-\(accent)-\(i)", ["..KKKKKKK..",
                                           "..K" + rows[0] + "K..",
                                           "..K" + rows[1] + "K..",
                                           "..K" + rows[2] + "K..",
                                           "..KKKKKKK..",
                                           ".SSSSSSSSS.",
                                           "SSSSSSSSSSS"], pal)
        }
    }

    /// Striped parachute canopy with strings, 16×8.
    static var parachute: SKTexture {
        tex("parachute", [".....OOOOOO.....",
                          "...OOWWOOWWOO...",
                          "..OWWOOWWOOWWO..",
                          ".OOWWOOWWOOWWOO.",
                          ".K..K......K..K.",
                          "..K..K....K..K..",
                          "...K..K..K..K...",
                          "....K.K..K.K...."],
            ["O": 0xC8603F, "W": 0xF5E9DA, "K": 0x9A9AA0])
    }

    /// A 1×1 white pixel used for particles; tinted per particle.
    static let pixel: SKTexture = {
        let c = Canvas(1, 1)
        c.set(0, 0, 0xFFFFFF)
        return c.texture()
    }()
}

/// Template image for the menu bar: a tiny Clawd silhouette with eye holes.
enum MenuIcon {
    static func image(dot: Bool) -> NSImage {
        let grid = ["................",
                    "................",
                    "................",
                    "..############..",
                    "..############..",
                    "..##.######.##..",
                    "..##.######.##..",
                    "################",
                    "################",
                    "..############..",
                    "..############..",
                    "...#.#....#.#...",
                    "...#.#....#.#...",
                    "................",
                    "................",
                    "................"]
        // 2× bitmap so each sprite pixel is a crisp 1pt square on Retina.
        let c = Canvas(32, 32)
        for (y, row) in grid.enumerated() {
            for (x, ch) in row.enumerated() where ch == "#" {
                for dy in 0...1 { for dx in 0...1 { c.set(x * 2 + dx, y * 2 + dy, 0x000000) } }
            }
        }
        if dot { // small badge in the corner when sessions are active
            for y in 0...5 { for x in 26...31 { if !((y == 0 || y == 5) && (x == 26 || x == 31)) { c.set(x, y, 0x000000) } } }
        }
        let img = NSImage(cgImage: c.cgImage(), size: NSSize(width: 16, height: 16))
        img.isTemplate = true
        return img
    }
}
