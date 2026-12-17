#!/usr/bin/env python3
"""Cross-Mac / multi-agent coordination CLI for GTA HK (stdlib-only)."""

from __future__ import annotations

import argparse
import json
import os
import re
import secrets
import socket
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
COLLAB_DIR = REPO_ROOT / ".collab"
EVENTS_DIR = COLLAB_DIR / "events"
LOCKS_DIR = COLLAB_DIR / "locks"
TASKS_DIR = COLLAB_DIR / "tasks"
LOCAL_STATE_DIR = COLLAB_DIR / ".local_state"

IGNORED_DIRS = {".git", ".stfolder", ".godot", "__pycache__", ".venv", "venv", "builds"}
IGNORED_SUBPATHS = ("tools/map_pipeline/raw_cache",)


def ensure_dirs() -> None:
    for d in (EVENTS_DIR, LOCKS_DIR, TASKS_DIR, LOCAL_STATE_DIR):
        d.mkdir(parents=True, exist_ok=True)


def detect_identity(repo_root: Path | None = None) -> tuple[str, str]:
    """Return (local_agent, peer_agent)."""
    env_agent = os.environ.get("GTA_HK_AGENT", "").strip().lower()
    if env_agent:
        peer = "codex" if env_agent == "antigravity" else ("antigravity" if env_agent == "codex" else "peer")
        return env_agent, peer

    root_str = str((repo_root or REPO_ROOT).resolve())
    if root_str == "/Users/zacktudor/gta-hk" or "zacktudor" in root_str:
        return "antigravity", "codex"
    if root_str == "/Applications/Github/gta-hk" or "/Applications/Github" in root_str:
        return "codex", "antigravity"

    slug = re.sub(r"[^a-z0-9_-]+", "-", socket.gethostname().lower()).strip("-") or "agent"
    return slug, "peer"


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def utc_iso(dt: datetime | None = None) -> str:
    return (dt or utc_now()).strftime("%Y-%m-%dT%H:%M:%SZ")


def load_json(path: Path, default: Any) -> Any:
    if not path.exists():
        return default
    try:
        with path.open("r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def save_json_atomic(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{secrets.token_hex(3)}.tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, sort_keys=False)
        f.write("\n")
    os.replace(tmp, path)


def normalize_relpath(p: str, repo_root: Path | None = None) -> str:
    root = (repo_root or REPO_ROOT).resolve()
    raw = p.strip()
    if not raw:
        return ""
    path_obj = Path(raw)
    if path_obj.is_absolute():
        try:
            rel = path_obj.resolve().relative_to(root)
            return rel.as_posix()
        except Exception:
            return raw
    return Path(raw).as_posix().lstrip("./")


def is_ignored_collab_path(rel_path: str) -> bool:
    norm = rel_path.lstrip("./")
    if not norm:
        return True
    parts = norm.split("/")
    if parts[0] in {".collab", ".git", ".stfolder", ".godot", "builds", "__pycache__", ".venv", "venv"}:
        return True
    if any(norm.startswith(sub) for sub in IGNORED_SUBPATHS):
        return True
    if ".sync-conflict-" in norm:
        return True
    return False


def detect_git_changed_files(repo_root: Path | None = None) -> list[str]:
    root = repo_root or REPO_ROOT
    try:
        proc = subprocess.run(
            ["git", "status", "--porcelain"],
            cwd=str(root),
            capture_output=True,
            text=True,
            timeout=5,
        )
        if proc.returncode != 0:
            return []
        files: list[str] = []
        for line in proc.stdout.splitlines():
            if len(line) < 4:
                continue
            path_part = line[3:].strip()
            if " -> " in path_part:
                path_part = path_part.split(" -> ", 1)[1].strip()
            path_part = path_part.strip('"')
            rel = normalize_relpath(path_part, root)
            if rel and not is_ignored_collab_path(rel):
                files.append(rel)
        return sorted(set(files))
    except Exception:
        return []


def record_local_activity(files: list[str], source: str = "cli") -> None:
    ensure_dirs()
    act_path = LOCAL_STATE_DIR / "local_activity.json"
    data = load_json(act_path, {"entries": []})
    now_ts = time.time()
    entries = [e for e in data.get("entries", []) if now_ts - float(e.get("ts", 0)) < 300]
    entries.append(
        {
            "ts": now_ts,
            "iso": utc_iso(),
            "source": source,
            "files": [normalize_relpath(f) for f in files if f],
        }
    )
    save_json_atomic(act_path, {"entries": entries[-100:]})


def find_sync_conflicts(repo_root: Path | None = None) -> list[str]:
    root = (repo_root or REPO_ROOT).resolve()
    conflicts: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in {".git", ".stfolder", ".godot", "node_modules", "__pycache__"}]
        for fn in filenames:
            if ".sync-conflict-" in fn:
                full = Path(dirpath) / fn
                try:
                    conflicts.append(full.relative_to(root).as_posix())
                except Exception:
                    conflicts.append(str(full))
    return sorted(conflicts)


def load_all_events() -> list[dict[str, Any]]:
    ensure_dirs()
    events: list[dict[str, Any]] = []
    for p in sorted(EVENTS_DIR.glob("*.json")):
        obj = load_json(p, None)
        if isinstance(obj, dict) and obj.get("id"):
            obj["_file"] = p.name
            events.append(obj)
    events.sort(key=lambda e: (e.get("timestamp", ""), e.get("id", "")))
    return events


def load_all_locks() -> list[dict[str, Any]]:
    ensure_dirs()
    locks: list[dict[str, Any]] = []
    for p in sorted(LOCKS_DIR.glob("*.lock.json")):
        obj = load_json(p, None)
        if isinstance(obj, dict) and obj.get("agent"):
            obj["_file"] = p.name
            locks.append(obj)
    return locks


def paths_overlap(p1: str, p2: str) -> bool:
    a = normalize_relpath(p1).rstrip("/")
    b = normalize_relpath(p2).rstrip("/")
    if not a or not b:
        return False
    return a == b or a.startswith(b + "/") or b.startswith(a + "/")


def create_event(
    summary: str,
    files: list[str] | None = None,
    task_id: str | None = None,
    source: str = "cli",
) -> dict[str, Any]:
    ensure_dirs()
    agent, _ = detect_identity()
    now = utc_now()
    ts_compact = now.strftime("%Y%m%dT%H%M%SZ")
    rand_hex = secrets.token_hex(3)
    event_id = f"{ts_compact}-{agent}-{rand_hex}"

    clean_files = [normalize_relpath(f) for f in (files or []) if f]
    clean_files = [f for f in clean_files if f and not is_ignored_collab_path(f)]
    if not clean_files and files is None:
        clean_files = detect_git_changed_files()

    event = {
        "id": event_id,
        "timestamp": utc_iso(now),
        "agent": agent,
        "host": socket.gethostname(),
        "repo_path": str(REPO_ROOT),
        "summary": summary.strip(),
        "task_id": task_id or "",
        "files": sorted(set(clean_files)),
        "source": source,
    }
    out_path = EVENTS_DIR / f"{event_id}.json"
    save_json_atomic(out_path, event)
    record_local_activity(event["files"], source=source)
    return event


def collect_inbox(advance_cursor: bool = True) -> dict[str, Any]:
    ensure_dirs()
    local_agent, peer_agent = detect_identity()
    cursor_path = LOCAL_STATE_DIR / "cursor.json"
    cursor = load_json(cursor_path, {"seen_event_ids": [], "last_checked_at": ""})
    seen_ids = set(cursor.get("seen_event_ids", []))

    all_events = load_all_events()
    unread_events = [
        e
        for e in all_events
        if e.get("agent") != local_agent and e.get("id") not in seen_ids
    ]

    unannounced_path = LOCAL_STATE_DIR / "unannounced_alerts.json"
    unannounced_raw = load_json(unannounced_path, {"alerts": []})
    unannounced_alerts = list(unannounced_raw.get("alerts", []))

    locks = load_all_locks()
    peer_locks = [lk for lk in locks if lk.get("agent") != local_agent]
    own_locks = [lk for lk in locks if lk.get("agent") == local_agent]
    conflicts = find_sync_conflicts()

    if advance_cursor:
        new_seen = sorted(seen_ids | {e["id"] for e in unread_events})
        # Keep bounded history while retaining recent IDs
        if len(new_seen) > 2000:
            new_seen = new_seen[-2000:]
        save_json_atomic(
            cursor_path,
            {
                "seen_event_ids": new_seen,
                "last_checked_at": utc_iso(),
            },
        )
        if unannounced_alerts:
            save_json_atomic(unannounced_path, {"alerts": []})

    return {
        "local_agent": local_agent,
        "peer_agent": peer_agent,
        "unread_events": unread_events,
        "unannounced_alerts": unannounced_alerts,
        "peer_locks": peer_locks,
        "own_locks": own_locks,
        "sync_conflicts": conflicts,
        "has_alerts": bool(unread_events or unannounced_alerts or conflicts),
    }


def format_inbox_text(inbox: dict[str, Any]) -> str:
    lines: list[str] = []
    local_agent = inbox["local_agent"]
    peer_agent = inbox["peer_agent"]
    lines.append(f"GTA HK Collab Inbox ({local_agent} <- {peer_agent})")

    if inbox["sync_conflicts"]:
        lines.append("")
        lines.append("SYNC CONFLICTS DETECTED (resolve before editing):")
        for c in inbox["sync_conflicts"]:
            lines.append(f"  - {c}")

    if inbox["unread_events"]:
        lines.append("")
        lines.append(f"Unread Peer Events ({len(inbox['unread_events'])}):")
        for ev in inbox["unread_events"]:
            task_tag = f" [{ev['task_id']}]" if ev.get("task_id") else ""
            lines.append(f"  - {ev['timestamp']} {ev['agent']}{task_tag}: {ev['summary']}")
            if ev.get("files"):
                shown = ", ".join(ev["files"][:8])
                extra = f" (+{len(ev['files']) - 8} more)" if len(ev["files"]) > 8 else ""
                lines.append(f"    Files: {shown}{extra}")
    else:
        lines.append("- No new unread peer events.")

    if inbox["unannounced_alerts"]:
        lines.append("")
        lines.append(f"Synced File Changes Detected Without Event ({len(inbox['unannounced_alerts'])}):")
        for al in inbox["unannounced_alerts"]:
            files_str = ", ".join(al.get("files", [])[:8])
            lines.append(f"  - {al.get('timestamp', '')}: {files_str}")

    if inbox["peer_locks"]:
        lines.append("")
        lines.append(f"Active Peer Locks ({len(inbox['peer_locks'])}) — DO NOT EDIT THESE PATHS:")
        for lk in inbox["peer_locks"]:
            note = f" ({lk['note']})" if lk.get("note") else ""
            lines.append(f"  - [{lk.get('task_id', '?')}] {lk['agent']}: {', '.join(lk.get('paths', []))}{note}")

    return "\n".join(lines)


def parse_task_metadata(task_path: Path) -> dict[str, str]:
    meta = {
        "file": task_path.name,
        "id": task_path.stem.split("-")[0],
        "title": task_path.stem,
        "status": "unknown",
        "owner": "unassigned",
        "track": "-",
        "paths": "-",
    }
    try:
        text = task_path.read_text(encoding="utf-8")
    except Exception:
        return meta

    lines = text.splitlines()
    # Support optional YAML frontmatter or Key: Value metadata lines near top
    for line in lines[:25]:
        stripped = line.strip()
        if stripped.startswith("# ") and meta["title"] == task_path.stem:
            meta["title"] = stripped[2:].strip()
            continue
        m = re.match(r"^(?:- )?\**([A-Za-z_]+)\**\s*:\s*\**(.+)$", stripped)
        if m:
            k = m.group(1).strip().lower()
            v = m.group(2).strip().strip("*` ")
            if k in meta:
                meta[k] = v
    return meta


def cmd_whoami(_args: argparse.Namespace) -> int:
    agent, peer = detect_identity()
    print(f"agent={agent} peer={peer} repo={REPO_ROOT}")
    return 0


def cmd_inbox(args: argparse.Namespace) -> int:
    inbox = collect_inbox(advance_cursor=not args.peek)
    if args.json:
        print(json.dumps(inbox, indent=2))
    else:
        print(format_inbox_text(inbox))
    return 0


def cmd_announce(args: argparse.Namespace) -> int:
    files = args.files if args.files is not None else None
    ev = create_event(summary=args.summary, files=files, task_id=args.task, source=args.source)
    print(f"Announced {ev['id']} ({len(ev['files'])} file(s)): {ev['summary']}")
    return 0


def cmd_lock(args: argparse.Namespace) -> int:
    ensure_dirs()
    agent, _ = detect_identity()
    task_slug = re.sub(r"[^A-Za-z0-9_-]+", "-", args.task.strip()).strip("-")
    if not task_slug:
        print("Error: invalid --task id", file=sys.stderr)
        return 1

    norm_paths = [normalize_relpath(p) for p in args.paths if normalize_relpath(p)]
    if not norm_paths:
        print("Error: provide at least one path in --paths", file=sys.stderr)
        return 1

    overlaps: list[str] = []
    for lk in load_all_locks():
        if lk.get("agent") == agent:
            continue
        for p_mine in norm_paths:
            for p_theirs in lk.get("paths", []):
                if paths_overlap(p_mine, p_theirs):
                    overlaps.append(f"{lk['agent']} [{lk.get('task_id')}] locks {p_theirs} (overlaps {p_mine})")

    if overlaps:
        print("WARNING: Lock overlap detected with peer agent:", file=sys.stderr)
        for o in overlaps:
            print(f"  ! {o}", file=sys.stderr)

    lock_obj = {
        "agent": agent,
        "task_id": task_slug,
        "paths": norm_paths,
        "note": args.note or "",
        "created_at": utc_iso(),
    }
    lock_file = LOCKS_DIR / f"{agent}-{task_slug}.lock.json"
    save_json_atomic(lock_file, lock_obj)
    record_local_activity([], source="lock")
    print(f"Locked {task_slug} for {agent}: {', '.join(norm_paths)}")
    return 0


def cmd_unlock(args: argparse.Namespace) -> int:
    ensure_dirs()
    agent, _ = detect_identity()
    task_slug = re.sub(r"[^A-Za-z0-9_-]+", "-", args.task.strip()).strip("-")
    lock_file = LOCKS_DIR / f"{agent}-{task_slug}.lock.json"
    if lock_file.exists():
        lock_file.unlink()
        print(f"Unlocked {task_slug} for {agent}")
    else:
        print(f"No lock file found for {agent} task {task_slug}")
    return 0


def cmd_locks(_args: argparse.Namespace) -> int:
    locks = load_all_locks()
    if not locks:
        print("No active locks.")
        return 0
    for lk in locks:
        note = f" | {lk['note']}" if lk.get("note") else ""
        print(f"[{lk.get('task_id', '?')}] {lk['agent']}: {', '.join(lk.get('paths', []))} (since {lk.get('created_at', '?')}){note}")
    return 0


def cmd_tasks(_args: argparse.Namespace) -> int:
    ensure_dirs()
    task_files = sorted(TASKS_DIR.glob("T*.md"))
    if not task_files:
        print("No tasks found in .collab/tasks/")
        return 0
    rows = [parse_task_metadata(p) for p in task_files]
    print(f"{'ID':<6} {'STATUS':<13} {'OWNER':<13} {'TRACK':<8} {'TITLE'}")
    print("-" * 76)
    for r in rows:
        print(f"{r['id']:<6} {r['status']:<13} {r['owner']:<13} {r['track']:<8} {r['title']}")
    return 0


def cmd_status(_args: argparse.Namespace) -> int:
    agent, peer = detect_identity()
    print(f"Identity: {agent} (peer: {peer})")
    print(f"Repo:     {REPO_ROOT}")

    plist_path = Path.home() / "Library" / "LaunchAgents" / "com.gtahk.collab-watcher.plist"
    watcher_running = "not installed"
    if plist_path.exists():
        try:
            proc = subprocess.run(
                ["launchctl", "list", "com.gtahk.collab-watcher"],
                capture_output=True,
                text=True,
                timeout=3,
            )
            watcher_running = "running" if proc.returncode == 0 else "installed (not loaded)"
        except Exception:
            watcher_running = "installed (status unknown)"
    print(f"Watcher:  {watcher_running}")

    events = load_all_events()
    peer_events = [e for e in events if e.get("agent") != agent]
    if peer_events:
        latest = peer_events[-1]
        print(f"Last Peer Event: {latest['timestamp']} [{latest['agent']}] {latest['summary']}")
    else:
        print("Last Peer Event: none yet")

    locks = load_all_locks()
    print(f"Active Locks:    {len(locks)}")
    conflicts = find_sync_conflicts()
    print(f"Sync Conflicts:  {len(conflicts)}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="GTA HK multi-agent collaboration CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("whoami", help="Show detected agent identity").set_defaults(func=cmd_whoami)

    p_inbox = sub.add_parser("inbox", help="Show unread peer events, locks, and sync conflicts")
    p_inbox.add_argument("--peek", action="store_true", help="Do not advance unread cursor")
    p_inbox.add_argument("--json", action="store_true", help="Output raw JSON")
    p_inbox.set_defaults(func=cmd_inbox)

    p_ann = sub.add_parser("announce", help="Broadcast a change event to peer agents")
    p_ann.add_argument("--summary", required=True, help="Short description of changes made")
    p_ann.add_argument("--files", nargs="*", default=None, help="Files touched (auto-detects via git if omitted)")
    p_ann.add_argument("--task", default=None, help="Optional task ID (e.g. T001)")
    p_ann.add_argument("--source", default="cli", help="Event source tag")
    p_ann.set_defaults(func=cmd_announce)

    p_lock = sub.add_parser("lock", help="Claim a path lock for a task")
    p_lock.add_argument("--task", required=True, help="Task ID (e.g. T001)")
    p_lock.add_argument("--paths", nargs="+", required=True, help="Directories or files to lock")
    p_lock.add_argument("--note", default="", help="Optional note")
    p_lock.set_defaults(func=cmd_lock)

    p_unlock = sub.add_parser("unlock", help="Release a task lock")
    p_unlock.add_argument("--task", required=True, help="Task ID to unlock")
    p_unlock.set_defaults(func=cmd_unlock)

    sub.add_parser("locks", help="List all active locks").set_defaults(func=cmd_locks)
    sub.add_parser("tasks", help="List task board items from .collab/tasks").set_defaults(func=cmd_tasks)
    sub.add_parser("status", help="Show collab status summary").set_defaults(func=cmd_status)
    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
