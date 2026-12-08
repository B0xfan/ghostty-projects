#!/bin/sh
# Sign Workbench.app with John's Developer ID so macOS keeps its permissions
# (Screen Recording, Desktop, Documents) across rebuilds. The cloud build is
# unsigned, and an unsigned app looks like a brand new app to macOS every build.
# Usage: macos/sign-workbench.sh <download>/Workbench.app  (sign before copying to /Applications, never the running copy)
set -eu
APP="${1:?path to Workbench.app}"
ID="Developer ID Application: John Hesch (LJZ32VB25F)"
ENT="$(dirname "$0")/Ghostty.entitlements"
S="codesign --force --timestamp --options runtime --sign"
SP="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"

xattr -cr "$APP"  # codesign refuses Finder/quarantine leftovers
# Inside out: nested helpers first, the app last.
for x in "$SP/XPCServices/Downloader.xpc" "$SP/XPCServices/Installer.xpc" "$SP/Updater.app" "$SP/Autoupdate" \
         "$APP/Contents/Frameworks/Sparkle.framework" "$APP/Contents/PlugIns/DockTilePlugin.plugin"; do
  if [ -e "$x" ]; then $S "$ID" "$x"; fi  # `[ ] &&` would leave the loop failing when the last item is absent
done
$S "$ID" --entitlements "$ENT" "$APP"
codesign --verify --strict --deep "$APP"
codesign -d -r- "$APP" 2>&1 | grep -q LJZ32VB25F
echo "signed: $APP"
