import Foundation

// Cloud self-check for ProjectsLogic.swift: swiftc ../Sources/Features/Projects/ProjectsLogic.swift main.swift
// Uses only a throwaway temp folder; never John's real ~/.claude.
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL: \(what)") } else { print("ok: \(what)") } }

check(GPLogic.slug("/Users/j/Projects/Clients/Essential Drips") == "-Users-j-Projects-Clients-Essential-Drips", "slug")
let ps = [GPProject(name: "Projects", path: "/p", group: "X"), GPProject(name: "A4", path: "/p/A4", group: "NOTES")]
check(GPLogic.project(for: "/p/A4/03 WiP", in: ps)?.name == "A4", "longest folder wins")
check(GPLogic.project(for: "/p/A4x", in: ps)?.name == "Projects", "no partial folder-name match")
check(GPLogic.project(for: nil, in: ps) == nil, "no folder")
check(GPLogic.status(title: "✅ Dateline", bell: false) == .yourTurn, "done mark = your turn")
check(GPLogic.status(title: "✨ Dateline", bell: false) == .open, "ready mark = open")
check(GPLogic.status(title: "✳ Fix widget", bell: false) == .open, "idle = open")
check(GPLogic.status(title: "◐ Fix widget", bell: false) == .working, "spinner = working")
check(GPLogic.status(title: "◑ Claude Code", bell: false) == .working, "live spinner frame = working")
check(GPLogic.status(title: "📁 Projects", bell: false) == .open && GPLogic.status(title: "λ zsh", bell: false) == .open, "other symbols = open")
check(GPLogic.status(title: "zsh", bell: true) == .needsYou, "bell = needs you")
check(GPLogic.status(title: "~/Projects", bell: false) == .open, "plain title = open")
check(max(GPStatus.open, .working) == .working && max(GPStatus.needsYou, .working) == .needsYou && max(GPStatus.yourTurn, .background) == .background && max(GPStatus.needsYou, .background) == .needsYou, "merge")
check(GPLogic.noteText("- [Dateline rules](x.md) — iPhone releases go to the App Store") == "iPhone releases go to the App Store", "memory hook")
check(GPLogic.noteText("- [Only title](x.md)") == "Only title", "memory title")
check(GPLogic.noteText("- **Bold** rule") == "Bold rule", "plain bullet")
check(GPLogic.noteText("# Heading") == nil, "heading skipped")
check(GPLogic.chatName("<command-name>/clear</command-name>") == nil, "system message skipped")
check(GPLogic.chatName("Fix the widget\nmore") == "Fix the widget", "first line")
let titled = Data("""
{"type":"user","message":{"content":"long first message"}}
{"type":"ai-title","aiTitle":"Old title"}
{"type":"ai-title","aiTitle":"Menu name fix"}
""".utf8)
check(GPLogic.chatTitle(in: titled) == "Menu name fix", "latest summary title wins")
check(GPLogic.chatTitle(in: titled + Data("\n{\"type\":\"custom-title\",\"customTitle\":\"Mine\"}".utf8)) == "Mine", "renamed title wins")
check(GPLogic.chatTitle(in: Data("{\"type\":\"user\"}".utf8)) == nil, "no title falls back")
check(GPLogic.chatTitle(in: titled + Data("\n{\"type\":\"custom-title\",\"customTitle\":\" \"}".utf8)) == "Menu name fix", "blank rename ignored")

let s = GPLogic.schedule(["Label": "com.john.morning-check", "WorkingDirectory": "/p/A4",
                          "StartCalendarInterval": ["Hour": 5, "Minute": 0]], for: "/p/A4")
check(s == GPSchedule(id: "com.john.morning-check", label: "morning check", when: "Daily 05:00"), "daily schedule")
check(GPLogic.schedule(["Label": "x", "WorkingDirectory": "/p/A4x"], for: "/p/A4") == nil, "other folder's job skipped")
check(GPLogic.schedule(["Label": "a.b", "ProgramArguments": ["/bin/sh", "/p/A4/run.sh"], "StartInterval": 1800], for: "/p/A4")?.when == "Every 30 min", "interval schedule")

func when(_ p: [String: Any]) -> String? { GPLogic.schedule(p.merging(["Label": "a.b", "WorkingDirectory": "/p/A4"]) { a, _ in a }, for: "/p/A4")?.when }
check(when(["StartCalendarInterval": ["Hour": 5]]) == "Daily every min 05:00–05:59", "missing minute = every minute")
check(when(["StartCalendarInterval": [String: Any]()]) == "Every minute", "empty calendar = every minute")
check(when(["StartCalendarInterval": ["Minute": 15]]) == "Hourly at :15", "hourly")
check(when(["StartInterval": 90]) == "Every 90 s" && when(["StartInterval": 0]) == "On demand", "odd intervals")

// Saved chat with one published page, in a throwaway folder.
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("gp-check-\(UUID().uuidString)")
let chatDir = tmp.appendingPathComponent("projects/-p-A4")
try! FileManager.default.createDirectory(at: chatDir, withIntermediateDirectories: true)
let lines = [
    #"{"type":"user","message":{"role":"user","content":"<local-command-caveat>x</local-command-caveat>"}}"#,
    #"{"type":"user","message":{"role":"user","content":"Make the week ahead widget"}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Artifact","input":{"file_path":"/s/week-ahead-mockup.html"}}]}}"#,
    #"{"type":"user","timestamp":"2026-11-28T10:00:00.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":[{"type":"text","text":"Published https://claude.ai/code/artifact/abc-123 ok"}]}]}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t2","name":"Artifact","input":{"action":"read","url":"https://claude.ai/artifact/zzz"}}]}}"#,
    #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t2","content":"https://claude.ai/artifact/zzz"}]}}"#,
]
try! lines.joined(separator: "\n").write(to: chatDir.appendingPathComponent("sess-1.jsonl"), atomically: true, encoding: .utf8)
let info = GPLogic.loadInfo(path: "/p/A4", claudeDir: tmp.path, launchAgents: tmp.appendingPathComponent("none").path)
check(info.chats.map(\.name) == ["Make the week ahead widget"] && info.chats.first?.id == "sess-1", "chat name and id")
check(info.artifacts.map(\.url) == ["https://claude.ai/code/artifact/abc-123"], "published page found, read skipped")
check(info.artifacts.first?.name == "week ahead mockup", "page name from file")
// The claude-artifacts server tools that replace Artifact in some chats; a republish has no title of its own.
let mcpLines = [
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"m1","name":"mcp__claude-artifacts__publish_files","input":{"title":"Manual pictures","files":[{"as":"index.html"}]}}]}}"#,
    #"{"type":"user","timestamp":"2026-12-25T13:27:20.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"m1","content":[{"type":"text","text":"{\"slug\":\"a5\",\"title\":\"Manual pictures\",\"url\":\"https://claude.ai/artifact/MRv1\"}"}]}]}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"m2","name":"mcp__claude-artifacts__publish_files","input":{"slug":"a5","files":[{"as":"a.png"}]}}]}}"#,
    #"{"type":"user","timestamp":"2026-12-25T13:34:54.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"m2","content":[{"type":"text","text":"{\"title\":\"Manual \\\"pictures\\\"\",\"url\":\"https://claude.ai/artifact/MRv1\"}When you tell the user..."}]}]}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"m3","name":"mcp__claude-artifacts__read_artifact","input":{"slug":"zz"}}]}}"#,
    #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"m3","content":"https://claude.ai/artifact/zz"}]}}"#,
]
let mcpDir = tmp.appendingPathComponent("projects/-p-B")
try! FileManager.default.createDirectory(at: mcpDir, withIntermediateDirectories: true)
try! mcpLines.joined(separator: "\n").write(to: mcpDir.appendingPathComponent("sess-2.jsonl"), atomically: true, encoding: .utf8)
let mcpInfo = GPLogic.loadInfo(path: "/p/B", claudeDir: tmp.path, launchAgents: tmp.appendingPathComponent("none").path)
check(mcpInfo.artifacts.map(\.url) == ["https://claude.ai/artifact/MRv1"], "claude-artifacts publish found once, read skipped")
check(mcpInfo.artifacts.first?.name == "Manual \"pictures\"", "republish keeps the page title from the server's answer, quotes decoded")
let mem = tmp.appendingPathComponent("MEMORY.md"), cmd = tmp.appendingPathComponent("CLAUDE.md")
try! "- [Rule](r.md) — from memory".write(to: mem, atomically: true, encoding: .utf8)
try! "- from claude md".write(to: cmd, atomically: true, encoding: .utf8)
check(GPLogic.noteLines(memory: mem.path, claudeMd: cmd.path).file == mem.path, "Open shows the file the lines came from")
check(GPLogic.artifactName(["file_path": "/s/xreport/project/canvas.json"]) == "xreport", "generic file name -> folder name")
check(GPLogic.artifactName(["file_path": "/s/a/Main.dc.html"]) == "a", "double extension skipped")
let sess = tmp.appendingPathComponent("sessions")
try? FileManager.default.createDirectory(at: sess, withIntermediateDirectories: true)
func session(_ name: String, pid: Int32, status: String, cwd: String) {
    try? #"{"pid":\#(pid),"status":"\#(status)","cwd":"\#(cwd)"}"#.write(to: sess.appendingPathComponent(name), atomically: true, encoding: .utf8)
}
session("1.json", pid: getpid(), status: "shell", cwd: "/p/A4")
session("2.json", pid: getpid(), status: "idle", cwd: "/p/B")
session("3.json", pid: 999_999, status: "shell", cwd: "/p/C")   // no such process
check(GPLogic.backgroundFolders(sessionsDir: sess.path) == ["/p/A4"], "only live chats with a background job")
check(GPStatus.background < .working && GPStatus.open < .background, "background ranks between open and working")
let order = [GPProject(name: "A", path: "/a", group: "MY APPS"), GPProject(name: "B", path: "/b", group: "MY APPS"),
             GPProject(name: "C", path: "/c", group: "MY APPS"), GPProject(name: "X", path: "/x", group: "CLIENTS")]
check(GPLogic.move("/a", onto: "/c", in: order).map(\.name) == ["B", "C", "A", "X"], "drag down lands after target")
check(GPLogic.move("/c", onto: "/a", in: order).map(\.name) == ["C", "A", "B", "X"], "drag up lands before target")
let cross = GPLogic.move("/x", onto: "/b", in: order)
check(cross.map(\.name) == ["A", "X", "B", "C"] && cross[1].group == "MY APPS", "drag into another group joins it")
check(GPLogic.move("/a", onto: "/a", in: order) == order && GPLogic.move("/zz", onto: "/a", in: order) == order, "self or unknown drop is a no-op")
try? FileManager.default.removeItem(at: tmp)

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
