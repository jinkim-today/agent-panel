#!/usr/bin/env python3
"""Record each Claude Code session's state for the SwiftBar menu bar (agents plugin).

One JSON file per session in ~/.claude/agent-status/. Runs on every hook event,
so it must stay fast and never fail the hook (always exit 0).
"""
import json
import os
import sys
import time

STATUS_DIR = os.path.expanduser("~/.claude/agent-status")

# Hook event -> state. Events not listed keep the current state.
STATE_BY_EVENT = {
    "SessionStart": "idle",
    "UserPromptSubmit": "working",
    "Stop": "done",
    "StopFailure": "error",
    "PermissionRequest": "waiting",
    "Elicitation": "waiting",
    "Notification": "waiting",
}


def custom_title(transcript_path):
    # /rename writes {"type":"custom-title","customTitle":...}; the last one wins.
    try:
        with open(transcript_path, "rb") as f:
            data = f.read()
    except OSError:
        return None
    i = data.rfind(b'"custom-title"')
    if i < 0:
        return None
    start = data.rfind(b"\n", 0, i) + 1
    end = data.find(b"\n", i)
    try:
        return json.loads(data[start:end if end >= 0 else None]).get("customTitle")
    except ValueError:
        return None


def main():
    try:
        hook = json.load(sys.stdin)
    except ValueError:
        return
    if hook.get("agent_id"):  # subagent events belong to the parent session
        return
    sid = hook.get("session_id")
    event = hook.get("hook_event_name", "")
    if not sid:
        return
    os.makedirs(STATUS_DIR, exist_ok=True)
    path = os.path.join(STATUS_DIR, f"{sid}.json")

    if event == "SessionEnd":
        try:
            os.remove(path)
        except OSError:
            pass
        return

    try:
        with open(path) as f:
            rec = json.load(f)
    except (OSError, ValueError):
        rec = {}

    now = time.time()
    state = STATE_BY_EVENT.get(event)
    # A tool running after a permission prompt means Jin answered it.
    if event in ("PostToolUse", "PreToolUse") and rec.get("state") == "waiting":
        state = "working"
    # Idle-prompt notifications fire after Stop; keep "done" rather than "waiting".
    if event == "Notification" and "idle" in str(hook.get("notification_type", hook.get("message", ""))).lower():
        state = None

    if state and state != rec.get("state"):
        rec["state"] = state
        rec["since"] = now
    rec.setdefault("state", "idle")
    rec.setdefault("since", now)

    cwd = hook.get("cwd") or rec.get("cwd") or ""
    rec["cwd"] = cwd
    rec["session_id"] = sid
    rec["updated"] = now
    rec["host"] = "Herdr" if os.environ.get("HERDR_ENV") == "1" else (
        "Orca" if os.environ.get("ORCA_PANE_KEY") else rec.get("host", "Terminal"))
    # Where the session lives, so the floating panel can jump to it on click.
    for key, env in (("orca_terminal", "ORCA_TERMINAL_HANDLE"), ("herdr_workspace", "HERDR_WORKSPACE_ID"),
                     ("herdr_tab", "HERDR_TAB_ID"), ("herdr_pane", "HERDR_PANE_ID"),
                     # Several Herdr sessions run at once and reuse ids like "w3"; the socket picks the right one.
                     ("herdr_socket", "HERDR_SOCKET_PATH")):
        if os.environ.get(env):
            rec[key] = os.environ[env]
    prompt = " ".join(str(hook.get("prompt", "")).split())
    # Background-task notices arrive as prompts like "<task-notification>..."; not Jin's request.
    if event == "UserPromptSubmit" and not prompt.startswith("<"):
        rec["last_prompt"] = prompt[:80]
        rec.setdefault("first_prompt", prompt[:40])
    if event in ("SessionStart", "UserPromptSubmit", "Stop") or "name" not in rec:
        title = custom_title(hook.get("transcript_path", ""))
        if title:
            rec["name"] = title

    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(rec, f, ensure_ascii=False)
    os.replace(tmp, path)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
