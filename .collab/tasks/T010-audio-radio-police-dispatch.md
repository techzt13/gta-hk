# T010 — Procedural Audio, City Radio & Police Dispatch Voices

- **ID:** T010
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/audio/`, `game/audio/`, `game/assets/audio/`
- **Depends On:** T007

## Goal
Build a 100% AI/procedural audio suite for GTA HK:
1. Python DSP generator (`tools/audio/generate_audio.py`) creating `.wav` sound assets in `game/assets/audio/`: engine loop, drift tire screech, nitro whoosh, collision impact, HK two-tone police siren, rain & Victoria Harbour night ambiance, UI/cash-bank chimes, and 2–3 switchable procedural Hong Kong synth/outrun radio music tracks.
2. Radio-filtered police dispatch voice callouts generated via macOS `say` + `ffmpeg` bandpass/static radio filter (1–5 star escalations + Central, Wan Chai, Causeway Bay, and Victoria Peak district callouts).
3. `AudioManager` (`game/audio/audio_manager.gd`) wired to `EventBus` signals + live vehicle speed/RPM/drift state, with radio station cycling (`B`) and mute toggle (`M`).

## Acceptance Criteria
1. `python3 tools/audio/generate_audio.py` runs cleanly and produces all `.wav` audio assets in `game/assets/audio/`.
2. `godot --headless --path game -- --verify-t010` loads all audio streams and triggers `EventBus` audio hooks with zero missing resources (`T010_AUDIO_OK`).
