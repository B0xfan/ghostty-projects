import AppKit
import SwiftUI

private let gpGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
private let gpOrange = Color(red: 1.0, green: 0.62, blue: 0.04)
private let gpBlue = Color(red: 0.04, green: 0.52, blue: 1.0)

private struct GPDot: View {
    let status: GPStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        // The background ring pulses from the clock, so a sidebar refresh can't cancel it the way it did a state animation.
        let pulsing = status == .background && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !pulsing)) { t in
            Circle()
                .fill(status == .working ? gpGreen : status == .needsYou ? gpOrange : status == .yourTurn ? gpBlue : status == .open ? Color.gray : Color.clear)
                .overlay(Circle().strokeBorder(status == .background ? gpGreen : Color.gray,
                                               lineWidth: status == .background ? 1.5 : status == .closed ? 1 : 0))
                .opacity(pulsing ? 0.675 + 0.325 * cos(t.date.timeIntervalSinceReferenceDate * .pi / 0.8) : 1)
                .frame(width: 8, height: 8)
        }
        .accessibilityHidden(true)
    }
}

private func statusWord(_ s: GPStatus) -> String {
    switch s {
    case .working: return "Working"
    case .background: return "Working in background"
    case .needsYou: return "Needs you"
    case .yourTurn: return "Your turn"
    case .open: return "Open"
    case .closed: return "Closed"
    }
}

private func shortDate(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day()) }

private struct GPSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
            Spacer()
            trailing.font(.system(size: 11)).buttonStyle(.link)
        }
        .padding(.top, 14)
    }
}

// MARK: Left: projects list

struct GPSidebar: View {
    @ObservedObject var ghostty: Ghostty.App
    @ObservedObject private var model = GPProjectsModel.shared
    @AppStorage("gpSidebarShown") private var shown = true
    @State private var dropTarget: String?
    let currentPath: String?

    var body: some View {
        if shown {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Projects").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button { shown = false } label: { Image(systemName: "sidebar.left") }
                        .buttonStyle(.borderless)
                        .help("Hide the Projects list")
                        .accessibilityLabel("Hide the Projects list")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(groups, id: \.self) { group in
                            Text(group).font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
                                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 3)
                            ForEach(model.projects.filter { $0.group == group }) { p in
                                GPProjectRow(project: p, status: model.status[p.path] ?? .closed,
                                             shortcut: model.shortcut[p.path], selected: p.path == currentPath,
                                             dropTarget: dropTarget == p.path) {
                                    model.open(p, ghostty: ghostty)
                                }
                                .draggable(p.path)
                                .dropDestination(for: String.self) { paths, _ in
                                    guard let dragged = paths.first else { return false }
                                    model.move(dragged, onto: p.path)
                                    return true
                                } isTargeted: { on in
                                    if on { dropTarget = p.path } else if dropTarget == p.path { dropTarget = nil }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                }

                Divider()
                HStack(spacing: 10) {
                    legend(.working); legend(.yourTurn); legend(.needsYou); legend(.closed)
                }
                .padding(.horizontal, 12).padding(.top, 6)
                Button("+ New project") { model.addProject() }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                    .padding(.horizontal, 12).padding(.vertical, 8)
            }
            .frame(width: 210)
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            VStack {
                Button { shown = true } label: { Image(systemName: "sidebar.left") }
                    .buttonStyle(.borderless)
                    .help("Show the Projects list")
                    .accessibilityLabel("Show the Projects list")
                    .padding(.top, 8)
                Spacer()
            }
            .frame(width: 28)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private var groups: [String] {
        let present = Set(model.projects.map(\.group))
        return GPLogic.groupOrder.filter(present.contains) + present.subtracting(GPLogic.groupOrder).sorted()
    }

    private func legend(_ s: GPStatus) -> some View {
        HStack(spacing: 4) { GPDot(status: s); Text(statusWord(s)) }
            .font(.system(size: 10)).foregroundColor(.secondary)
    }
}

private struct GPProjectRow: View {
    let project: GPProject
    let status: GPStatus
    let shortcut: String?
    let selected: Bool
    var dropTarget = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                GPDot(status: status)
                Text(project.name).lineLimit(1)
                Spacer()
                if let shortcut {
                    Text(shortcut).font(.system(size: 11)).foregroundColor(selected ? .white.opacity(0.8) : .secondary)
                }
            }
            .font(.system(size: 13))
            .foregroundColor(selected ? .white : .primary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 5).fill(selected ? Color.accentColor : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: dropTarget ? 1.5 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(project.path)\nDrag to reorder")
        .accessibilityLabel("\(project.name), \(statusWord(status))")
    }
}

// MARK: Right: project info

struct GPInfoPanel: View {
    @ObservedObject var ghostty: Ghostty.App
    @ObservedObject private var model = GPProjectsModel.shared
    @AppStorage("gpInfoShown") private var shown = true
    let pwd: String?

    var body: some View {
        if shown {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button { shown = false } label: { Image(systemName: "sidebar.right") }
                        .buttonStyle(.borderless)
                        .help("Hide project info")
                        .accessibilityLabel("Hide project info")
                }
                .padding(.horizontal, 12).padding(.top, 8)

                if let p = model.project(for: pwd) {
                    GPInfoContent(ghostty: ghostty, project: p, status: model.status[p.path] ?? .closed)
                        .id(p.path)  // a new project starts with an empty panel, never the old one's chats
                } else {
                    Text("This folder is not one of your projects.")
                        .font(.system(size: 12)).foregroundColor(.secondary)
                        .padding(12)
                    Spacer()
                }
            }
            .frame(width: 270)
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            VStack {
                Button { shown = true } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(.borderless)
                    .help("Show project info")
                    .accessibilityLabel("Show project info")
                    .padding(.top, 8)
                Spacer()
            }
            .frame(width: 28)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }
}

private struct GPInfoContent: View {
    @ObservedObject var ghostty: Ghostty.App
    let project: GPProject
    let status: GPStatus
    @State private var info = GPProjectInfo()
    @State private var allArtifacts = false
    @State private var allChats = false
    @AppStorage("GPSchedulesFolded") private var schedulesFolded = false  // one choice for every window
    @Environment(\.controlActiveState) private var active

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(project.name).font(.system(size: 15, weight: .semibold))
                Text("\(displayPath) · \(statusWord(status))")
                    .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)

                GPSectionHeader(title: "NOTES CLAUDE READS") {
                    if let file = info.notesFile {
                        Button("Open") { NSWorkspace.shared.open(URL(fileURLWithPath: file)) }
                    }
                }
                if info.notes.isEmpty {
                    emptyText("No notes yet.")
                }
                ForEach(Array(info.notes.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                }
                if info.notesCount > info.notes.count {
                    Text("+ \(info.notesCount - info.notes.count) more").font(.system(size: 11)).foregroundColor(.secondary)
                }

                GPSectionHeader(title: "ARTIFACTS") {
                    if info.artifacts.count > 3 {
                        Button(allArtifacts ? "Show fewer" : "See all") { allArtifacts.toggle() }
                    }
                }
                if info.artifacts.isEmpty { emptyText("None yet. Pages Claude publishes here show up here.") }
                ForEach(allArtifacts ? info.artifacts : Array(info.artifacts.prefix(3))) { a in
                    linkRow(a.name, shortDate(a.date), help: a.url) {
                        if let url = URL(string: a.url) { NSWorkspace.shared.open(url) }
                    }
                }

                GPSectionHeader(title: "SCHEDULES" + (schedulesFolded && !info.schedules.isEmpty ? " (\(info.schedules.count))" : "")) {
                    if !info.schedules.isEmpty {
                        Button(schedulesFolded ? "Show" : "Hide") { schedulesFolded.toggle() }
                            .help(schedulesFolded ? "Show the scheduled jobs" : "Roll up the scheduled jobs")
                    }
                    Button("+ Add") {
                        GPProjectsModel.shared.newTab(in: project.path,
                            input: "claude \"Set up a schedule that runs Claude in this project. Ask me what it should do and when.\"",
                            ghostty: ghostty)
                    }
                }
                if info.schedules.isEmpty { emptyText("None yet. A schedule runs Claude in this project at a set time.") }
                ForEach(schedulesFolded ? [] : info.schedules) { s in
                    HStack { Text(s.label).lineLimit(1); Spacer(); Text(s.when).foregroundColor(.secondary) }
                        .font(.system(size: 12))
                }

                GPSectionHeader(title: "PAST CHATS") {
                    if info.chats.count > 8 {
                        Button(allChats ? "Show fewer" : "See all") { allChats.toggle() }
                    }
                }
                if info.chats.isEmpty { emptyText("No chats yet.") }
                ForEach(allChats ? info.chats : Array(info.chats.prefix(8))) { c in
                    linkRow(c.name, shortDate(c.date), help: "Reopen this chat in a new tab") {
                        GPProjectsModel.shared.newTab(in: project.path, input: "claude --resume \(c.id)", ghostty: ghostty)
                    }
                }
                if allChats && info.chats.count > 8 {
                    // Only the last 40 are listed; Claude's own chooser reaches every older one.
                    linkRow("Older chats…", "", help: "Pick from every saved chat in a new tab") {
                        GPProjectsModel.shared.newTab(in: project.path, input: "claude --resume", ghostty: ghostty)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: active == .key) {
            // Load once, then every minute only in the window John is using (background tabs stay idle).
            guard active == .key || info == GPProjectInfo() else { return }
            while !Task.isCancelled {
                let path = project.path
                let loaded = await Task.detached(priority: .utility) { GPLogic.loadInfo(path: path) }.value
                if loaded != info { info = loaded }
                if active != .key { break }
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }

    private var displayPath: String {
        let home = GPLogic.expand("~")
        return project.path.hasPrefix(home) ? "~" + project.path.dropFirst(home.count) : project.path
    }

    private func emptyText(_ s: String) -> some View {
        Text(s).font(.system(size: 11)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func linkRow(_ name: String, _ date: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).lineLimit(1).foregroundColor(.accentColor)
                Spacer()
                Text(date).foregroundColor(.secondary)
            }
            .font(.system(size: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
