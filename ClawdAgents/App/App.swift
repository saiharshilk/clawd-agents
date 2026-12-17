import AppKit
import Carbon.HIToolbox

@main
enum ClawdAgentsMain {
    @MainActor static let delegate = AppDelegate()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var home: HomeWindowController!
    private var menu: StatusMenuController!
    private let hotkey = Hotkey()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one copy may run: the newest launch (e.g. Xcode's Run) replaces any older one,
        // otherwise each copy draws its own column and menu bar icon on top of the other.
        SingleInstance.replaceOlderCopies()
        Workspace.bootstrap()
        _ = Workspace.claudePath
        SessionManager.shared.start()
        home = HomeWindowController()
        home.show()
        menu = StatusMenuController(home: home)
        Hotkey.handler = { [weak self] in self?.home.toggleRaised() }
        hotkey.register()
        // Scriptable trigger for testing, e.g.:
        //   xcrun swift -e 'import Foundation; DistributedNotificationCenter.default().postNotificationName(.init("com.clawdagents.explore"), object: "hex", userInfo: nil, deliverImmediately: true)'
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.clawdagents.explore"),
                                                            object: nil, queue: .main) { [weak self] n in
            if let id = (n.object as? String).flatMap(AgentID.init(rawValue:)) { self?.home.explore(id) }
        }
    }
}

enum SingleInstance {
    /// Kills every other running ClawdAgents process, including copies started by Xcode's debugger,
    /// which don't appear in NSRunningApplication's list.
    static func replaceOlderCopies() {
        let me = ProcessInfo.processInfo.processIdentifier
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-f", "ClawdAgents.app/Contents/MacOS/ClawdAgents"]
        let out = Pipe()
        p.standardOutput = out
        guard (try? p.run()) != nil else { return }
        p.waitUntilExit()
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        for pid in text.split(separator: "\n").compactMap({ Int32($0) }) where pid != me {
            kill(pid, SIGKILL)
        }
    }
}

/// Global ⌥⌘A via Carbon (needs no Accessibility permission).
final class Hotkey {
    static var handler: (() -> Void)?
    private var ref: EventHotKeyRef?

    func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { Hotkey.handler?() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x434C_4157), id: 1) // 'CLAW'
        RegisterEventHotKey(UInt32(kVK_ANSI_A), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}
