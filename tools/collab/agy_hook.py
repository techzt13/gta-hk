#!/usr/bin/env python3
"""Antigravity lifecycle hook handler for GTA HK cross-Mac collaboration."""

from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import collab  # noqa: E402

PENDING_PATH = collab.LOCAL_STATE_DIR / "pending_edits.json"
WRITE_TOOL_NAMES = {
    "write_file",
    "edit_file",
    "replace_file_content",
    "multi_replace_file_content",
    "write_to_file",
}


def read_stdin_json() -> dict:
    try:
        raw = sys.stdin.read()
        if not raw.strip():
            return {}
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def emit(payload: dict) -> int:
    sys.stdout.write(json.dumps(payload))
    sys.stdout.flush()
    return 0


def format_alert_markdown(inbox: dict) -> str:
    parts: list[str] = ["### Collab Alert (`GTA HK`)"]
    if inbox["sync_conflicts"]:
        parts.append("**Sync Conflicts Detected (resolve first):**")
        for c in inbox["sync_conflicts"]:
            parts.append(f"- `{c}`")
    if inbox["unread_events"]:
        parts.append(f"**New Updates from `{inbox['peer_agent']}`:**")
        for ev in inbox["unread_events"]:
            task_tag = f" `[{ev['task_id']}]`" if ev.get("task_id") else ""
            parts.append(f"- {ev['timestamp']}{task_tag}: {ev['summary']}")
            if ev.get("files"):
                shown = ", ".join(f"`{f}`" for f in ev["files"][:6])
                extra = f" (+{len(ev['files']) - 6} more)" if len(ev["files"]) > 6 else ""
                parts.append(f"  - Files: {shown}{extra}")
    if inbox["unannounced_alerts"]:
        parts.append("**Synced File Changes Detected (no event file):**")
        for al in inbox["unannounced_alerts"]:
            shown = ", ".join(f"`{f}`" for f in al.get("files", [])[:6])
            parts.append(f"- {al.get('timestamp', '')}: {shown}")
    if inbox["peer_locks"]:
        parts.append("**Active Peer Locks (do not edit):**")
        for lk in inbox["peer_locks"]:
            paths_str = ", ".join(f"`{p}`" for p in lk.get("paths", []))
            parts.append(f"- `[{lk.get('task_id', '?')}]` `{lk['agent']}`: {paths_str}")
    return "\n".join(parts)


def handle_session_start() -> dict:
    inbox = collab.collect_inbox(advance_cursor=True)
    if not (inbox["has_alerts"] or inbox["peer_locks"]):
        return {}
    agent_text = collab.format_inbox_text(inbox)
    md = format_alert_markdown(inbox)
    return {
        "injectSteps": [
            {
                "systemMessage": {
                    "systemMessage": agent_text,
                    "metadata": {"user_markdown": md},
                }
            }
        ]
    }


def handle_pre_invocation() -> dict:
    inbox = collab.collect_inbox(advance_cursor=True)
    if not inbox["has_alerts"]:
        return {}
    agent_text = collab.format_inbox_text(inbox)
    md = format_alert_markdown(inbox)
    return {
        "injectSteps": [
            {
                "systemMessage": {
                    "systemMessage": agent_text,
                    "metadata": {"user_markdown": md},
                }
            }
        ]
    }


def extract_tool_paths(args: dict) -> list[str]:
    found: list[str] = []
    for key in ("Path", "path", "TargetFile", "targetFile", "file_path", "FilePath"):
        val = args.get(key)
        if isinstance(val, str) and val.strip():
            found.append(val.strip())
    return found


def handle_post_tool_use(payload: dict) -> dict:
    collab.ensure_dirs()
    tool_call = payload.get("toolCall") or {}
    tool_name = str(tool_call.get("name", "")).strip()
    args = tool_call.get("args") or {}
    if not isinstance(args, dict):
        args = {}

    state = collab.load_json(
        PENDING_PATH,
        {"turn_start_ts": time.time(), "files": [], "saw_run_command": False},
    )
    if "turn_start_ts" not in state:
        state["turn_start_ts"] = time.time()

    touched: list[str] = []
    if tool_name in WRITE_TOOL_NAMES:
        for raw_p in extract_tool_paths(args):
            rel = collab.normalize_relpath(raw_p)
            if rel and not collab.is_ignored_collab_path(rel):
                touched.append(rel)
    elif tool_name == "run_command":
        state["saw_run_command"] = True

    if touched:
        existing = set(state.get("files", []))
        existing.update(touched)
        state["files"] = sorted(existing)
        collab.record_local_activity(touched, source=f"hook:{tool_name}")
    elif tool_name == "run_command":
        collab.record_local_activity([], source="hook:run_command")

    collab.save_json_atomic(PENDING_PATH, state)
    return {}


def scan_recent_repo_changes(since_ts: float) -> list[str]:
    """Find non-ignored repo files modified since turn start (for run_command side effects)."""
    root = collab.REPO_ROOT.resolve()
    changed: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [
            d
            for d in dirnames
            if d not in collab.IGNORED_DIRS and d != ".collab"
        ]
        for fn in filenames:
            full = Path(dirpath) / fn
            try:
                rel = full.relative_to(root).as_posix()
            except Exception:
                continue
            if collab.is_ignored_collab_path(rel):
                continue
            try:
                if full.stat().st_mtime >= since_ts:
                    changed.append(rel)
            except Exception:
                continue
    return sorted(set(changed))


def handle_stop(payload: dict) -> dict:
    collab.ensure_dirs()
    state = collab.load_json(PENDING_PATH, {})
    files = set(state.get("files", []))
    if state.get("saw_run_command"):
        since_ts = float(state.get("turn_start_ts", time.time())) - 1.0
        files.update(scan_recent_repo_changes(since_ts))

    clean_files = sorted(f for f in files if f and not collab.is_ignored_collab_path(f))
    if clean_files:
        last_input = str(payload.get("lastUserInput", "")).strip()
        last_input = " ".join(last_input.split())
        if len(last_input) > 120:
            last_input = last_input[:117] + "..."
        summary = f"Antigravity updated {len(clean_files)} file(s)"
        if last_input:
            summary += f" (task: {last_input})"
        collab.create_event(summary=summary, files=clean_files, source="agy-hook")

    if PENDING_PATH.exists():
        PENDING_PATH.unlink()
    return {"decision": "stop"}


def main() -> int:
    event = sys.argv[1] if len(sys.argv) > 1 else ""
    payload = read_stdin_json()
    try:
        if event == "session_start":
            return emit(handle_session_start())
        if event == "pre_invocation":
            return emit(handle_pre_invocation())
        if event == "post_tool_use":
            return emit(handle_post_tool_use(payload))
        if event == "stop":
            return emit(handle_stop(payload))
        return emit({})
    except Exception:
        # Fail open: never block Antigravity execution on hook errors
        if event == "stop":
            return emit({"decision": "stop"})
        return emit({})


if __name__ == "__main__":
    raise SystemExit(main())
