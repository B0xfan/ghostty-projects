#!/bin/sh
# After a Swift edit in macos/: syntax-check the file; for Projects logic, also run the self-check.
f=$(jq -r '.tool_input.file_path // empty')
case "$f" in */macos/*.swift) ;; *) exit 0 ;; esac
[ -f "$f" ] || exit 0
out=$(swiftc -parse "$f" 2>&1) || { printf 'Swift syntax error in %s:\n%s\n' "$f" "$out" >&2; exit 2; }
case "$f" in */Features/Projects/*|*/ProjectsCheck/*)
  m="${f%%/macos/*}/macos"  # the checkout that was edited, also in a worktree
  bin="${TMPDIR:-/tmp}/gp-check-$$"
  out=$(swiftc -o "$bin" "$m/Sources/Features/Projects/ProjectsLogic.swift" "$m/ProjectsCheck/main.swift" 2>&1 && "$bin" 2>&1); rc=$?
  rm -f "$bin"
  [ $rc -eq 0 ] || { printf 'Projects self-check failed:\n%s\n' "$out" | tail -30 >&2; exit 2; } ;;
esac
exit 0
