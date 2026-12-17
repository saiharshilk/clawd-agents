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

    var accentColor: NSColor { NSColor(hex: accent) }
}

enum Roster {
    static func def(_ id: AgentID) -> AgentDef { all.first { $0.id == id }! }

    static let blank = Array(repeating: "................", count: 16)

    static func grid(_ rows: [Int: String]) -> [String] {
        var g = blank
        for (r, s) in rows { g[r] = s }
        return g
    }

    static let all: [AgentDef] = [
        AgentDef(
            id: .scholar, name: "Scholar", job: "Academic research", accent: 0xFFD866,
            palette: ["B": 0xE8B84A, "D": 0xB8862E, "E": 0x1A1A1A, "V": 0x6B3FA0, "K": 0x2B1D3A, "T": 0xFFE58A],
            costume: { _ in
                grid([5: "..VVVVVVVVVVVV..",
                      6: ".....VVVVVV..T..",
                      7: ".............T..",
                      8: "....KKK..KKK....",
                      9: "....K.KKKK.K....",
                      10: "....K.K..K.K....",
                      11: "....KKK..KKK...."])
            },
            backLayer: nil,
            workColors: [0xFFD866, 0xB98CFF, 0xFFF4C2],
            extraArgs: [],
            persona: Personas.scholar),
        AgentDef(
            id: .sensei, name: "Sensei", job: "Tutoring", accent: 0xFF9A4D,
            palette: ["B": 0xE8743B, "D": 0xB4501F, "E": 0x1A1A1A, "N": 0x23305C, "S": 0xC9D1DB, "M": 0x5A6470],
            costume: { _ in
                grid([7: "...NNNSSSSNNN...",
                      8: "...NNNSMMSNNNNN.",
                      9: "..............N."])
            },
            backLayer: nil,
            workColors: [0xFFFFFF, 0xDDE6F0],
            extraArgs: [],
            persona: Personas.sensei),
        AgentDef(
            id: .patch, name: "Patch", job: "Vibe coding", accent: 0xFF4D5E,
            palette: ["B": 0xC8283A, "D": 0x8E1626, "E": 0x1A1A1A, "Y": 0xE8B030, "K": 0x1D1D24, "C": 0x6FF3FF],
            costume: { v in
                if v == 1 {
                    return grid([5: "...KKKKKKKKKK...",
                                 6: "...KCCCCCCCCK...",
                                 12: "...YY......YY..."])
                }
                return grid([6: "......YYYY......",
                             8: "...KKKKKKKKKK...",
                             9: "...KCCCCCCCCK...",
                             10: "...KKKKKKKKKK...",
                             12: "...YY......YY..."])
            },
            backLayer: nil,
            workColors: [0x4DFF88, 0x6FF3FF, 0x2ECC71],
            extraArgs: [],
            persona: Personas.patch),
        AgentDef(
            id: .webby, name: "Webby", job: "Everyday errands + computer control", accent: 0x4D8BFF,
            palette: ["B": 0xE0313F, "D": 0xA3162A, "E": 0x1A1A1A, "L": 0x2456C8,
                      "R": 0xA3162A, "K": 0x1A1A1A, "U": 0x2456C8, "W": 0xF5F5F5],
            costume: { _ in
                grid([2: ".......WW.......",
                      3: ".....RRRRRR.....",
                      4: "....RKRRRRKR....",
                      5: "...RRRKRRKRRR...",
                      6: "...KRRRKKRRRK...",
                      7: "...UUUUUUUUUU..."])
            },
            backLayer: nil,
            workColors: [0xFFFFFF, 0xC9D6FF],
            extraArgs: ["--chrome"],
            persona: Personas.webby),
        AgentDef(
            id: .bolt, name: "Bolt", job: "Quick answers", accent: 0xFFE14D,
            palette: ["B": 0xF5C518, "D": 0xC79A0C, "E": 0x1A1A1A, "R": 0xD62828],
            costume: { _ in
                grid([3: "..R..........R..",
                      4: "...R........R...",
                      5: "..RR........RR..",
                      6: "...R........R...",
                      11: "........R.......",
                      12: ".......R........"])
            },
            backLayer: nil,
            workColors: [0xFFF27A, 0xFFFFFF],
            extraArgs: [],
            persona: Personas.bolt),
        AgentDef(
            id: .hex, name: "Hex", job: "Writing & editing", accent: 0xB07CFF,
            palette: ["B": 0x5B2A86, "D": 0x3D1A5E, "E": 0x7FD4FF, "W": 0xF2F0F5],
            costume: { v in
                var rows: [Int: String] = [4: "....W..W..W.....",
                                           5: "....WW.WW.WW....",
                                           6: "...WWWWWWWWWW..."]
                if v == 1 {
                    rows[7] = "...WWWWWWWWWW..."
                    rows[8] = "...WWWWWWWWWW..."
                } else {
                    rows[9] = "...WWWWWWWWWW..."
                    rows[10] = "...WWWWWWWWWW..."
                }
                return grid(rows)
            },
            backLayer: nil,
            workColors: [0x9A6BFF, 0x2A0B4A, 0xD9C7FF],
            extraArgs: [],
            persona: Personas.hex),
        AgentDef(
            id: .nox, name: "Nox", job: "Planning & organizing", accent: 0xE8C547,
            palette: ["B": 0x4A4A56, "D": 0x33333D, "E": 0xF5F5F5, "K": 0x222229, "Y": 0xE8C547, "C": 0x17171D],
            costume: { v in
                var rows: [Int: String] = [4: "....K......K....",
                                           5: "....KK....KK....",
                                           6: "...KKKKKKKKKK...",
                                           7: "...KKKKKKKKKK...",
                                           8: "...KK......KK...",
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
                if v == 2 { // flared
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
            persona: Personas.nox),
        AgentDef(
            id: .ember, name: "Ember", job: "Health, food & fitness", accent: 0xFF7A2E,
            palette: ["B": 0xF06A28, "D": 0xB8461A, "E": 0x1A1A1A, "Y": 0xFFD23F, "O": 0xFF8C1A, "R": 0xE0301E],
            costume: { v in
                if v == 1 {
                    return grid([2: "......Y....Y....",
                                 3: ".....YO...OY....",
                                 4: "...Y.OOY.YOO....",
                                 5: "...ROYOOOYOOR...",
                                 6: "...RROOOOOORR..."])
                }
                return grid([2: ".....Y....Y.....",
                             3: "....YO...OY.....",
                             4: "....OOY.YOO.Y...",
                             5: "...ROOOYOOOROY..",
                             6: "...RROOOOOORR..."])
            },
            backLayer: nil,
            workColors: [0xC8C8CE, 0xFF8C1A, 0xFFD23F],
            extraArgs: [],
            persona: Personas.ember),
    ]
}
