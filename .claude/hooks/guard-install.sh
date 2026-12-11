#!/bin/sh
# Blocks a copy/move of a Workbench.app into /Applications run by hand; macos/ship-workbench.sh
# is the only install path, because it signs first (unsigned = macOS forgets its permissions).
# Checks each command segment's own first word, so commit messages and the ship script pass.
cmd=$(jq -r '.tool_input.command // empty')
seg='^[[:space:]]*(sudo[[:space:]]+)?(cp|ditto|mv|rsync|install)[[:space:]].*Workbench.*/Applications(/Workbench\.app)?/?(["'\''[:space:]]|$)'
if printf '%s\n' "$cmd" | tr ';&|' '\n\n\n' | grep -Eq "$seg"; then
  echo "Blocked: install Workbench only with macos/ship-workbench.sh (or /ship-workbench), which signs it first. To roll back, run it with an earlier cloud build's run id." >&2
  exit 2
fi
exit 0
