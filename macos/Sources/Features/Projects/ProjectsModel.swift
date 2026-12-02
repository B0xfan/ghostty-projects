import AppKit
import SwiftUI

/// Shared by every tab: each tab is its own window, so one model keeps all sidebars in step.
final class GPProjectsModel: ObservableObject {
    static let shared = GPProjectsModel()

    @Published private(set) var projects: [GPProject] = []
    @Published private(set) var status: [String: GPStatus] = [:]     // by project path
    @Published private(set) var shortcut: [String: String] = [:]     // "⌘2" for an open tab
    private var timer: Timer?
    /// Folder each tab was opened in by the sidebar, until its shell reports one (or forever without OSC 7).
    private var opened: [ObjectIdentifier: String] = [:]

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
        let all = TerminalController.all
        let live = Set(all.map(ObjectIdentifier.init))
        opened = opened.filter { live.contains($0.key) }
        for c in all {
            guard let window = c.window else { continue }
            // John's tab hook marks the whole tab (its name override); Claude's own title is per split.
            let marked = c.titleOverride?.hasPrefix("✅") == true
            for surface in c.surfaceTree {
                guard let p = project(for: pwd(surface, in: c)) else { continue }
                st[p.path] = max(st[p.path] ?? .closed, GPLogic.status(title: marked ? "✅" : surface.title, bell: surface.bell))
                // ⌘1–⌘8 go to that tab; Ghostty's ⌘9 is the last tab, so it gets no label.
                if keys[p.path] == nil, let i = (window.tabbedWindows ?? [window]).firstIndex(of: window), i < 8 {
                    keys[p.path] = "⌘\(i + 1)"
                }
            }
        }
        for folder in GPLogic.backgroundFolders() {
            guard let p = project(for: folder) else { continue }
            st[p.path] = max(st[p.path] ?? .closed, .background)   // beats the ✅ "Your turn" mark a finished reply leaves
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
        newTab(in: p.path, input: "claude", ghostty: ghostty)
    }

    /// Opens a tab in the project named after it, running `command`; a clean quit (/exit) closes the tab, an error leaves it open to read.
    func newTab(in path: String, input command: String, ghostty: Ghostty.App) {
        var config = Ghostty.SurfaceConfiguration()
        config.workingDirectory = path
        config.initialInput = command + " && exit\n"
        if let c = TerminalController.newTab(ghostty, from: NSApp.keyWindow ?? TerminalController.preferredParent?.window, withBaseConfig: config) {
            opened[ObjectIdentifier(c)] = path
            c.titleOverride = project(for: path)?.name
        }
        refresh()
    }

    private func pwd(_ s: Ghostty.SurfaceView, in c: TerminalController) -> String? {
        s.pwd ?? opened[ObjectIdentifier(c)]
    }

    private func controller(for p: GPProject) -> TerminalController? {
        TerminalController.all.first { c in c.surfaceTree.contains { project(for: pwd($0, in: c)) == p } }
    }

    /// "+ New project": pick a folder; one under Clients goes in CLIENTS.
    func addProject() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Add Project"
        panel.directoryURL = URL(fileURLWithPath: GPLogic.expand("~/Projects"))
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Checked after the picker closes, so a file broken while it was open is never overwritten.
        guard reloadForSave() else { return }
        guard !projects.contains(where: { $0.path == url.path }) else { refresh(); return }
        let group = url.path.contains("/Clients/") ? "CLIENTS" : "MY APPS"
        projects.append(GPProject(name: url.lastPathComponent, path: url.path, group: group))
        GPLogic.saveProjects(projects)
        refresh()
    }

    /// Drag and drop in the sidebar; the new order is saved to the project list file.
    func move(_ dragged: String, onto target: String) {
        guard reloadForSave() else { return }
        let moved = GPLogic.move(dragged, onto: target, in: projects)
        guard moved != projects else { return }
        projects = moved
        GPLogic.saveProjects(projects)
    }

    /// Picks up hand edits to the file before writing it back; refuses (with a message) when the file has a mistake.
    private func reloadForSave() -> Bool {
        guard GPLogic.canSave() else {
            let alert = NSAlert()
            alert.messageText = "Your project list file has a mistake in it"
            alert.informativeText = "Fix ~/.config/ghostty-projects/projects.json first, so it is not overwritten."
            alert.runModal()
            return false
        }
        projects = GPLogic.loadProjects()
        return true
    }
}
