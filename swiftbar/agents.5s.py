#!/usr/bin/env python3
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>true</swiftbar.hideLastUpdated>
# <swiftbar.hideDisappearingTime>true</swiftbar.hideDisappearingTime>
# <swiftbar.hideAbout>true</swiftbar.hideAbout>
"""Menu bar view of every Claude Code session (Orca, Herdr, plain terminal).

Reads the files written by ~/.claude/hooks/agent-status.py. Clicking a done
session marks it seen (moves it to Idle).
"""
import glob
import json
import os
import sys
import time

STATUS_DIR = os.path.expanduser("~/.claude/agent-status")
STALE_AFTER = 12 * 3600  # sessions killed without SessionEnd
SECTIONS = [
    ("waiting", "🔴", "Needs you"),
    ("error", "⚠️", "Error"),
    ("working", "⏳", "Working"),
    ("done", "✅", "Done"),
]


def mark_seen(sid):
    path = os.path.join(STATUS_DIR, f"{sid}.json")
    try:
        with open(path) as f:
            rec = json.load(f)
        rec["state"] = "idle"
        rec["since"] = time.time()
        with open(path, "w") as f:
            json.dump(rec, f, ensure_ascii=False)
    except (OSError, ValueError):
        pass


def ago(ts):
    m = int((time.time() - ts) // 60)
    return "now" if m < 1 else f"{m}m" if m < 60 else f"{m // 60}h{m % 60:02d}m"


def label(rec):
    if rec.get("name"):
        return rec["name"]
    folder = os.path.basename(rec.get("cwd", "").rstrip("/")) or "?"
    first = rec.get("first_prompt")
    return f"{folder} · {first[:25]}" if first else f"{folder} (no name)"


def clean(text):
    # "|" starts SwiftBar params; keep the line literal.
    return text.replace("|", "/")


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--seen":
        mark_seen(sys.argv[2])
        return

    now = time.time()
    recs = []
    for path in glob.glob(os.path.join(STATUS_DIR, "*.json")):
        try:
            with open(path) as f:
                rec = json.load(f)
        except (OSError, ValueError):
            continue
        if now - rec.get("updated", 0) > STALE_AFTER:
            continue
        recs.append(rec)

    by_state = {}
    for rec in recs:
        by_state.setdefault(rec.get("state", "idle"), []).append(rec)
    for group in by_state.values():
        group.sort(key=lambda r: r.get("since", 0), reverse=True)

    title = " ".join(f"{icon}{len(by_state[s])}" for s, icon, _ in SECTIONS if by_state.get(s))
    print(title or "🤖")
    print("---")

    me = os.path.abspath(__file__)
    for state, icon, heading in SECTIONS:
        group = by_state.get(state, [])
        if not group:
            continue
        print(f"{heading} ({len(group)}) | size=12 color=gray")
        for rec in group:
            line = f"{icon} {clean(label(rec))}   {ago(rec.get('since', now))} · {rec.get('host', '')}"
            params = "size=14"
            if state in ("done", "error"):
                params += f" bash=\"{me}\" param1=--seen param2={rec['session_id']} terminal=false refresh=true"
            print(f"{line} | {params}")
            if rec.get("last_prompt"):
                print(f"   {clean(rec['last_prompt'][:60])} | size=11 color=gray")
        print("---")

    idle = by_state.get("idle", [])
    if idle:
        print(f"Idle ({len(idle)})")
        for rec in idle:
            print(f"--{clean(label(rec))}   {ago(rec.get('since', now))} · {rec.get('host', '')}")
    if not recs:
        print("No sessions yet | color=gray")
    print("---")
    print("Click a done session to mark it seen | size=11 color=gray")


if __name__ == "__main__":
    main()
