@AGENTS.md

# Workbench (John's copy of Ghostty)

Workbench is Ghostty renamed, plus John's own Projects sidebar. Work on branch `projects`; `upstream` is the original Ghostty, `origin` is John's fork (B0xfan/ghostty-projects). The AGENTS.md rule about never making issues or PRs applies.

## What is John's code
- `macos/Sources/Features/Projects/` (sidebar, past chats, status dots, drag to reorder). Pure logic lives in `ProjectsLogic.swift` and is tested by `macos/ProjectsCheck/main.swift`.
- `macos/sign-workbench.sh`, `macos/ship-workbench.sh`, `.github/workflows/build-projects.yml`.
- Everything else is upstream Ghostty: change it only when a Workbench feature needs it, and keep the change small.
- Commit subjects start with `Projects:` (sidebar work) or `Workbench:` (app-wide).

## Checks
- Logic self-check (5 seconds), runs automatically after edits to Projects files:
  `cd macos && swiftc -o /tmp/gp-check Sources/Features/Projects/ProjectsLogic.swift ProjectsCheck/main.swift && /tmp/gp-check`
- New sidebar logic goes in `ProjectsLogic.swift` with a case in `ProjectsCheck/main.swift`.
- swiftlint is not installed here; the full app only builds in the cloud.

## Build and install (use the shortcut)
- `/ship-workbench` runs `macos/ship-workbench.sh`: push, cloud build, download, sign, back up the live copy to `~/Backups/workbench-live-<time>`, install to /Applications, verify signature.
- Never copy a Workbench.app into /Applications any other way. To roll back, run `macos/ship-workbench.sh <earlier run id>`. A guard blocks hand copies, because an unsigned copy makes macOS forget Screen Recording, Desktop and Documents permissions.
- This chat runs inside Workbench, so Claude cannot restart it. After an install John quits and reopens it, then says "check it" for a screenshot.
- Full Disk Access for Workbench is what stops per-folder permission prompts (Documents, Desktop, Downloads).
