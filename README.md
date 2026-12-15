# Agent Panel

A floating macOS panel that shows every running Claude Code session at once, across Orca and Herdr: who needs you, who is working, who is done.

## How it works

1. `hooks/agent-status.py` runs on Claude Code hook events and writes one JSON file per session to `~/.claude/agent-status/` (state, `/rename` name, folder, last prompt, Orca terminal handle, Herdr workspace/tab/socket).
2. `AgentPanel.swift` is a small always-on-top window that reads those files every 2 seconds.
3. `swiftbar/agents.5s.py` is an optional SwiftBar menu bar view of the same files.

## Install (this Mac)

- Hook: `~/.claude/hooks/agent-status.py` is a symlink to `hooks/agent-status.py`; it is registered in `~/.claude/settings.json` for SessionStart, UserPromptSubmit, Stop, StopFailure, PermissionRequest, Elicitation, Notification, PreToolUse, PostToolUse, SessionEnd.
- App: `./build.sh` compiles `AgentPanel.swift` into `/Applications/Agent Panel.app` and restarts it.
- Login: `launchd/com.jinkim.agent-panel.plist` is copied to `~/Library/LaunchAgents/`.
- Menu bar (optional): `~/.config/swiftbar-plugins/agents.5s.py` is a symlink to `swiftbar/agents.5s.py`.

## Use

- Name agents `PROJECT/agent` with `/rename` (e.g. `JIN/BYM`) to group them.
- Click a row to jump to that agent (Orca tab, then Herdr workspace and tab).
- ⌘⌥A shows or hides the panel; ⌘⌥1…9 jumps to agent 1…9; ⌘⌥S opens switch mode (type any number, Enter; ↑↓; Esc).
- Drag rows or project headers to reorder; drag the top bar to move the panel.
- Right-click a row to hide it from the list or show it again.
- Bottom bar: status legend, background transparency, font size, `?` manual.

Debug log: `~/Library/Logs/AgentPanel.log` (hotkey registration, presses, jump commands).

## Research

See `docs/research.md` for similar tools and features worth borrowing.
