import SwiftUI

struct SettingsView: View {
    @ObservedObject var store = SettingsStore.shared
    @State private var loginOn = LoginItem.isOn

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Agents").font(.headline)
            VStack(spacing: 6) {
                ForEach(Array(store.data.order.enumerated()), id: \.element) { index, id in
                    row(id, index: index)
                }
            }
            Divider()
            Toggle("Show agents on desktop", isOn: $store.data.visible)
            Toggle("Launch at login", isOn: $loginOn)
                .onChange(of: loginOn) { _, on in if on != LoginItem.isOn { LoginItem.toggle() } }
            VStack(alignment: .leading, spacing: 4) {
                Text("⌥⌘A brings the agents in front of your windows; click anywhere to send them back.")
                Text("Hover an agent to give it a task. Drag one for its power move.")
                Text("claude CLI: \(Workspace.claudePath)").textSelection(.enabled)
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 520)
    }

    private func nameBinding(_ id: AgentID) -> Binding<String> {
        Binding(get: { store.data.names[id.rawValue] ?? "" },
                set: { store.data.names[id.rawValue] = $0.isEmpty ? nil : $0 })
    }

    private func enabledBinding(_ id: AgentID) -> Binding<Bool> {
        Binding(get: { store.isEnabled(id) }, set: { store.setEnabled(id, $0) })
    }

    private func row(_ id: AgentID, index: Int) -> some View {
        let def = Roster.def(id)
        return HStack(spacing: 10) {
            Image(nsImage: AgentArt.icon(def)).interpolation(.none).resizable().frame(width: 24, height: 24)
            TextField(def.name, text: nameBinding(id)).frame(width: 120)
            Text(def.job).font(.caption).foregroundStyle(.secondary).frame(width: 170, alignment: .leading).lineLimit(1)
            Spacer()
            Button { store.move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).disabled(index == 0)
            Button { store.move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).disabled(index == store.data.order.count - 1)
            Button { NSWorkspace.shared.open(Paths.agentFolder(id)) } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless)
            Toggle("", isOn: enabledBinding(id)).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}
