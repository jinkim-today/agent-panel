# Research: existing tools like Agent Panel

Date: 2026-12-15. Found by a research agent with web search. Links and feature claims were not opened or checked by hand.

Question: is there an existing app or service that shows the live status of many Claude Code (or other AI coding agent) sessions in one place on macOS, across Orca and Herdr?

## Verdict

No existing tool replaces Agent Panel. The closest are Claude Notifier, Claude Nanny and Dashbar. None of them combines `/rename` names, project grouping, drag reorder, number hotkeys and jumping to the right Orca tab and Herdr tab. Orca and Herdr each show only their own agents.

## Closest matches

| Tool | Form | Status from | Works with Orca/Herdr sessions? |
|---|---|---|---|
| [Claude Notifier](https://github.com/Firozmemon/claude-notifier) | Always-on-top floating panel + menu bar badge, free, MIT | Hooks write one JSON per session (same design as ours) | Yes, any terminal. Click brings the app forward; exact window only in JetBrains. Claude only. |
| [Claude Sessions](https://github.com/Alforov/claude-sessions-app) | Menu bar list, free, MIT | Hooks, transcript fallback; last prompt and run time | Yes. Exact tab in Terminal, iTerm2, tmux; otherwise app only. Can stop sessions. Claude only. |
| [Claude Nanny](https://github.com/app-brew/claude-nanny) | Translucent click-through floating HUD + menu bar, free, MIT | Hooks + claude process ID; rows vanish when the terminal closes; error state | Yes, any terminal. Opacity, width, text size settings. Jump not documented. |
| [Claude Watch (claude-pet)](https://github.com/sueun-dev/claude-pet) | Menu bar Liquid Glass panel, free, MIT, macOS 26 | Hooks, folder watched with kqueue | Yes. Allow/Deny permission prompts from the panel, optional Telegram approval. Opens the session's terminal or IDE. |
| [Dashbar](https://github.com/stevenmckinnon/dashbar) | Menu bar + large window (⌃⌥D), free, MIT | Local logs and transcripts, optional hooks. Claude and Codex fully; Gemini, OpenCode, Copilot partly | Yes. Jumps to tab in Terminal, iTerm2, Ghostty; can reopen Orca sessions. Usage limits and cost. |
| [VibeBar](https://github.com/yelog/VibeBar) | Menu bar or notch, free, MIT | Plugins, output-reading wrapper, process scan; 6 agents | Partly; Codex, Aider, Gemini need its wrapper. No jump documented. |
| [Claude Code agent view](https://code.claude.com/docs/en/agent-view) (`claude agents`) | Terminal screen, built into Claude Code | Built in | No. Sessions in other terminals appear only after `/bg`. Has states, grouping, pin, rename, reorder, peek and reply, `--json`. |
| [agent-deck](https://github.com/asheshgoplani/agent-deck) (also claude-squad, unverified) | tmux terminal app | Reads the tmux pane | Only sessions it launches. |

Found but not read: claude-status (gmr), clawd-bar, ClaudeMenuBar, claudectl, ccmonitor, cltop, Stargx web dashboard. Conductor, Crystal and Vibe Kanban are launchers that only track agents they start (from memory, not re-checked).

- [Orca](https://github.com/stablyai/orca): "Needs you" group, jump shortcut across repos, phone alerts, only for agents inside Orca.
- [Herdr](https://github.com/ogulcancelik/herdr): sidebar marks each pane working, blocked or idle; one agent list across local and SSH machines; socket API. Only its own panes.

## Only in Agent Panel

- `/rename` names, grouped by project prefix (`JIN/BYM` → JIN)
- Drag to reorder agents and projects
- ⌘⌥1–9 hotkeys
- Jump to the exact Orca tab and Herdr tab

## Worth borrowing

1. Allow / Deny permission prompts from the panel (Claude Watch, VibeBar)
2. Drop rows when the terminal closes, by process ID; error state (Claude Nanny)
3. Stop a session from the panel, show the resume command (Claude Sessions)
4. Transcript fallback when hooks are missing (Claude Sessions)
5. Codex and Gemini support from their logs; usage-limit row (Dashbar)
6. Peek and reply; pinning (Claude Code agent view)
7. Read Herdr's socket API for working/blocked/idle so sessions without our hooks still show
