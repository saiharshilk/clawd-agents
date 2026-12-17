import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class PopupModel: ObservableObject {
    @Published var agent: AgentID = .scholar
    @Published var prompt = ""
    @Published var attachments: [URL] = []
    @Published var folder: URL = Paths.agentFolder(.scholar)
}

/// The prompt bubble that slides out next to a hovered agent.
final class PopupController: NSObject, NSWindowDelegate {
    private var panel: PopupPanel?
    private var host: NSHostingController<PopupView>?
    private let model = PopupModel()
    private var anchorTop: CGFloat = 0
    private var pickingFiles = false
    private(set) var agent: AgentID?
    var onClose: (() -> Void)?

    var isOpen: Bool { panel?.isVisible == true }
    var frame: NSRect { panel?.frame ?? .zero }
    var windowNumber: Int? { panel?.windowNumber }

    var canAutoClose: Bool {
        model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.attachments.isEmpty && !pickingFiles
    }

    func show(agent id: AgentID, anchor: CGRect) {
        if agent != id {
            model.prompt = ""
            model.attachments = []
        }
        agent = id
        model.agent = id
        if id == .patch, let f = SettingsStore.shared.data.patchFolder {
            model.folder = URL(fileURLWithPath: f)
        } else {
            model.folder = Paths.agentFolder(id)
        }

        let p = panel ?? makePanel()
        anchorTop = anchor.maxY - 4
        let size = host?.view.fittingSize ?? NSSize(width: 330, height: 180)
        var origin = NSPoint(x: anchor.maxX + 8, y: anchorTop - size.height)
        if let screen = HomeWindowController.builtInScreen {
            let vf = screen.visibleFrame
            origin.y = max(origin.y, vf.minY + 8)
            // Near the right edge (e.g. resting on the Dock): open to the left instead.
            if origin.x + size.width > vf.maxX - 8 { origin.x = anchor.minX - 8 - size.width }
        }
        p.setFrame(NSRect(origin: origin, size: size), display: true)
        p.alphaValue = 0
        p.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            p.animator().alphaValue = 1
        }
    }

    func close() {
        guard let p = panel, p.isVisible else { agent = nil; return }
        agent = nil
        p.orderOut(nil)
        onClose?()
    }

    private func makePanel() -> PopupPanel {
        let p = PopupPanel(contentRect: NSRect(x: 0, y: 0, width: 330, height: 180),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.isReleasedWhenClosed = false
        p.delegate = self

        let view = PopupView(model: model,
                             onSubmit: { [weak self] in self?.submit() },
                             onClose: { [weak self] in self?.close() },
                             onPickFiles: { [weak self] in self?.pickFiles() },
                             onChooseFolder: { [weak self] in self?.chooseFolder() },
                             onUseFolder: { [weak self] url in self?.useFolder(url) })
        let h = NSHostingController(rootView: view)
        h.sizingOptions = [.preferredContentSize]
        p.contentViewController = h
        host = h
        panel = p
        return p
    }

    // Keep the top edge pinned next to the agent while the content grows.
    func windowDidResize(_ notification: Notification) {
        guard let p = panel, agent != nil else { return }
        let f = p.frame
        let minY = (HomeWindowController.builtInScreen?.visibleFrame.minY ?? 0) + 8
        let y = max(minY, anchorTop - f.height)
        if abs(f.minY - y) > 0.5 { p.setFrameOrigin(NSPoint(x: f.minX, y: y)) }
    }

    func windowDidResignKey(_ notification: Notification) {
        if !pickingFiles { close() }
    }

    private func submit() {
        guard let id = agent else { return }
        let text = model.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if id == .patch, model.folder != Paths.agentFolder(.patch) {
            SettingsStore.shared.addRecentProject(model.folder.path)
        }
        SessionManager.shared.launch(agent: id, prompt: text, attachments: model.attachments, folder: model.folder)
        model.prompt = ""
        model.attachments = []
        close()
    }

    private func runOpenPanel(dirsOnly: Bool, _ done: @escaping ([URL]) -> Void) {
        pickingFiles = true
        NSApp.activate(ignoringOtherApps: true)
        let op = NSOpenPanel()
        op.canChooseDirectories = true
        op.canChooseFiles = !dirsOnly
        op.allowsMultipleSelection = !dirsOnly
        op.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        op.begin { [weak self] resp in
            self?.pickingFiles = false
            if resp == .OK { done(op.urls) }
            self?.panel?.makeKeyAndOrderFront(nil)
        }
    }

    private func pickFiles() {
        runOpenPanel(dirsOnly: false) { [weak self] urls in
            guard let self else { return }
            for u in urls where !self.model.attachments.contains(u) { self.model.attachments.append(u) }
        }
    }

    private func chooseFolder() {
        runOpenPanel(dirsOnly: true) { [weak self] urls in
            if let u = urls.first { self?.useFolder(u) }
        }
    }

    private func useFolder(_ url: URL) {
        model.folder = url
        if agent == .patch {
            SettingsStore.shared.data.patchFolder = url == Paths.agentFolder(.patch) ? nil : url.path
        }
    }
}

// MARK: - View

struct PopupView: View {
    @ObservedObject var model: PopupModel
    @ObservedObject var sessions = SessionManager.shared
    @ObservedObject var settings = SettingsStore.shared
    let onSubmit: () -> Void
    let onClose: () -> Void
    let onPickFiles: () -> Void
    let onChooseFolder: () -> Void
    let onUseFolder: (URL) -> Void

    @FocusState private var focused: Bool
    @State private var dropHover = false

    private var def: AgentDef { Roster.def(model.agent) }
    private var accent: Color { Color(nsColor: def.accentColor) }
    private var mySessions: [Session] { sessions.sessions(for: model.agent) }
    private let mono = Font.system(size: 11, design: .monospaced)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            input
            if !model.attachments.isEmpty { attachmentChips }
            controls
            if !mySessions.isEmpty { sessionList }
        }
        .padding(12)
        .frame(width: 330)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(nsColor: NSColor(hex: 0x17171B)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(dropHover ? Color.white : accent.opacity(0.85), lineWidth: 2))
        )
        .onDrop(of: [.fileURL], isTargeted: $dropHover) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { if !model.attachments.contains(url) { model.attachments.append(url) } }
                }
            }
            return true
        }
        .onExitCommand(perform: onClose)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true } }
        .onChange(of: model.agent) { _, _ in focused = true }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: AgentArt.icon(def)).interpolation(.none).resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(settings.name(model.agent)).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(accent)
                Text(def.job).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
        }
    }

    private var input: some View {
        TextField("", text: $model.prompt, prompt: Text("Ask \(settings.name(model.agent))…").foregroundStyle(.white.opacity(0.35)),
                  axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .lineLimit(1...6)
            .focused($focused)
            .onSubmit(onSubmit)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.4)))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(accent.opacity(0.35), lineWidth: 1))
    }

    private var attachmentChips: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(model.attachments, id: \.self) { url in
                HStack(spacing: 6) {
                    Image(systemName: url.hasDirectoryPath ? "folder" : "doc").font(.system(size: 10))
                    Text(url.lastPathComponent).font(mono).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button { model.attachments.removeAll { $0 == url } } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                        .buttonStyle(.plain)
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 3).fill(accent.opacity(0.18)))
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button(action: onPickFiles) { Label("Attach", systemImage: "paperclip").font(mono) }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
            folderControl
            Spacer()
            Button(action: onSubmit) {
                Text("Send ⏎").font(.system(size: 11, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 3).fill(accent))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            .disabled(model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
        }
    }

    @ViewBuilder private var folderControl: some View {
        let label = model.folder.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
        if model.agent == .patch {
            Menu {
                Button("~/ClawdAgents/patch") { onUseFolder(Paths.agentFolder(.patch)) }
                ForEach(settings.data.recentProjects, id: \.self) { path in
                    Button(path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")) {
                        onUseFolder(URL(fileURLWithPath: path))
                    }
                }
                Divider()
                Button("Choose Folder…", action: onChooseFolder)
            } label: {
                Label(URL(fileURLWithPath: label).lastPathComponent, systemImage: "folder").font(mono)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .foregroundStyle(.white.opacity(0.7))
        } else {
            Label(label, systemImage: "folder").font(mono).foregroundStyle(.white.opacity(0.4)).lineLimit(1)
        }
    }

    private var sessionList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            HStack {
                Text("SESSIONS").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
                Spacer()
                if mySessions.contains(where: { $0.state == .done }) {
                    Button("Clear done") { sessions.clearFinished(for: model.agent) }
                        .buttonStyle(.plain).font(.system(size: 9, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                }
            }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(mySessions) { s in
                        HStack(spacing: 8) {
                            Rectangle().fill(Color(nsColor: s.state.color)).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.prompt.replacingOccurrences(of: "\n", with: " "))
                                    .font(mono).foregroundStyle(.white.opacity(0.85)).lineLimit(1).truncationMode(.tail)
                                if let r = s.reply {
                                    Text("↳ " + r).font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.5)).lineLimit(2).truncationMode(.tail)
                                }
                            }
                            Spacer(minLength: 4)
                            Text(elapsed(s.started, ctx.date)).font(mono).foregroundStyle(.white.opacity(0.4))
                            Button("Jump") { sessions.jump(s) }
                                .buttonStyle(.plain).font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(accent)
                                .disabled(s.windowId == nil)
                        }
                        .help(s.state.label)
                    }
                }
            }
        }
    }

    private func elapsed(_ start: Date, _ now: Date) -> String {
        let s = Int(now.timeIntervalSince(start))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        return "\(s / 3600)h"
    }
}
