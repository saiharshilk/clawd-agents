import AppKit

enum AgentID: String, CaseIterable, Codable, Identifiable {
    case scholar, sensei, patch, webby, bolt, hex, nox, ember
    var id: String { rawValue }
}

/// Everything that makes one agent itself: name, job, art and how its Claude Code session starts.
struct AgentDef {
    let id: AgentID
    let name: String
    let job: String
    let accent: UInt32
    /// Pixel palette. Required keys: B body, D body shade, E eyes. Optional: L legs. Costume keys are agent specific.
    let palette: [Character: UInt32]
    /// Costume overlay drawn on top of the body, 16 rows of 16 chars ('.' = transparent). Indexed by pose variant.
    let costume: (Int) -> [String]
    /// Drawn behind the body (capes).
    let backLayer: ((Int) -> [String])?
    /// Particle colors used while the agent is working.
    let workColors: [UInt32]
    /// Extra CLI flags for this agent's `claude` sessions.
    let extraArgs: [String]
    let persona: String
    /// Overlay for the second frame of the idle accessory sway (variant → grid). '_' erases.
    var sway: ((Int) -> [String])? = nil

    var accentColor: NSColor { NSColor(hex: accent) }
}

enum Roster {
    static func def(_ id: AgentID) -> AgentDef { all.first { $0.id == id }! }

    static let blank = Array(repeating: "................", count: 16)

    /// Builds a 16×16 grid from individual pixels: (x, y, char).
    static func pixels(_ list: [(Int, Int, Character)]) -> [String] {
        var rows = blank.map { Array($0) }
        for (x, y, ch) in list where y >= 0 && y < 16 && x >= 0 && x < 16 { rows[y][x] = ch }
        return rows.map { String($0) }
    }

    static func grid(_ rows: [Int: String]) -> [String] {
        var g = blank
        for (r, s) in rows { g[r] = s }
        return g
    }

    /// Every agent is the same Claude-orange Clawd; only a small accessory sets them apart.
    static let clawd: [Character: UInt32] = ["B": 0xD97757, "D": 0xB4583A, "E": 0x1A1A1A]

    static func pal(_ extra: [Character: UInt32]) -> [Character: UInt32] { clawd.merging(extra) { _, new in new } }

    static let all: [AgentDef] = [
        AgentDef(
            id: .scholar, name: "Scholar", job: "Academic research", accent: 0xFFD866,
            palette: pal(["K": 0x2B2F5A, "T": 0xFFD866]),
            costume: { _ in // graduation cap with a gold tassel
                grid([5: "..KKKKKKKKKKKK..",
                      6: ".....KKKKKK..T..",
                      7: ".............T.."])
            },
            backLayer: nil,
            workColors: [0xFFD866, 0xB98CFF, 0xFFF4C2],
            extraArgs: [],
            persona: Personas.scholar,
            sway: { _ in pixels([(13, 6, "_"), (13, 7, "_"), (14, 6, "T"), (14, 7, "T")]) }),
        AgentDef(
            id: .sensei, name: "Sensei", job: "Tutoring", accent: 0x6F8BFF,
            palette: pal(["N": 0x23305C, "S": 0xC9D1DB]),
            costume: { _ in // ninja headband with a metal plate and a tail
                grid([7: "...NNNNSSNNNNN..",
                      8: "..............N."])
            },
            backLayer: nil,
            workColors: [0xFFFFFF, 0xDDE6F0],
            extraArgs: [],
            persona: Personas.sensei,
            sway: { _ in pixels([(14, 8, "_"), (14, 7, "N"), (15, 7, "N")]) }),
        AgentDef(
            id: .patch, name: "Patch", job: "Vibe coding", accent: 0x6FF3FF,
            palette: pal(["K": 0x2B2B33, "C": 0x6FF3FF, "c": 0x2F8F99]),
            costume: { v in // headphones with cyan LEDs (bounce up on fidget)
                let rows = [".....KKKKKK.....",
                            "....K......K....",
                            "...K........K...",
                            "..CK........KC..",
                            "..CK........KC.."]
                var g: [Int: String] = [:]
                let top = v == 1 ? 4 : 5
                for (i, r) in rows.enumerated() { g[top + i] = r }
                return grid(g)
            },
            backLayer: nil,
            workColors: [0x4DFF88, 0x6FF3FF, 0x2ECC71],
            extraArgs: [],
            persona: Personas.patch,
            sway: { v in let r = v == 1 ? 7 : 8; return pixels([(2, r, "c"), (13, r, "c"), (2, r + 1, "c"), (13, r + 1, "c")]) }),
        AgentDef(
            id: .webby, name: "Webby", job: "Errands + computer control", accent: 0xE0313F,
            palette: pal(["R": 0xC8283A, "K": 0x1A1A1A, "U": 0x2456C8, "W": 0xF5F5F5]),
            costume: { _ in // little web beanie
                grid([3: ".......WW.......",
                      4: ".....RKRRKR.....",
                      5: "....RRKRRKRR....",
                      6: "...UUUUUUUUUU..."])
            },
            backLayer: nil,
            workColors: [0xFFFFFF, 0xC9D6FF],
            extraArgs: ["--chrome"],
            persona: Personas.webby,
            sway: { _ in pixels([(7, 3, "_"), (9, 3, "W")]) }),
        AgentDef(
            id: .bolt, name: "Bolt", job: "Quick answers", accent: 0xFFE14D,
            palette: pal(["Y": 0xFFE14D]),
            costume: { _ in // lightning ear streaks + chest bolt
                grid([4: "..Y..........Y..",
                      5: "...Y........Y...",
                      6: "..YY........YY..",
                      11: "........Y.......",
                      12: ".......Y........"])
            },
            backLayer: nil,
            workColors: [0xFFF27A, 0xFFFFFF],
            extraArgs: [],
            persona: Personas.bolt,
            sway: { _ in pixels([(2, 4, "_"), (13, 4, "_"), (1, 3, "Y"), (14, 3, "Y")]) }),
        AgentDef(
            id: .hex, name: "Hex", job: "Writing & editing", accent: 0xB07CFF,
            palette: pal(["W": 0xF2F0F5, "E": 0x7FD4FF]),
            costume: { v in // white blindfold; lifted on fidget to show blue eyes
                let r0 = v == 1 ? 7 : 9
                return grid([r0: "...WWWWWWWWWWW..",
                             r0 + 1: "...WWWWWWWWWW.W."])
            },
            backLayer: nil,
            workColors: [0x9A6BFF, 0x2A0B4A, 0xD9C7FF],
            extraArgs: [],
            persona: Personas.hex,
            sway: { v in let r = v == 1 ? 8 : 10; return pixels([(14, r, "_"), (15, r - 1, "W")]) }),
        AgentDef(
            id: .nox, name: "Nox", job: "Planning & organizing", accent: 0xE8C547,
            palette: pal(["K": 0x24242B, "Y": 0xE8C547, "C": 0x24242B, "W": 0xFFF6C8]),
            costume: { v in // pointy cowl ears + utility belt
                var rows: [Int: String] = [5: "....K......K....",
                                           6: "....KK....KK....",
                                           12: "...YYYYYYYYYY..."]
                if v == 1 { // wrapped in cape
                    rows[11] = "..CCCCCCCCCCCC.."
                    rows[12] = "..CCCCCCCCCCCC.."
                    rows[13] = "..CCCCCCCCCCCC.."
                    rows[14] = "..CC.C....C.CC.."
                }
                return grid(rows)
            },
            backLayer: { v in
                if v == 2 { // flared cape
                    return grid([7: "CC............CC",
                                  8: "CCC..........CCC",
                                  9: "CCC..........CCC",
                                  10: ".CC..........CC.",
                                  11: ".CC..........CC.",
                                  12: "..C..........C.."])
                }
                return grid([8: "..C..........C..",
                             9: "..C..........C..",
                             10: "..C..........C..",
                             11: "..C..........C..",
                             12: "..C..........C..",
                             13: "..CC........CC..",
                             14: "..C..........C.."])
            },
            workColors: [0xE8C547, 0xF5F5F5],
            extraArgs: [],
            persona: Personas.nox,
            sway: { v in v == 1 ? blank : pixels([(7, 12, "W"), (8, 12, "W")]) }),
        AgentDef(
            id: .ember, name: "Ember", job: "Health, food & fitness", accent: 0xFF7A2E,
            palette: pal(["Y": 0xFFD23F, "O": 0xFF8C1A, "R": 0xE0301E]),
            costume: { v in // small flickering flame tuft
                if v == 1 {
                    return grid([3: ".......Y........",
                                 4: "......Y.OY......",
                                 5: "......OYOOY.....",
                                 6: ".....ROOYOOR...."])
                }
                return grid([3: "........Y.......",
                             4: ".......YO.Y.....",
                             5: "......YOOYO.....",
                             6: ".....ROOYOOR...."])
            },
            backLayer: nil,
            workColors: [0xC8C8CE, 0xFF8C1A, 0xFFD23F],
            extraArgs: [],
            persona: Personas.ember),
    ]
}
