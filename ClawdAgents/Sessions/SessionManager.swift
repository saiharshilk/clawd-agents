import AppKit
import Combine

enum SessionState: String, Codable {
    case working, needs, done, viewed, error

    /// States that light up a ledge segment.
    var isLit: Bool { self != .viewed }

    var color: NSColor {
        switch self {
        case .working: return NSColor(hex: 0x3DDC84)
        case .needs: return NSColor(hex: 0xFFB020)
        case .done: return NSColor(hex: 0x4AA3FF)
        case .error: return NSColor(hex: 0xFF4D4D)
        case .viewed: return NSColor(hex: 0x6A6A74)
        }
    }

    var label: String {
        switch self {
        case .working: return "Working"
        case .needs: return "Needs you"
        case .done: return "Done"
        case .error: return "Error"
        case .viewed: return "Idle"
        }
    }
}

struct Session: Codable, Identifiable, Equatable {
    let id: String
    let agent: AgentID
    let prompt: String
    let folder: String
    var windowId: Int?
    var state: SessionState
    let started: Date
    var lastStatus: Date
    /// One-line summary of Claude's last reply, set when the session stops.
    var reply: String?
}

/// Launches Claude Code sessions and keeps their status in sync with the hook files.
final class SessionManager: ObservableObject {
    static let shared = SessionManager()

    @Published private(set) var sessions: [Session] = []

    private var dirSource: DispatchSourceFileSystemObject?
    private var timers: [Timer] = []

    func sessions(for id: AgentID) -> [Session] { sessions.filter { $0.agent == id } }
    func litStates(for id: AgentID) -> [SessionState] { sessions(for: id).map(\.state).filter(\.isLit) }
    var anyWorking: Bool { sessions.contains { $0.state == .working || $0.state == .needs } }

    func start() {
        if let d = try? Data(contentsOf: Paths.sessionsFile),
           let s = try? JSONDecoder().decode([Session].self, from: d) {
            sessions = s
        }
        watchStatusDir()
        timers.append(Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.readStatuses() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.reconcileTerminal() })
        readStatuses()
        reconcileTerminal()
    }

    private func save() {
        if let d = try? JSONEncoder().encode(sessions) { try? d.write(to: Paths.sessionsFile, options: .atomic) }
    }

    private func mutate(_ body: (inout [Session]) -> Void) {
        var s = sessions
        body(&s)
        if s != sessions { sessions = s; save() }
    }

    // MARK: Launch

    func launch(agent: AgentID, prompt: String, attachments: [URL], folder: URL) {
        let def = Roster.def(agent)
        let sid = UUID().uuidString.lowercased()
        var text = prompt
        if !attachments.isEmpty {
            text += "\n\nAttached files:\n" + attachments.map { "- \($0.path)" }.joined(separator: "\n")
        }
        let promptFile = Paths.promptsDir.appendingPathComponent("\(sid).txt")
        try? text.write(to: promptFile, atomically: true, encoding: .utf8)

        var args = ["--settings", Paths.hooksJSON.path] + def.extraArgs
        let home = Paths.agentFolder(agent)
        var appendPersona = ""
        if folder.standardizedFileURL != home.standardizedFileURL {
            // Working in someone else's project: keep its CLAUDE.md, add this agent's persona on top.
            appendPersona = " --append-system-prompt \"$(cat \(shellQuote(Paths.persona(agent).path)))\""
        }
        args = args.map(shellQuote)
        let cmd = "cd \(shellQuote(folder.path)) && clear && CLAWD_AGENT=\(agent.rawValue) CLAWD_SID=\(sid) "
            + "\(shellQuote(Workspace.claudePath)) \(args.joined(separator: " "))\(appendPersona) -- \"$(cat \(shellQuote(promptFile.path)))\""

        let now = Date()
        let session = Session(id: sid, agent: agent, prompt: prompt, folder: folder.path, windowId: nil,
                              state: .working, started: now, lastStatus: now)
        mutate { $0.append(session) }

        let name = SettingsStore.shared.name(agent)
        let short = prompt.replacingOccurrences(of: "\n", with: " ").prefix(40)
        TerminalBridge.launch(command: cmd, title: "\(name) · \(short)") { [weak self] wid in
            self?.mutate { list in
                guard let i = list.firstIndex(where: { $0.id == sid }) else { return }
                if let wid { list[i].windowId = wid } else { list[i].state = .error }
            }
        }
    }

    // MARK: Jump / clear

    func jump(_ s: Session) {
        if let w = s.windowId { TerminalBridge.focus(windowId: w) }
        markViewed(s.id)
    }

    func markViewed(_ sid: String) {
        mutate { list in
            guard let i = list.firstIndex(where: { $0.id == sid }) else { return }
            if list[i].state == .done || list[i].state == .error { list[i].state = .viewed }
        }
    }

    func clearFinished(for agent: AgentID? = nil) {
        mutate { list in
            for i in list.indices where (agent == nil || list[i].agent == agent) && list[i].state == .done {
                list[i].state = .viewed
            }
        }
    }

    private func remove(_ sid: String) {
        mutate { $0.removeAll { $0.id == sid } }
        try? FileManager.default.removeItem(at: Paths.statusDir.appendingPathComponent("\(sid).json"))
        try? FileManager.default.removeItem(at: Paths.promptsDir.appendingPathComponent("\(sid).txt"))
        try? FileManager.default.removeItem(at: Paths.statusDir.appendingPathComponent("\(sid).stop"))
    }

    // MARK: Status files

    private func watchStatusDir() {
        let fd = open(Paths.statusDir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self] in self?.readStatuses() }
        src.setCancelHandler { close(fd) }
        src.resume()
        dirSource = src
    }

    private struct StatusFile: Decodable { let sid: String; let agent: String; let state: String }

    func readStatuses() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: Paths.statusDir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        var ended: [String] = []
        mutate { list in
            for f in files where f.pathExtension == "json" {
                guard let d = try? Data(contentsOf: f), let st = try? JSONDecoder().decode(StatusFile.self, from: d) else { continue }
                let mtime = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
                if st.state == "ended" { ended.append(st.sid); continue }
                let newState: SessionState
                switch st.state {
                case "needs": newState = .needs
                case "done": newState = .done
                default: newState = .working
                }
                if let i = list.firstIndex(where: { $0.id == st.sid }) {
                    guard mtime > list[i].lastStatus else { continue }
                    list[i].lastStatus = mtime
                    list[i].state = newState
                    if newState == .done { list[i].reply = Reply.summary(sid: st.sid) }
                } else if let agent = AgentID(rawValue: st.agent) {
                    // A session we lost track of (e.g. the app restarted). Show it; window unknown.
                    list.append(Session(id: st.sid, agent: agent, prompt: "(session)", folder: "", windowId: nil,
                                        state: newState, started: mtime, lastStatus: mtime,
                                        reply: newState == .done ? Reply.summary(sid: st.sid) : nil))
                }
            }
        }
        for sid in ended { remove(sid) }
    }

    /// Removes sessions whose Terminal window is gone, and clears "done" when you look at its window.
    func reconcileTerminal() {
        guard !sessions.isEmpty else { return }
        TerminalBridge.snapshot { [weak self] snap in
            guard let self else { return }
            let now = Date()
            var gone: [String] = []
            for s in self.sessions where now.timeIntervalSince(s.started) > 8 {
                if !snap.running { gone.append(s.id); continue }
                if let w = s.windowId, let ids = snap.windowIds, !ids.contains(w) { gone.append(s.id) }
            }
            for sid in gone { self.remove(sid) }
            if let front = snap.frontId, let s = self.sessions.first(where: { $0.windowId == front && $0.state == .done }) {
                self.markViewed(s.id)
            }
        }
    }
}

/// Pulls Claude's last reply out of a stopped session and shortens it for the speech bubble.
enum Reply {
    static func summary(sid: String) -> String? {
        guard let full = lastMessage(sid: sid) else { return nil }
        return shorten(full)
    }

    static func lastMessage(sid: String) -> String? {
        let url = Paths.statusDir.appendingPathComponent("\(sid).stop")
        guard let d = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        if let m = obj["last_assistant_message"] as? String, !m.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return m
        }
        guard let path = obj["transcript_path"] as? String, let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        // Only the end of the transcript matters.
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 400_000 ? size - 400_000 : 0)
        guard let tail = try? h.readToEnd(), let text = String(data: tail, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() {
            guard let ld = line.data(using: .utf8),
                  let e = try? JSONSerialization.jsonObject(with: ld) as? [String: Any],
                  e["type"] as? String == "assistant",
                  let msg = e["message"] as? [String: Any] else { continue }
            var parts: [String] = []
            if let c = msg["content"] as? String { parts = [c] }
            if let arr = msg["content"] as? [[String: Any]] {
                parts = arr.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
            }
            let joined = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { return joined }
        }
        return nil
    }

    /// First sentence of the reply as plain text, at most `limit` characters.
    static func shorten(_ text: String, limit: Int = 96) -> String? {
        var lines: [String] = []
        var headings: [String] = []
        var inCode = false
        for raw in text.components(separatedBy: .newlines) {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") { inCode.toggle(); continue }
            if inCode || l.isEmpty || l.hasPrefix("|") || l == "---" { continue }
            let isHeading = l.hasPrefix("#")
            var t = l
            while let f = t.first, "#>-*+ ".contains(f) { t.removeFirst() }
            if let r = t.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) { t.removeSubrange(r) }
            for m in ["**", "__", "`"] { t = t.replacingOccurrences(of: m, with: "") }
            t = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            if t.isEmpty { continue }
            if isHeading { headings.append(t); continue }
            lines.append(t)
            if lines.joined(separator: " ").count > limit * 2 { break }
        }
        if lines.isEmpty { lines = headings }
        var s = lines.joined(separator: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard !s.isEmpty else { return nil }
        // End at the first sentence when it is long enough to say something.
        if let r = s.range(of: #"[.!?](\s|$)"#, options: .regularExpression),
           s.distance(from: s.startIndex, to: r.lowerBound) >= 12 {
            s = String(s[..<r.upperBound]).trimmingCharacters(in: .whitespaces)
        }
        if s.count > limit {
            var cut = String(s.prefix(limit - 1))
            if let sp = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: sp) > limit / 2 { cut = String(cut[..<sp]) }
            s = cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-")) + "…"
        }
        return s
    }
}
