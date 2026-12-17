#!/usr/bin/env python3
"""Background macOS notification & Syncthing fallback watcher for GTA HK."""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import collab  # noqa: E402

SNAPSHOT_PATH = collab.LOCAL_STATE_DIR / "watcher_snapshot.json"
UNANNOUNCED_PATH = collab.LOCAL_STATE_DIR / "unannounced_alerts.json"
ALERTS_LOG_PATH = collab.LOCAL_STATE_DIR / "alerts.log"

POLL_INTERVAL_SECONDS = 2.0
FALLBACK_GRACE_SECONDS = 4.0
LOCAL_SUPPRESS_WINDOW_SECONDS = 15.0


def escape_applescript(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", " ")
        .replace("\r", " ")
    )


def send_macos_notification(title: str, subtitle: str, message: str, sound: str = "Glass") -> None:
    t = escape_applescript(title[:80])
    sub = escape_applescript(subtitle[:80])
    msg = escape_applescript(message[:200])
    snd = escape_applescript(sound)
    script = f'display notification "{msg}" with title "{t}" subtitle "{sub}" sound name "{snd}"'
    try:
        subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=5)
    except Exception:
        pass


def log_alert(line: str) -> None:
    collab.ensure_dirs()
    try:
        with ALERTS_LOG_PATH.open("a", encoding="utf-8") as f:
            f.write(f"[{collab.utc_iso()}] {line}\n")
    except Exception:
        pass


def scan_tracked_files() -> dict[str, float]:
    root = collab.REPO_ROOT.resolve()
    mtimes: dict[str, float] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [
            d
            for d in dirnames
            if d not in collab.IGNORED_DIRS and d != ".collab"
        ]
        for fn in filenames:
            if ".sync-conflict-" in fn:
                continue
            full = Path(dirpath) / fn
            try:
                rel = full.relative_to(root).as_posix()
            except Exception:
                continue
            if collab.is_ignored_collab_path(rel):
                continue
            try:
                mtimes[rel] = full.stat().st_mtime
            except Exception:
                continue
    return mtimes


def recently_touched_locally(rel_files: list[str], now_ts: float) -> bool:
    act = collab.load_json(collab.LOCAL_STATE_DIR / "local_activity.json", {"entries": []})
    recent_files: set[str] = set()
    recent_generic = False
    for entry in act.get("entries", []):
        if now_ts - float(entry.get("ts", 0)) <= LOCAL_SUPPRESS_WINDOW_SECONDS:
            entry_files = entry.get("files", [])
            if not entry_files:
                recent_generic = True
            recent_files.update(entry_files)
    if recent_generic:
        return True
    return bool(rel_files) and all(f in recent_files for f in rel_files)


def append_unannounced_alert(files: list[str]) -> None:
    data = collab.load_json(UNANNOUNCED_PATH, {"alerts": []})
    alerts = list(data.get("alerts", []))
    alerts.append(
        {
            "timestamp": collab.utc_iso(),
            "files": files,
        }
    )
    collab.save_json_atomic(UNANNOUNCED_PATH, {"alerts": alerts[-50:]})


def poll_once(state: dict[str, Any], pending_unannounced: dict[str, float]) -> dict[str, Any]:
    local_agent, peer_agent = collab.detect_identity()
    now_ts = time.time()

    seen_events = set(state.get("watcher_seen_events", []))
    seen_conflicts = set(state.get("seen_conflicts", []))
    prev_mtimes: dict[str, float] | None = state.get("mtimes")

    # 1. Watch .collab/events/*.json for peer events
    events = collab.load_all_events()
    recent_peer_files: set[str] = set()
    for ev in events:
        if ev.get("agent") != local_agent:
            ev_ts = ev.get("id", "")
            # Collect files from peer events so raw Syncthing fallback suppresses duplicates
            if ev_ts not in seen_events:
                seen_events.add(ev_ts)
                files = ev.get("files", [])
                recent_peer_files.update(files)
                peer_label = str(ev.get("agent", peer_agent)).capitalize()
                title = f"GTA HK — {peer_label} updated files"
                subtitle = f"{len(files)} file(s)" + (f" [{ev['task_id']}]" if ev.get("task_id") else "")
                msg = ev.get("summary") or ", ".join(files[:4]) or "Workspace updated"
                send_macos_notification(title, subtitle, msg, sound="Glass")
                log_alert(f"EVENT {ev['id']} ({ev['agent']}): {msg}")

    # 2. Watch for *.sync-conflict-* files
    conflicts = collab.find_sync_conflicts()
    new_conflicts = [c for c in conflicts if c not in seen_conflicts]
    if new_conflicts:
        seen_conflicts.update(new_conflicts)
        send_macos_notification(
            "GTA HK — Syncthing Conflict!",
            f"{len(new_conflicts)} conflict file(s)",
            ", ".join(new_conflicts[:3]),
            sound="Basso",
        )
        log_alert(f"CONFLICT: {', '.join(new_conflicts)}")
    seen_conflicts = set(conflicts)

    # 3. Raw Syncthing fallback detector
    curr_mtimes = scan_tracked_files()
    if prev_mtimes is not None:
        changed: list[str] = []
        for k, mt in curr_mtimes.items():
            if k not in prev_mtimes or abs(mt - float(prev_mtimes[k])) > 0.01:
                changed.append(k)

        if changed:
            if not recently_touched_locally(changed, now_ts):
                for f in changed:
                    if f not in recent_peer_files and f not in pending_unannounced:
                        pending_unannounced[f] = now_ts

        # Clear any pending files that got covered by a peer event
        for f in list(pending_unannounced.keys()):
            if f in recent_peer_files:
                pending_unannounced.pop(f, None)

        # Fire fallback alert if grace window elapsed without a peer event
        ready_files = [
            f for f, first_ts in pending_unannounced.items()
            if now_ts - first_ts >= FALLBACK_GRACE_SECONDS
        ]
        if ready_files:
            for f in ready_files:
                pending_unannounced.pop(f, None)
            peer_label = peer_agent.capitalize()
            send_macos_notification(
                f"GTA HK — Synced changes from {peer_label}",
                f"{len(ready_files)} file(s)",
                ", ".join(ready_files[:4]),
                sound="Glass",
            )
            append_unannounced_alert(sorted(ready_files))
            log_alert(f"SYNC_FALLBACK ({peer_agent}): {', '.join(sorted(ready_files))}")

    seen_list = sorted(seen_events)[-2000:]
    new_state = {
        "watcher_seen_events": seen_list,
        "seen_conflicts": sorted(seen_conflicts),
        "mtimes": curr_mtimes,
        "updated_at": collab.utc_iso(),
    }
    collab.save_json_atomic(SNAPSHOT_PATH, new_state)
    return new_state


def main() -> int:
    parser = argparse.ArgumentParser(description="GTA HK cross-Mac alert watcher")
    parser.add_argument("--once", action="store_true", help="Run a single poll cycle and exit")
    args = parser.parse_args()

    collab.ensure_dirs()
    state = collab.load_json(SNAPSHOT_PATH, {})
    pending_unannounced: dict[str, float] = {}

    if args.once:
        poll_once(state, pending_unannounced)
        return 0

    while True:
        try:
            state = poll_once(state, pending_unannounced)
        except Exception as exc:
            log_alert(f"ERROR: {exc}")
        time.sleep(POLL_INTERVAL_SECONDS)


if __name__ == "__main__":
    raise SystemExit(main())
