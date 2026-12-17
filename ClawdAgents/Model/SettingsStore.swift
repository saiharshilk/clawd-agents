import Foundation
import Combine

struct AppSettings: Codable, Equatable {
    var order: [AgentID] = AgentID.allCases
    var disabled: [AgentID] = []
    var names: [String: String] = [:]
    var visible = true
    var recentProjects: [String] = []
    var patchFolder: String?
    /// Agents occasionally go explore the front window / Dock. nil means on.
    var explore: Bool?
}

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var data: AppSettings {
        didSet { if data != oldValue { save() } }
    }

    private init() {
        if let d = try? Data(contentsOf: Paths.settingsFile),
           var s = try? JSONDecoder().decode(AppSettings.self, from: d) {
            // Keep order complete if new agents are added later.
            for id in AgentID.allCases where !s.order.contains(id) { s.order.append(id) }
            data = s
        } else {
            data = AppSettings()
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Paths.support, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(data) { try? d.write(to: Paths.settingsFile, options: .atomic) }
    }

    func name(_ id: AgentID) -> String {
        let n = data.names[id.rawValue]?.trimmingCharacters(in: .whitespaces) ?? ""
        return n.isEmpty ? Roster.def(id).name : n
    }

    var exploreEnabled: Bool {
        get { data.explore ?? true }
        set { data.explore = newValue }
    }

    func isEnabled(_ id: AgentID) -> Bool { !data.disabled.contains(id) }

    func setEnabled(_ id: AgentID, _ on: Bool) {
        data.disabled.removeAll { $0 == id }
        if !on { data.disabled.append(id) }
    }

    var shownAgents: [AgentID] { data.order.filter { isEnabled($0) } }

    func swap(_ a: AgentID, _ b: AgentID) {
        guard let i = data.order.firstIndex(of: a), let j = data.order.firstIndex(of: b) else { return }
        data.order.swapAt(i, j)
    }

    func move(_ id: AgentID, by delta: Int) {
        guard let i = data.order.firstIndex(of: id) else { return }
        let j = i + delta
        guard j >= 0, j < data.order.count else { return }
        data.order.swapAt(i, j)
    }

    func addRecentProject(_ path: String) {
        data.recentProjects.removeAll { $0 == path }
        data.recentProjects.insert(path, at: 0)
        if data.recentProjects.count > 6 { data.recentProjects.removeLast(data.recentProjects.count - 6) }
    }
}
