import Foundation

// Ghostty Projects: the parts that need no window (reading Claude's saved chats, notes,
// schedules and the project list). Foundation only, so `macos/ProjectsCheck` can test it
// in the cloud with plain swiftc.

struct GPProject: Identifiable, Equatable, Codable {
    var name: String
    var path: String
    var group: String
    var id: String { path }
}

/// Ordered weakest to strongest, so `max` picks what a project with several tabs shows.
enum GPStatus: Int, Comparable {
    case closed, open, yourTurn, background, working, needsYou
    static func < (a: GPStatus, b: GPStatus) -> Bool { a.rawValue < b.rawValue }
}

struct GPArtifact: Identifiable, Equatable {
    var name: String
    var url: String
    var date: Date
    var id: String { url }
}

struct GPChat: Identifiable, Equatable {
    var id: String          // session id, for `claude --resume`
    var name: String
    var date: Date
}

struct GPSchedule: Identifiable, Equatable {
    var id: String          // full launchd label, unique
    var label: String
    var when: String
}

struct GPProjectInfo: Equatable {
    var notes: [String] = []
    var notesCount = 0
    var notesFile: String?
    var artifacts: [GPArtifact] = []
    var schedules: [GPSchedule] = []
    var chats: [GPChat] = []
}

enum GPLogic {
    static let groupOrder = ["MY APPS", "CLIENTS", "NOTES"]

    static func expand(_ path: String) -> String { (path as NSString).expandingTildeInPath }

    /// Claude Code's folder name for a project's saved chats: every non-ASCII-alphanumeric becomes "-".
    static func slug(_ path: String) -> String {
        String(path.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
    }

    /// The project a folder belongs to: the longest project path that contains it.
    static func project(for pwd: String?, in projects: [GPProject]) -> GPProject? {
        guard let pwd, !pwd.isEmpty else { return nil }
        return projects
            .filter { pwd == $0.path || pwd.hasPrefix($0.path + "/") }
            .max { $0.path.count < $1.path.count }
    }

    /// Status from a tab's title. John's tab hook puts "✅ " on a tab when Claude finishes a reply
    /// (your turn); a bell means a real ask, like a permission prompt. Claude Code puts "✳ " when idle and a turning circle (◐◓◑◒) while it works.
    /// shortcut: the circle set was read live from Claude Code 2.1.333; recheck if Working dots stop showing.
    static func status(title: String, bell: Bool) -> GPStatus {
        if bell { return .needsYou }
        if title.hasPrefix("✅") { return .yourTurn }
        let chars = Array(title)
        if chars.count > 2, chars[1] == " ", let s = chars[0].unicodeScalars.first, (0x25D0...0x25D3).contains(s.value) {
            return .working
        }
        return .open
    }

    /// Folders of live Claude chats that finished replying but still run a background job
    /// (Claude Code writes `"status":"shell"` to ~/.claude/sessions/<pid>.json then).
    /// shortcut: "shell" was read live from Claude Code 2.1.334; recheck if background rings stop showing.
    static func backgroundFolders(sessionsDir: String = expand("~/.claude/sessions")) -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: sessionsDir)) ?? []
        return files.filter { $0.hasSuffix(".json") }.compactMap { name in
            guard let data = FileManager.default.contents(atPath: "\(sessionsDir)/\(name)"),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  obj["status"] as? String == "shell", let cwd = obj["cwd"] as? String,
                  let pid = obj["pid"] as? Int32, kill(pid, 0) == 0 else { return nil }   // a crashed chat leaves its file behind
            return cwd
        }
    }


    // MARK: Project list file

    static var configURL: URL {
        URL(fileURLWithPath: expand("~/.config/ghostty-projects/projects.json"))
    }

    static let defaultProjects: [GPProject] = [
        .init(name: "Dateline", path: "~/Projects/dateline", group: "MY APPS"),
        .init(name: "Audrey Mail", path: "~/Projects/mac-email-app", group: "MY APPS"),
        .init(name: "Top Shelf", path: "~/Projects/top-shelf", group: "MY APPS"),
        .init(name: "Usage Shelf", path: "~/Projects/Claude-Usage-Tracker", group: "MY APPS"),
        .init(name: "Charge Keeper", path: "~/Projects/charge-keeper", group: "MY APPS"),
        .init(name: "Reading Vault", path: "~/Projects/reading-vault", group: "MY APPS"),
        .init(name: "LifeWorld", path: "~/Projects/lifeworld-plugin", group: "MY APPS"),
        .init(name: "OpenSEO", path: "~/Projects/open-seo", group: "MY APPS"),
        .init(name: "Workbench", path: "~/Projects/ghostty-projects", group: "MY APPS"),
        .init(name: "Essential Drips", path: "~/Projects/Clients/Essential Drips", group: "CLIENTS"),
        .init(name: "Pipa Fria", path: "~/Projects/Clients/Pipa Fria", group: "CLIENTS"),
        .init(name: "FLEX", path: "~/Projects/Clients/Flex Language Institute", group: "CLIENTS"),
        .init(name: "Beach Shuttles", path: "~/Projects/Clients/Beach Shuttles", group: "CLIENTS"),
        .init(name: "Pura Life", path: "~/Projects/Clients/Pura Life Private Car Rental", group: "CLIENTS"),
        .init(name: "A4", path: "~/Projects/A4", group: "NOTES"),
    ]

    /// The saved list (paths may start with "~"), written with the defaults on first run.
    static func loadProjects(from url: URL = configURL) -> [GPProject] {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([GPProject].self, from: data) {
            return list.map { var p = $0; p.path = expand(p.path); return p }
        }
        if !FileManager.default.fileExists(atPath: url.path) { saveProjects(defaultProjects, to: url) }
        return defaultProjects.map { var p = $0; p.path = expand(p.path); return p }
    }

    /// Drag and drop: `dragged` takes `target`'s place and joins its group. Moving down a group lands
    /// after the target, moving up (or in from another group) lands before it.
    static func move(_ dragged: String, onto target: String, in list: [GPProject]) -> [GPProject] {
        guard dragged != target, let i = list.firstIndex(where: { $0.path == dragged }),
              let j = list.firstIndex(where: { $0.path == target }) else { return list }
        var out = list
        var p = out.remove(at: i)
        let after = i < j && p.group == list[j].group
        p.group = list[j].group
        let k = out.firstIndex(where: { $0.path == target })!
        out.insert(p, at: after ? k + 1 : k)
        return out
    }

    /// True when the file is missing or readable, so saving cannot wipe a file with a typo in it.
    static func canSave(to url: URL = configURL) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return !FileManager.default.fileExists(atPath: url.path) }
        return (try? JSONDecoder().decode([GPProject].self, from: data)) != nil
    }

    static func saveProjects(_ list: [GPProject], to url: URL = configURL) {
        let home = expand("~")
        let tilde = list.map { p -> GPProject in
            var p = p
            if p.path.hasPrefix(home + "/") { p.path = "~" + p.path.dropFirst(home.count) }
            return p
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(tilde) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Project info

    static func loadInfo(path: String, claudeDir: String = expand("~/.claude"),
                         launchAgents: String = expand("~/Library/LaunchAgents")) -> GPProjectInfo {
        var info = GPProjectInfo()
        let chatDir = "\(claudeDir)/projects/\(slug(path))"
        let notes = noteLines(memory: "\(chatDir)/memory/MEMORY.md", claudeMd: "\(path)/CLAUDE.md")
        info.notes = Array(notes.lines.prefix(2))
        info.notesCount = notes.lines.count
        info.notesFile = notes.file
        let files = chatFiles(in: chatDir)
        info.chats = Array(files.prefix(200).lazy.compactMap { chat(from: $0.url, date: $0.date) }.prefix(40))
        var seen = Set<String>()
        info.artifacts = files.prefix(30).flatMap { cachedArtifacts(in: $0.url, date: $0.date) }
            .sorted { $0.date > $1.date }
            .filter { seen.insert($0.url).inserted }
        info.schedules = schedules(for: path, in: launchAgents)
        return info
    }

    /// Lines Claude reads for the project: the memory index (one fact per line), else CLAUDE.md bullets.
    /// `file` is what "Open" shows: the file the lines came from, else the project's CLAUDE.md.
    static func noteLines(memory: String, claudeMd: String) -> (lines: [String], file: String?) {
        let fm = FileManager.default
        for src in [memory, claudeMd] {
            guard let text = try? String(contentsOfFile: src, encoding: .utf8) else { continue }
            let lines = text.components(separatedBy: .newlines).compactMap { noteText(String($0)) }
            if !lines.isEmpty { return (lines, src) }
        }
        return ([], fm.fileExists(atPath: claudeMd) ? claudeMd : (fm.fileExists(atPath: memory) ? memory : nil))
    }

    /// "- [Title](file.md) — hook" -> "hook" (or "Title"); "- plain rule" -> "plain rule".
    static func noteText(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("- ") else { return nil }
        var body = String(t.dropFirst(2))
        if body.hasPrefix("["), let close = body.range(of: "]("), let end = body.range(of: ")", range: close.upperBound..<body.endIndex) {
            let title = String(body[body.index(after: body.startIndex)..<close.lowerBound])
            let rest = body[end.upperBound...].trimmingCharacters(in: .whitespaces)
            let hook = rest.drop { "—-–: ".contains($0) }
            body = hook.isEmpty ? title : String(hook)
        }
        body = body.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        return body.isEmpty ? nil : body
    }

    static func chatFiles(in dir: String) -> [(url: URL, date: Date)] {
        let url = URL(fileURLWithPath: dir)
        let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return items.filter { $0.pathExtension == "jsonl" }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
    }

    /// A saved chat, named by its Claude Code title, else the first thing John typed in it.
    static func chat(from url: URL, date: Date) -> GPChat? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        // Runs started by a script or a skill (reviews, nightly jobs) are not chats to go back to.
        if data.prefix(64 * 1024).range(of: Data("\"entrypoint\":\"sdk-".utf8)) != nil { return nil }
        let id = url.deletingPathExtension().lastPathComponent
        if let title = chatTitle(in: data) { return GPChat(id: id, name: title, date: date) }
        for line in data.prefix(512 * 1024).split(separator: UInt8(ascii: "\n")) {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  obj["type"] as? String == "user", obj["isMeta"] as? Bool != true,
                  let msg = obj["message"] as? [String: Any],
                  let text = firstText(msg["content"]), let name = chatName(text) else { continue }
            return GPChat(id: id, name: name, date: date)
        }
        return nil
    }

    /// The title Claude Code shows on resume: the last /rename, else its latest summary title.
    static func chatTitle(in data: Data) -> String? {
        var custom: String?, ai: String?
        let marker = Data("-title\"".utf8)   // only title lines are parsed
        lines(data) { line in
            guard line.range(of: marker) != nil,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return }
            let t = (obj["customTitle"] ?? obj["aiTitle"]) as? String
            guard let t = t?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return }
            if obj["type"] as? String == "custom-title" { custom = t }
            if obj["type"] as? String == "ai-title" { ai = t }
        }
        return custom ?? ai
    }

    static func firstText(_ content: Any?) -> String? {
        if let s = content as? String { return s }
        if let arr = content as? [[String: Any]] {
            return arr.first { $0["type"] as? String == "text" }?["text"] as? String
        }
        return nil
    }

    /// Skips the system's own wrapped messages ("<command-name>", "Caveat:" ...).
    static func chatName(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.hasPrefix("<"), !t.hasPrefix("Caveat:"), !t.hasPrefix("[Request interrupted") else { return nil }
        let first = t.split(separator: "\n").first.map(String.init) ?? t
        return first.count > 60 ? String(first.prefix(57)) + "…" : first
    }

    /// Calls `body` with each line of `data`, without copying the file byte by byte.
    static func lines(_ data: Data, _ body: (Data) -> Void) {
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            var start = 0
            while start < raw.count {
                let end = memchr(base + start, 0x0A, raw.count - start).map { base.distance(to: UnsafeRawPointer($0)) } ?? raw.count
                if end > start {
                    body(Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base + start), count: end - start, deallocator: .none))
                }
                start = end + 1
            }
        }
    }

    /// A saved chat changes only while it is in use, so a file is read again only when it changed.
    private static var artifactCache: [String: (date: Date, items: [GPArtifact])] = [:]
    private static let cacheLock = NSLock()

    static func cachedArtifacts(in url: URL, date: Date) -> [GPArtifact] {
        cacheLock.lock()
        let hit = artifactCache[url.path]
        cacheLock.unlock()
        if let hit, hit.date == date { return hit.items }
        let items = artifacts(in: url)
        cacheLock.lock(); artifactCache[url.path] = (date, items); cacheLock.unlock()
        return items
    }

    static let artifactURL = try! NSRegularExpression(pattern: #"https://claude\.ai/(?:code/)?artifact/[A-Za-z0-9_-]+"#)

    /// Tools that make or change a page: the built-in Artifact tool, or the claude-artifacts server tools
    /// that replace it in some chats (John, 2026-12-25: pages made with those never showed up).
    static let artifactPublishTools: Set<String> = ["mcp__claude-artifacts__publish_files", "mcp__claude-artifacts__publish_version",
                                                    "mcp__claude-artifacts__edit_version", "mcp__claude-artifacts__create_from_type"]
    static let resultTitle = try! NSRegularExpression(pattern: #""title"\s*:\s*"((?:[^"\\]|\\.)*)""#)

    /// Pages published with the Artifact tool (or its replacements) in one saved chat.
    static func artifacts(in url: URL) -> [GPArtifact] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        var names: [String: String] = [:]   // tool_use id -> page name
        var found: [GPArtifact] = []
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let tool = Data("\"Artifact\"".utf8), mcp = Data("\"mcp__claude-artifacts__".utf8)
        var waiting: [Data] = []   // "<tool_use id>" of publishes not yet answered; only those result lines are parsed
        lines(data) { line in
            let isUse = line.range(of: tool) != nil || line.range(of: mcp) != nil
            guard isUse || waiting.contains(where: { line.range(of: $0) != nil }),
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let msg = obj["message"] as? [String: Any],
                  let content = msg["content"] as? [[String: Any]] else { return }
            for item in content {
                let toolName = item["name"] as? String ?? ""
                if item["type"] as? String == "tool_use", toolName == "Artifact" || artifactPublishTools.contains(toolName),
                   let id = item["id"] as? String, let input = item["input"] as? [String: Any],
                   (input["action"] as? String ?? "publish") == "publish", input["asset"] as? Bool != true {
                    names[id] = artifactName(input)
                    waiting.append(Data("\"\(id)\"".utf8))
                } else if item["type"] as? String == "tool_result", let id = item["tool_use_id"] as? String,
                          let name = names[id], let text = resultText(item["content"]),
                          let m = artifactURL.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                          let r = Range(m.range, in: text) {
                    let date = (obj["timestamp"] as? String).flatMap { iso.date(from: $0) } ?? .distantPast
                    // A republish often omits the title; the server's answer carries the page's current one.
                    let served = resultTitle.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
                        .flatMap { Range($0.range(at: 1), in: text) }
                        .flatMap { try? JSONSerialization.jsonObject(with: Data("\"\(text[$0])\"".utf8), options: .fragmentsAllowed) as? String }
                    found.append(GPArtifact(name: served.flatMap { $0.isEmpty ? nil : $0 } ?? name, url: String(text[r]), date: date))
                    names[id] = nil
                    let key = Data("\"\(id)\"".utf8)
                    waiting.removeAll { $0 == key }
                }
            }
        }
        return found
    }

    static func artifactName(_ input: [String: Any]) -> String {
        if let t = input["title"] as? String, !t.isEmpty { return t }
        if let f = input["file_path"] as? String {
            // "Main.dc.html", "canvas.json" say nothing: use the nearest folder with a real name.
            let generic: Set<String> = ["index", "main", "canvas", "data", "page", "project", "site", "scratchpad", "content"]
            let parts = f.split(separator: "/").map { String($0.split(separator: ".").first ?? "") }
            let name = parts.reversed().first { !$0.isEmpty && !generic.contains($0.lowercased()) } ?? "Page"
            return name.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        }
        return "Page"
    }

    static func resultText(_ content: Any?) -> String? {
        if let s = content as? String { return s }
        if let arr = content as? [[String: Any]] {
            return arr.compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
        return nil
    }

    // MARK: Schedules (launchd jobs that run in the project folder)

    static func schedules(for path: String, in dir: String) -> [GPSchedule] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        return files.filter { $0.hasSuffix(".plist") }.sorted().compactMap { file in
            guard let plist = NSDictionary(contentsOfFile: "\(dir)/\(file)") as? [String: Any] else { return nil }
            return schedule(plist, for: path)
        }
    }

    static func schedule(_ plist: [String: Any], for path: String) -> GPSchedule? {
        let wd = plist["WorkingDirectory"] as? String
        let args = (plist["ProgramArguments"] as? [String] ?? []) + [plist["Program"] as? String ?? ""]
        let inFolder = wd.map { $0 == path || $0.hasPrefix(path + "/") } ?? false
        guard inFolder || args.contains(where: { $0.contains(path + "/") || $0 == path }) else { return nil }
        let label = (plist["Label"] as? String ?? "Job").split(separator: ".").last.map(String.init) ?? "Job"
        var when = "On demand"
        if let i = plist["StartInterval"] as? Int, i > 0 {
            when = i % 3600 == 0 ? "Every \(i / 3600) h" : i % 60 == 0 ? "Every \(i / 60) min" : "Every \(i) s"
        }
        let cal = (plist["StartCalendarInterval"] as? [[String: Any]]) ?? (plist["StartCalendarInterval"] as? [String: Any]).map { [$0] }
        if let first = cal?.first {
            // launchd: a missing key means "every value" of it.
            let h = first["Hour"] as? Int, m = first["Minute"] as? Int
            let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
            let day = (first["Weekday"] as? Int).map { days[$0 % 8] + " " } ?? "Daily "
            switch (h, m) {
            case let (h?, m?): when = day + String(format: "%02d:%02d", h, m)
            case let (nil, m?): when = (day == "Daily " ? "Hourly" : day + "hourly") + " at :" + String(format: "%02d", m)
            case let (h?, nil): when = day + String(format: "every min %02d:00–%02d:59", h, h)
            case (nil, nil): when = day == "Daily " ? "Every minute" : day + "every minute"
            }
            if (cal?.count ?? 0) > 1 { when += " +\(cal!.count - 1)" }
        }
        if plist["RunAtLoad"] as? Bool == true, when == "On demand" { when = "At login" }
        return GPSchedule(id: plist["Label"] as? String ?? label, label: label.replacingOccurrences(of: "-", with: " "), when: when)
    }
}
