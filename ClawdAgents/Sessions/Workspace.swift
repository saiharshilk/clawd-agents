import Foundation

/// Creates the agent folders, starter personas, the status hook script and the hooks settings file.
enum Workspace {
    static func bootstrap() {
        let fm = FileManager.default
        for dir in [Paths.support, Paths.statusDir, Paths.promptsDir, Paths.agentsRoot] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        for def in Roster.all {
            try? fm.createDirectory(at: Paths.agentFolder(def.id), withIntermediateDirectories: true)
            let persona = Paths.persona(def.id)
            renameInPersona(persona, def)
            if !fm.fileExists(atPath: persona.path) {
                try? (def.persona + "\n").write(to: persona, atomically: true, encoding: .utf8)
            }
        }
        writeHookScript()
        writeHooksJSON()
    }

    static let hookScript = """
    #!/bin/sh
    # Clawd Agents status hook. Claude Code runs this on session events;
    # it records the session state so the desktop widget can light the ledge.
    [ -z "$CLAWD_SID" ] && exit 0
    state="$1"
    input=$(cat)
    if [ "$state" = "needs" ]; then
      case "$input" in
        *idle_prompt*) exit 0 ;;
        *permission*|*Permission*) ;;
        *) exit 0 ;;
      esac
    fi
    dir="$HOME/Library/Application Support/ClawdAgents/status"
    mkdir -p "$dir"
    tmp="$dir/.$CLAWD_SID.tmp"
    # On Stop, keep the hook input (it names the transcript) so the widget can show the reply.
    [ "$state" = "done" ] && printf '%s' "$input" > "$dir/$CLAWD_SID.stop"
    printf '{"sid":"%s","agent":"%s","state":"%s","ts":%s}\\n' "$CLAWD_SID" "$CLAWD_AGENT" "$state" "$(date +%s)" > "$tmp" && mv -f "$tmp" "$dir/$CLAWD_SID.json"
    exit 0

    """

    static func writeHookScript() {
        try? hookScript.write(to: Paths.statusScript, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Paths.statusScript.path)
    }

    static func writeHooksJSON() {
        func entry(_ state: String, matcher: String? = nil) -> [[String: Any]] {
            var e: [String: Any] = ["hooks": [["type": "command",
                                                "command": "\(shellQuote(Paths.statusScript.path)) \(state)",
                                                "timeout": 5]]]
            if let matcher { e["matcher"] = matcher }
            return [e]
        }
        let json: [String: Any] = ["hooks": [
            "SessionStart": entry("working"),
            "UserPromptSubmit": entry("working"),
            "PreToolUse": entry("working", matcher: "*"),
            "PostToolUse": entry("working", matcher: "*"),
            "Notification": entry("needs"),
            "Stop": entry("done"),
            "SessionEnd": entry("ended"),
        ]]
        if let d = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) {
            try? d.write(to: Paths.hooksJSON, options: .atomic)
        }
    }

    /// Absolute path of the `claude` CLI, resolved once through a login shell.
    static var claudePath: String = {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lc", "command -v claude"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        if (try? p.run()) != nil {
            p.waitUntilExit()
            let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if s.hasPrefix("/") { return s }
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for c in ["/opt/homebrew/bin/claude", "\(home)/.local/bin/claude", "/usr/local/bin/claude", "\(home)/.claude/local/claude"]
        where FileManager.default.isExecutableFile(atPath: c) { return c }
        return "claude"
    }()

    /// Agents used to have hero-style names. Update the name lines in existing CLAUDE.md files,
    /// keeping everything else the person may have edited.
    private static let oldNames: [AgentID: String] = [.scholar: "Scholar", .sensei: "Sensei", .patch: "Patch", .webby: "Webby",
                                                     .bolt: "Bolt", .hex: "Hex", .nox: "Nox", .ember: "Ember"]

    private static func renameInPersona(_ url: URL, _ def: AgentDef) {
        guard let old = oldNames[def.id], let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let updated = text.replacingOccurrences(of: "# \(old) —", with: "# \(def.name) —")
            .replacingOccurrences(of: "You are \(old),", with: "You are \(def.name),")
        if updated != text { try? updated.write(to: url, atomically: true, encoding: .utf8) }
    }
}
