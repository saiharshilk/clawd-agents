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
        Workspace.bootstrap()
        _ = Workspace.claudePath
        SessionManager.shared.start()
        home = HomeWindowController()
        home.show()
        menu = StatusMenuController(home: home)
        Hotkey.handler = { [weak self] in self?.home.toggleRaised() }
        hotkey.register()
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
