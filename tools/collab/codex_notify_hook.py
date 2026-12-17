#!/usr/bin/env python3
"""OpenAI Codex CLI `notify` hook for automatic outbound GTA HK collaboration alerts."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import collab  # noqa: E402

SNAPSHOT_PATH = collab.LOCAL_STATE_DIR / "codex_last_snapshot.json"


def parse_payload() -> dict:
    raw = ""
    if len(sys.argv) > 1 and sys.argv[-1].strip():
        raw = sys.argv[-1]
    elif not sys.stdin.isatty():
        raw = sys.stdin.read()
    if not raw.strip():
        return {}
    try:
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def scan_repo_mtimes() -> dict[str, float]:
    root = collab.REPO_ROOT.resolve()
    mtimes: dict[str, float] = {}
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
                mtimes[rel] = full.stat().st_mtime
            except Exception:
                continue
    return mtimes


def main() -> int:
    try:
        payload = parse_payload()
        event_type = str(payload.get("type", "")).strip()
        if event_type and event_type != "agent-turn-complete":
            return 0

        collab.ensure_dirs()
        prev_snapshot = collab.load_json(SNAPSHOT_PATH, None)
        curr_snapshot = scan_repo_mtimes()

        changed_files: list[str] = []
        if isinstance(prev_snapshot, dict):
            prev_mtimes = prev_snapshot.get("mtimes", {})
            for path_key, mtime in curr_snapshot.items():
                if path_key not in prev_mtimes or abs(mtime - float(prev_mtimes[path_key])) > 0.01:
                    changed_files.append(path_key)
        else:
            changed_files = collab.detect_git_changed_files()

        # Also intersect/include git dirty files if snapshot missed anything
        git_dirty = set(collab.detect_git_changed_files())
        if isinstance(prev_snapshot, dict):
            prev_dirty = set(prev_snapshot.get("git_dirty", []))
            changed_files.extend(sorted(git_dirty - prev_dirty))

        changed_files = sorted(set(f for f in changed_files if f and not collab.is_ignored_collab_path(f)))

        collab.save_json_atomic(
            SNAPSHOT_PATH,
            {
                "mtimes": curr_snapshot,
                "git_dirty": sorted(git_dirty),
                "updated_at": collab.utc_iso(),
            },
        )

        if changed_files:
            msg = str(payload.get("last-assistant-message") or payload.get("last_assistant_message") or "").strip()
            msg = " ".join(msg.split())
            if len(msg) > 160:
                msg = msg[:157] + "..."
            summary = msg or f"Codex updated {len(changed_files)} file(s)"
            collab.create_event(summary=summary, files=changed_files, source="codex-hook")
    except Exception:
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
