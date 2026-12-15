# Agent Panel

A floating macOS panel that shows every running Claude Code session at once, across Orca and Herdr: who needs you, who is working, who is done. Click a row or press a hotkey to jump straight to that agent.

## Status

| Icon | State | Set by hook event |
|---|---|---|
| 🔴 | Needs you (permission prompt or question) | PermissionRequest, Elicitation, Notification |
| ⏳ | Working | UserPromptSubmit; also when a tool runs after a permission prompt |
| ✅ | Done, not seen yet | Stop |
| ⚠️ | Error | StopFailure |
| ⚪️ | Idle (new session, or a done row you clicked) | SessionStart |

Sessions disappear on SessionEnd. Sessions killed without SessionEnd are hidden after 12 hours without updates.

## Features

- **Project groups:** name agents `PROJECT/agent` with `/rename` (e.g. `JIN/BYM`). The part before `/` is the project; names without `/` go under OTHER. Click a project header to fold it; a folded header still shows counts like `⏳1 ✅2`.
- **Jump:** click a row to bring Orca forward, switch to the session's Orca terminal tab, then focus its Herdr workspace and tab. Clicking a ✅ row also marks it seen.
- **Hotkeys (global):**
  - ⌘⌥A: show or hide the panel
  - ⌘⌥1…9: jump to agent 1…9 (numbers shown at the left of each row)
  - ⌘⌥S: switch mode. Type any number (10, 12…) and press Enter; ↑↓ to pick, Backspace to fix, Esc to cancel and return to the previous app
- **Reorder:** drag rows to reorder agents, drag project headers to reorder projects. Order is saved by name, so it survives `/clear`.
- **Hide / show:** right-click a row and choose "Hide from list". Hidden agents keep updating in a folded HIDDEN section at the bottom, without a number. Right-click there and choose "Show in list" to bring one back.
- **Window:** always on top, on every Space. Drag the gray bar at the top to move it; drag any edge to resize. Size and position are remembered.
- **Bottom bar:** status legend, ◐ background transparency slider (text stays sharp), A− / A+ font size, `?` manual.
- **Quit:** right-click the panel background and choose "Quit Agent Panel".

## How it works

1. `hooks/agent-status.py` runs on Claude Code hook events and writes one JSON file per session to `~/.claude/agent-status/<session_id>.json`: state, `/rename` name (read from the transcript), folder, first and last prompt, host (Orca, Herdr, Terminal), Orca terminal handle, and Herdr workspace, tab, pane and socket path.
2. `AgentPanel.swift` is a single-file AppKit + SwiftUI app. It reads those files every 2 seconds and draws the panel. Jumps run `orca terminal switch` and `herdr workspace focus` / `herdr tab focus`.
3. `swiftbar/agents.5s.py` is an optional SwiftBar menu bar view of the same files (counts in the menu bar, list in the dropdown).

**Several Herdr sessions:** you can run several Herdr sessions at once (default, peap, sdi, mk…), and they reuse ids like `w3`. The hook records each session's `HERDR_SOCKET_PATH`, and the panel passes it to `herdr` so the jump lands in the right one.

## Install (this Mac)

| Part | Where it lives |
|---|---|
| Hook | `~/.claude/hooks/agent-status.py` → symlink to `hooks/agent-status.py`, registered in `~/.claude/settings.json` for SessionStart, UserPromptSubmit, Stop, StopFailure, PermissionRequest, Elicitation, Notification, PreToolUse, PostToolUse, SessionEnd (backup: `~/.claude/settings.json.bak-agent-status`) |
| App | `./build.sh` compiles `AgentPanel.swift` into `/Applications/Agent Panel.app` (no Dock icon) and restarts it |
| Login item | `launchd/com.jinkim.agent-panel.plist` copied to `~/Library/LaunchAgents/` |
| Menu bar (optional) | `~/.config/swiftbar-plugins/agents.5s.py` → symlink to `swiftbar/agents.5s.py`; needs SwiftBar (`brew install --cask swiftbar`) |
| Settings | UserDefaults domain `com.jinkim.agent-panel` (order, project order, folded, hidden, font size, transparency, window frame) |

After editing `AgentPanel.swift`, run `./build.sh`. Hook changes apply on the next hook event; no restart needed.

## Notes and limits

- Sessions started before the hook was installed appear after their next message. A `/rename` shows up after the next message too.
- Herdr jumps go to the tab, not a specific pane inside a split tab (the Herdr CLI has no focus-by-pane-id command).
- Only Claude Code sessions are tracked; Codex and other agents are not.
- Orca may rewrite the hooks in `~/.claude/settings.json` when it updates. If the panel goes quiet, check that the `agent-status.py` entries are still there.
- Global hotkeys win over app shortcuts: while the panel runs, an app's own ⌘⌥A, ⌘⌥S or ⌘⌥1…9 won't fire.

## Debugging

- `~/Library/Logs/AgentPanel.log`: hotkey registration status, hotkey presses, every jump command and its exit code.
- `~/.claude/agent-status/*.json`: what the hook recorded for each session.
- Restart the app: `launchctl kickstart -k gui/$(id -u)/com.jinkim.agent-panel`.

## Research

See `docs/research.md` for similar tools (Claude Notifier, Claude Nanny, Dashbar, Claude Code agent view…) and features worth borrowing.
