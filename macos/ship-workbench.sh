#!/bin/sh
# Ship Workbench: push, cloud build, download, sign, back up the live copy, install.
# Usage: macos/ship-workbench.sh [run-id]   (a run id reuses that finished cloud build; also the rollback path)
set -eu
REPO=B0xfan/ghostty-projects
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
WORK="${TMPDIR:-/tmp}/ship-workbench-$$"; mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT
fail() { echo "ship failed: $*" >&2; exit 1; }

if [ $# -ge 1 ]; then
  RUN=$1
else
  [ "$(git branch --show-current)" = projects ] || fail "not on branch projects"
  [ -z "$(git status --porcelain)" ] || fail "uncommitted changes; commit first"
  SHA=$(git rev-parse HEAD)
  git push origin HEAD:projects
  PREV=$(gh run list -R "$REPO" --workflow build-projects.yml -L 1 --json databaseId -q '.[0].databaseId // 0')
  gh workflow run build-projects.yml -R "$REPO" --ref projects
  RUN=""
  for _ in $(seq 30); do  # the new run takes a few seconds to appear; a failed poll just retries
    sleep 4
    RUN=$(gh run list -R "$REPO" --workflow build-projects.yml --branch projects -L 5 --json databaseId,headSha,event \
      -q "[.[] | select(.headSha==\"$SHA\" and .event==\"workflow_dispatch\" and .databaseId > $PREV)][0].databaseId" || true)
    [ -n "$RUN" ] && break
  done
  [ -n "$RUN" ] || fail "cloud build did not start"
  echo "cloud build $RUN started"
  gh run watch "$RUN" -R "$REPO" --exit-status --interval 60 >/dev/null || fail "cloud build $RUN failed (gh run view $RUN -R $REPO --log-failed)"
fi

gh run download "$RUN" -R "$REPO" -D "$WORK/dl" || fail "could not download build $RUN"
ZIP=$(find "$WORK/dl" -name ghostty-projects.zip | head -1)
[ -n "$ZIP" ] || fail "build $RUN has no app zip"
ditto -x -k "$ZIP" "$WORK/app"
NEW="$WORK/app/Workbench.app"
"$ROOT/macos/sign-workbench.sh" "$NEW" >/dev/null || fail "signing failed; live copy untouched"

LIVE=/Applications/Workbench.app
BACKUP=""
if [ -e "$LIVE" ]; then
  BACKUP="$HOME/Backups/workbench-live-$(date +%Y-%m-%d-%H%M%S)"
  mkdir -p "$BACKUP"
  mv "$LIVE" "$BACKUP/"  # a running Workbench keeps working from the moved copy
fi
if ! ditto "$NEW" "$LIVE"; then
  rm -rf "$LIVE"
  [ -z "$BACKUP" ] || { mv "$BACKUP/Workbench.app" "$LIVE"; fail "install failed; live copy restored"; }
  fail "install failed; there was no earlier copy to restore"
fi
echo "installed and signed: $LIVE (build $RUN); backup: ${BACKUP:-none, first install}. Quit and reopen Workbench to use it."
