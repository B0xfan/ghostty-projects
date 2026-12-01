import AppKit
import SwiftUI

/// Shared by every tab: each tab is its own window, so one model keeps all sidebars in step.
final class GPProjectsModel: ObservableObject {
    static let shared = GPProjectsModel()

    @Published private(set) var projects: [GPProject] = []
    @Published private(set) var status: [String: GPStatus] = [:]     // by project path
    @Published private(set) var shortcut: [String: String] = [:]     // "⌘2" for an open tab
    private var timer: Timer?

    private init() {
        projects = GPLogic.loadProjects()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func project(for pwd: String?) -> GPProject? { GPLogic.project(for: pwd, in: projects) }

    /// Reads every open tab: its folder and title give the dots; nothing is changed.
    func refresh() {
        var st: [String: GPStatus] = [:]
        var keys: [String: String] = [:]
        for c in TerminalController.all {
            guard let window = c.window else { continue }
            let title = window.title
            for surface in c.surfaceTree {
                guard let p = project(for: surface.pwd) else { continue }
                st[p.path] = max(st[p.path] ?? .closed, GPLogic.status(title: title, bell: surface.bell))
                if keys[p.path] == nil, let i = (window.tabbedWindows ?? [window]).firstIndex(of: window), i < 9 {
                    keys[p.path] = "⌘\(i + 1)"
                }
            }
        }
        if st != status { status = st }
        if keys != shortcut { shortcut = keys }
    }

    /// Jumps to the project's tab, or opens a new tab there with Claude starting.
    func open(_ p: GPProject, ghostty: Ghostty.App) {
        if let c = controller(for: p), let w = c.window {
            w.tabGroup?.selectedWindow = w
            w.makeKeyAndOrderFront(nil)
            return
        }
        newTab(in: p.path, input: "claude\n", ghostty: ghostty)
    }

    func newTab(in path: String, input: String, ghostty: Ghostty.App) {
        var config = Ghostty.SurfaceConfiguration()
        config.workingDirectory = path
        config.initialInput = input
        _ = TerminalController.newTab(ghostty, from: NSApp.keyWindow ?? TerminalController.preferredParent?.window, withBaseConfig: config)
    }

    private func controller(for p: GPProject) -> TerminalController? {
        TerminalController.all.first { c in c.surfaceTree.contains { project(for: $0.pwd) == p } }
    }

    /// "+ New project": pick a folder; one under Clients goes in CLIENTS.
    func addProject() {
        guard GPLogic.canSave() else {
            let alert = NSAlert()
            alert.messageText = "Your project list file has a mistake in it"
            alert.informativeText = "Fix ~/.config/ghostty-projects/projects.json first, so it is not overwritten."
            alert.runModal()
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Add Project"
        panel.directoryURL = URL(fileURLWithPath: GPLogic.expand("~/Projects"))
        guard panel.runModal() == .OK, let url = panel.url, !projects.contains(where: { $0.path == url.path }) else { return }
        let group = url.path.contains("/Clients/") ? "CLIENTS" : "MY APPS"
        projects.append(GPProject(name: url.lastPathComponent, path: url.path, group: group))
        GPLogic.saveProjects(projects)
        refresh()
    }
}
