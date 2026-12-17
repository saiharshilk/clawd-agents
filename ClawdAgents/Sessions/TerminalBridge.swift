import AppKit

/// Talks to Terminal.app through `osascript`. All calls run off the main thread.
enum TerminalBridge {
    static let bundleID = "com.apple.Terminal"
    private static let queue = DispatchQueue(label: "clawd.terminal")

    static var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }
    static var isFrontmost: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID }

    @discardableResult
    private static func osascript(_ script: String, _ args: [String] = []) -> (out: String, ok: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script] + args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return ("", false) }
        p.waitUntilExit()
        let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if p.terminationStatus != 0 {
            let e = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            NSLog("ClawdAgents osascript error: \(e)")
        }
        return (s.trimmingCharacters(in: .whitespacesAndNewlines), p.terminationStatus == 0)
    }

    /// Opens a new Terminal window running `command`. Calls back on main with the window id.
    static func launch(command: String, title: String, completion: @escaping (Int?) -> Void) {
        let wasRunning = isRunning
        queue.async {
            let script = """
            on run argv
              set cmd to item 1 of argv
              set ttl to item 2 of argv
              set wasRunning to (item 3 of argv) is "1"
              tell application "Terminal"
                if wasRunning then
                  set t to do script cmd
                else
                  activate
                  delay 0.6
                  if (count of windows) > 0 then
                    set t to do script cmd in window 1
                  else
                    set t to do script cmd
                  end if
                end if
                try
                  set custom title of t to ttl
                  set title displays custom title of t to true
                end try
                activate
                delay 0.15
                return id of front window
              end tell
            end run
            """
            let r = osascript(script, [command, title, wasRunning ? "1" : "0"])
            let id = r.ok ? Int(r.out) : nil
            DispatchQueue.main.async { completion(id) }
        }
    }

    static func focus(windowId: Int) {
        queue.async {
            osascript("""
            on run argv
              set wid to (item 1 of argv) as integer
              tell application "Terminal"
                try
                  set miniaturized of window id wid to false
                end try
                set index of window id wid to 1
                activate
              end tell
            end run
            """, [String(windowId)])
        }
    }

    struct Snapshot { let running: Bool; let windowIds: Set<Int>?; let frontId: Int? }

    /// Which Terminal windows exist, and which is in front if Terminal is the active app.
    static func snapshot(completion: @escaping (Snapshot) -> Void) {
        let running = isRunning
        let front = isFrontmost
        guard running else { completion(Snapshot(running: false, windowIds: [], frontId: nil)); return }
        queue.async {
            let r = osascript("tell application \"Terminal\" to get id of every window")
            let ids = Set(r.out.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) })
            var frontId: Int?
            if front {
                frontId = Int(osascript("tell application \"Terminal\" to get id of front window").out)
            }
            let snap = Snapshot(running: true, windowIds: ids, frontId: frontId)
            DispatchQueue.main.async { completion(r.ok ? snap : Snapshot(running: true, windowIds: nil, frontId: nil)) }
        }
    }
}
