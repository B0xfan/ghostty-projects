---
description: Build Workbench in the cloud, sign it, back up the live copy and install it
---
Ship Workbench to /Applications.

1. Make sure all finished changes are committed on branch `projects` (commit them if they are John's finished work).
2. Run `macos/ship-workbench.sh` in the background (the cloud build takes a while). Pass a run id only to reuse a finished build. You are told when it ends; don't poll.
3. If it fails, read the cloud log (`gh run view <id> -R B0xfan/ghostty-projects --log-failed`), fix the cause, commit and run again.
4. When it succeeds, tell John in one line: installed and signed, where the backup went (as the script printed it), quit and reopen Workbench, then say "check it" for a screenshot. This chat runs inside Workbench, so never quit or relaunch it yourself.
