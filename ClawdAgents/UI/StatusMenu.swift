import AppKit
import Combine
import ServiceManagement
import SwiftUI

/// The little Clawd in the menu bar: show/hide, enable agents, jump to sessions, settings, quit.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let home: HomeWindowController
    private var cancellables: Set<AnyCancellable> = []
    private var settingsWindow: NSWindow?

    init(home: HomeWindowController) {
        self.home = home
        super.init()
        item.button?.image = MenuIcon.image(dot: false)
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "Clawd Agents"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        SessionManager.shared.$sessions
            .receive(on: RunLoop.main)
            .sink { [weak self] list in self?.updateIcon(list) }
            .store(in: &cancellables)
    }

    private func updateIcon(_ list: [Session]) {
        let active = list.filter { $0.state == .working || $0.state == .needs }.count
        item.button?.image = MenuIcon.image(dot: list.contains { $0.state.isLit })
        item.button?.title = active > 0 ? " \(active)" : ""
        item.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let store = SettingsStore.shared
        let mgr = SessionManager.shared

        let title = NSMenuItem(title: "Clawd Agents", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)

        let show = NSMenuItem(title: "Show Agents on Desktop", action: #selector(toggleVisible), keyEquivalent: "")
        show.state = store.data.visible ? .on : .off
        show.target = self
        menu.addItem(show)

        let front = NSMenuItem(title: "Bring Agents to Front", action: #selector(bringFront), keyEquivalent: "a")
        front.keyEquivalentModifierMask = [.command, .option]
        front.target = self
        front.isEnabled = store.data.visible
        menu.addItem(front)

        let explore = NSMenuItem(title: "Let Agents Explore", action: #selector(toggleExplore), keyEquivalent: "")
        explore.state = store.exploreEnabled ? .on : .off
        explore.target = self
        menu.addItem(explore)

        menu.addItem(.separator())
        let header = NSMenuItem(title: "Agents", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for id in store.data.order {
            let def = Roster.def(id)
            let sess = mgr.sessions(for: id)
            let it = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            let attr = NSMutableAttributedString(string: "\(store.name(id))", attributes: [.font: NSFont.menuFont(ofSize: 0)])
            attr.append(NSAttributedString(string: "  \(def.job)", attributes: [.foregroundColor: NSColor.secondaryLabelColor,
                                                                              .font: NSFont.menuFont(ofSize: 11)]))
            if !sess.isEmpty {
                for s in sess where s.state.isLit {
                    attr.append(NSAttributedString(string: " ●", attributes: [.foregroundColor: s.state.color]))
                }
            }
            it.attributedTitle = attr
            it.image = AgentArt.icon(def)
            it.state = store.isEnabled(id) ? .on : .off

            let sub = NSMenu()
            let en = NSMenuItem(title: "Show on Desktop", action: #selector(toggleAgent(_:)), keyEquivalent: "")
            en.representedObject = id.rawValue
            en.state = store.isEnabled(id) ? .on : .off
            en.target = self
            sub.addItem(en)
            let ask = NSMenuItem(title: "New Task…", action: #selector(newTask(_:)), keyEquivalent: "")
            ask.representedObject = id.rawValue
            ask.target = self
            ask.isEnabled = store.isEnabled(id) && store.data.visible
            sub.addItem(ask)
            let go = NSMenuItem(title: "Go Explore", action: #selector(goExplore(_:)), keyEquivalent: "")
            go.representedObject = id.rawValue
            go.target = self
            go.isEnabled = store.isEnabled(id) && store.data.visible && !home.roam.busy
            sub.addItem(go)
            if home.scene.agents[id]?.perch != nil {
                let back = NSMenuItem(title: "Come Home from the Dock", action: #selector(comeHome(_:)), keyEquivalent: "")
                back.representedObject = id.rawValue
                back.target = self
                sub.addItem(back)
            }
            let folder = NSMenuItem(title: "Open Folder", action: #selector(openFolder(_:)), keyEquivalent: "")
            folder.representedObject = id.rawValue
            folder.target = self
            sub.addItem(folder)
            let persona = NSMenuItem(title: "Edit Persona (CLAUDE.md)", action: #selector(editPersona(_:)), keyEquivalent: "")
            persona.representedObject = id.rawValue
            persona.target = self
            sub.addItem(persona)
            if !sess.isEmpty {
                sub.addItem(.separator())
                for s in sess {
                    let short = String(s.prompt.replacingOccurrences(of: "\n", with: " ").prefix(36))
                    let si = NSMenuItem(title: "\(s.state.label): \(short)", action: #selector(jump(_:)), keyEquivalent: "")
                    si.representedObject = s.id
                    si.target = self
                    si.isEnabled = s.windowId != nil
                    sub.addItem(si)
                }
            }
            it.submenu = sub
            menu.addItem(it)
        }

        menu.addItem(.separator())
        let everyone = NSMenuItem(title: "Bring Everyone Home", action: #selector(everyoneHome), keyEquivalent: "")
        everyone.target = self
        menu.addItem(everyone)
        let clear = NSMenuItem(title: "Clear Finished Sessions", action: #selector(clearDone), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = mgr.sessions.contains { $0.state == .done }
        menu.addItem(clear)
        let root = NSMenuItem(title: "Open Agents Folder", action: #selector(openRoot), keyEquivalent: "")
        root.target = self
        menu.addItem(root)
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        login.target = self
        menu.addItem(login)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Clawd Agents", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func id(_ sender: NSMenuItem) -> AgentID? { (sender.representedObject as? String).flatMap(AgentID.init(rawValue:)) }

    @objc private func toggleVisible() { SettingsStore.shared.data.visible.toggle() }
    @objc private func bringFront() { home.toggleRaised() }
    @objc private func toggleExplore() { SettingsStore.shared.exploreEnabled.toggle() }
    @objc private func goExplore(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.home.explore(id) }
    }
    @objc private func comeHome(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        home.scene.sendHome(id)
    }
    @objc private func toggleAgent(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        SettingsStore.shared.setEnabled(id, !SettingsStore.shared.isEnabled(id))
    }
    @objc private func newTask(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.home.openPopup(for: id) }
    }
    @objc private func openFolder(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        NSWorkspace.shared.open(Paths.agentFolder(id))
    }
    @objc private func editPersona(_ s: NSMenuItem) {
        guard let id = id(s) else { return }
        NSWorkspace.shared.open(Paths.persona(id))
    }
    @objc private func jump(_ s: NSMenuItem) {
        guard let sid = s.representedObject as? String, let sess = SessionManager.shared.sessions.first(where: { $0.id == sid }) else { return }
        SessionManager.shared.jump(sess)
    }
    @objc private func clearDone() { SessionManager.shared.clearFinished() }
    @objc private func everyoneHome() { home.scene.bringEveryoneHome() }
    @objc private func openRoot() { NSWorkspace.shared.open(Paths.agentsRoot) }
    @objc private func toggleLogin() { LoginItem.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Clawd Agents Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static func toggle() {
        do {
            if isOn { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            NSLog("ClawdAgents login item error: \(error)")
        }
    }
}
