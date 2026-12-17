#!/usr/bin/env python3
"""100% procedural DSP + macOS say/ffmpeg police dispatch audio generator for GTA HK."""

from __future__ import annotations

import array
import math
import random
import shutil
import subprocess
import tempfile
import wave
from pathlib import Path

SR = 22050
TAU = 2.0 * math.pi
REPO_ROOT = Path(__file__).resolve().parents[2]
AUDIO_ROOT = REPO_ROOT / "game" / "assets" / "audio"


def write_wav(path: Path, samples: list[float], sample_rate: int = SR) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / peak if peak > 0.88 else 1.0
    pcm = array.array("h", (max(-32767, min(32767, int(s * scale * 32767.0))) for s in samples))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm.tobytes())


def read_wav_mono(path: Path) -> list[float]:
    with wave.open(str(path), "rb") as wf:
        raw = wf.readframes(wf.getnframes())
        arr = array.array("h")
        arr.frombytes(raw)
        return [v / 32768.0 for v in arr]


def gen_engine_loop(dur: float = 2.0) -> list[float]:
    """Seamless phase-aligned multi-harmonic sports/taxi engine rumble."""
    n = int(SR * dur)
    f0 = 42.0  # integer cycles over 2.0s (84 cycles)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        wobble = 1.0 + 0.015 * math.sin(TAU * 4.0 * t)
        s = (
            0.46 * math.sin(TAU * f0 * t * wobble)
            + 0.30 * math.sin(TAU * (f0 * 2.0) * t)
            + 0.18 * math.sin(TAU * (f0 * 3.0) * t)
            + 0.10 * math.sin(TAU * (f0 * 4.0) * t)
        )
        out[i] = math.tanh(s * 1.45) * 0.68
    return out


def gen_tire_screech(dur: float = 2.0) -> list[float]:
    """Seamless resonant asphalt drift tire squeal."""
    rng = random.Random(101)
    n = int(SR * dur)
    out = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i / SR
        # Seamless FM carrier + bandpass-like resonance
        fm = math.sin(TAU * 6.0 * t) * 45.0
        tone = math.sin(TAU * (1320.0 + fm) * t) * 0.52 + math.sin(TAU * (1980.0 - fm) * t) * 0.32
        noise = rng.uniform(-1.0, 1.0)
        lp = 0.72 * lp + 0.28 * noise
        out[i] = (tone * (0.72 + 0.28 * math.sin(TAU * 3.0 * t)) + lp * 0.22) * 0.55
    # Crossfade loop seam
    seam = int(0.05 * SR)
    for k in range(seam):
        w = k / seam
        out[k] = out[k] * w + out[-seam + k] * (1.0 - w)
    return out


def gen_nitro_whoosh(dur: float = 1.5) -> list[float]:
    rng = random.Random(102)
    n = int(SR * dur)
    out = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.12) * math.exp(-max(0.0, t - 0.18) * 2.1)
        freq = 180.0 + 920.0 * (1.0 - math.exp(-t * 3.2))
        spool = math.sin(TAU * freq * t) * 0.35
        lp = 0.80 * lp + 0.20 * rng.uniform(-1.0, 1.0)
        out[i] = (spool + lp * 0.95) * env * 0.75
    return out


def gen_collision_impact(dur: float = 0.65) -> list[float]:
    rng = random.Random(103)
    n = int(SR * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        thud = math.sin(TAU * (120.0 * math.exp(-t * 14.0) + 38.0) * t) * math.exp(-t * 9.5)
        crunch = rng.uniform(-1.0, 1.0) * math.exp(-t * 16.0) * 0.65
        out[i] = math.tanh((thud + crunch) * 1.4) * 0.85
    return out


def gen_hk_police_siren(dur: float = 2.4) -> list[float]:
    """Authentic Hong Kong two-tone (660 Hz / 880 Hz) police siren."""
    n = int(SR * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        # 2 cycles per 2.4s (0.6s high, 0.6s low)
        step = (t % 1.2)
        freq = 880.0 if step < 0.6 else 660.0
        phase += TAU * freq / SR
        s = math.sin(phase) * 0.7 + math.sin(phase * 2.0) * 0.2 + math.sin(phase * 3.0) * 0.1
        out[i] = s * 0.58
    return out


def gen_ui_cash_chime(dur: float = 0.7) -> list[float]:
    n = int(SR * dur)
    out = [0.0] * n
    notes = [(0.0, 523.25), (0.09, 659.25), (0.18, 783.99), (0.27, 1046.50)]
    for i in range(n):
        t = i / SR
        val = 0.0
        for start, freq in notes:
            if t >= start:
                dt = t - start
                val += (math.sin(TAU * freq * dt) * 0.7 + math.sin(TAU * freq * 2.0 * dt) * 0.25) * math.exp(-dt * 8.5)
        out[i] = val * 0.42
    return out


def gen_ui_heist_alert(dur: float = 0.85) -> list[float]:
    n = int(SR * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        pulse = (1.0 if (t < 0.18 or 0.24 <= t < 0.45) else 0.0)
        freq = 440.0 if t < 0.22 else 587.33
        env = math.exp(-(t % 0.24) * 6.0)
        out[i] = (math.sin(TAU * freq * t) * 0.6 + math.sin(TAU * freq * 1.5 * t) * 0.3) * pulse * env * 0.55
    return out


def gen_harbour_night(dur: float = 6.0) -> list[float]:
    rng = random.Random(201)
    n = int(SR * dur)
    out = [0.0] * n
    lp1, lp2 = 0.0, 0.0
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        lp1 = 0.94 * lp1 + 0.06 * noise
        lp2 = 0.985 * lp2 + 0.015 * lp1
        swell = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(TAU * (1.0 / 3.0) * t))
        city_hum = 0.05 * math.sin(TAU * 55.0 * t) + 0.03 * math.sin(TAU * 110.0 * t)
        out[i] = lp2 * swell * 1.6 + city_hum
    return out


def gen_rain_loop(dur: float = 4.0) -> list[float]:
    rng = random.Random(202)
    n = int(SR * dur)
    out = [0.0] * n
    lp, prev = 0.0, 0.0
    for i in range(n):
        x = rng.uniform(-1.0, 1.0)
        lp = 0.72 * lp + 0.28 * x
        hp = lp - 0.85 * prev
        prev = lp
        out[i] = hp * 0.65
    seam = int(0.08 * SR)
    for k in range(seam):
        w = k / seam
        out[k] = out[k] * w + out[-seam + k] * (1.0 - w)
    return out


def gen_synth_radio(dur: float, bpm: float, root_hz: float, arp_ratios: list[float], lead_bright: float) -> list[float]:
    """Generate a seamless Hong Kong synthwave/outrun radio loop."""
    n = int(SR * dur)
    out = [0.0] * n
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0
    chord_roots = [1.0, 0.8909, 0.7937, 0.8909]  # i - VII - VI - VII minor outrun progression
    rng = random.Random(int(bpm))

    for i in range(n):
        t = i / SR
        bar_idx = int(t / bar_sec) % len(chord_roots)
        base_f = root_hz * chord_roots[bar_idx]

        # Driving 8th-note synthwave bass
        eighth_pos = (t % (beat_sec * 0.5)) / (beat_sec * 0.5)
        bass_env = math.exp(-eighth_pos * 4.5)
        bass = (math.sin(TAU * base_f * t) * 0.7 + math.sin(TAU * base_f * 2.0 * t) * 0.3) * bass_env * 0.42

        # Warm analog pad chord
        pad = (
            math.sin(TAU * (base_f * 2.0) * t) * 0.35
            + math.sin(TAU * (base_f * 2.378) * t) * 0.30
            + math.sin(TAU * (base_f * 2.996) * t) * 0.28
        ) * 0.22

        # 16th-note arpeggio lead
        sixteenth_idx = int(t / (beat_sec * 0.25))
        arp_pos = (t % (beat_sec * 0.25)) / (beat_sec * 0.25)
        arp_f = base_f * 4.0 * arp_ratios[sixteenth_idx % len(arp_ratios)]
        arp_env = math.exp(-arp_pos * 5.2)
        arp = math.tanh(math.sin(TAU * arp_f * t) * lead_bright) * arp_env * 0.24

        # Kick on every beat + crisp snare on 2 & 4
        beat_pos = (t % beat_sec) / beat_sec
        kick = math.sin(TAU * (110.0 * math.exp(-beat_pos * 12.0) + 46.0) * beat_pos * beat_sec) * math.exp(-beat_pos * 10.0) * 0.45
        beat_num = int(t / beat_sec) % 4
        snare = 0.0
        if beat_num in (1, 3):
            snare = rng.uniform(-1.0, 1.0) * math.exp(-beat_pos * 18.0) * 0.24

        out[i] = math.tanh((bass + pad + arp + kick + snare) * 1.15) * 0.72

    # Smooth 40ms loop seam crossfade
    seam = int(0.04 * SR)
    for k in range(seam):
        w = k / seam
        out[k] = out[k] * w + out[-seam + k] * (1.0 - w)
    return out


def gen_dispatch_clip(out_wav: Path, text: str, seed: int) -> None:
    """Synthesize radio-filtered HK police dispatch voice using macOS say + ffmpeg + VHF squelch."""
    out_wav.parent.mkdir(parents=True, exist_ok=True)
    say_bin = shutil.which("say")
    ffmpeg_bin = shutil.which("ffmpeg")
    voice_samples: list[float] = []

    if say_bin and ffmpeg_bin:
        with tempfile.TemporaryDirectory() as tmp:
            aiff_path = Path(tmp) / "raw.aiff"
            filt_path = Path(tmp) / "filtered.wav"
            cmd_say = [say_bin, "-v", "Daniel", "-o", str(aiff_path), text]
            proc = subprocess.run(cmd_say, capture_output=True)
            if proc.returncode != 0:
                subprocess.run([say_bin, "-o", str(aiff_path), text], check=True, capture_output=True)
            cmd_ff = [
                ffmpeg_bin,
                "-y",
                "-i",
                str(aiff_path),
                "-af",
                "highpass=f=420,lowpass=f=2850,acompressor=threshold=-18dB:ratio=4,volume=1.35",
                "-ar",
                str(SR),
                "-ac",
                "1",
                "-c:a",
                "pcm_s16le",
                str(filt_path),
            ]
            subprocess.run(cmd_ff, check=True, capture_output=True)
            voice_samples = read_wav_mono(filt_path)
    else:
        # Pure DSP fallback beep cadence if say/ffmpeg unavailable
        voice_samples = [math.sin(TAU * 720.0 * (i / SR)) * 0.2 for i in range(int(SR * 1.4))]

    # Wrap with crisp VHF squelch chirp + subtle radio static bed
    rng = random.Random(seed)
    lead_n = int(0.14 * SR)
    tail_n = int(0.12 * SR)
    total_n = lead_n + len(voice_samples) + tail_n
    out = [0.0] * total_n

    for i in range(lead_n):
        t = i / SR
        chirp = math.sin(TAU * 1750.0 * t) * 0.32 if t < 0.075 else 0.0
        out[i] = chirp + rng.uniform(-0.04, 0.04)

    for i, vs in enumerate(voice_samples):
        static = rng.uniform(-0.025, 0.025)
        out[lead_n + i] = max(-0.95, min(0.95, vs * 0.92 + static))

    for i in range(tail_n):
        t = i / SR
        chirp = math.sin(TAU * 1450.0 * t) * 0.26 if t < 0.06 else 0.0
        out[lead_n + len(voice_samples) + i] = chirp + rng.uniform(-0.03, 0.03)

    write_wav(out_wav, out)


def main() -> int:
    generated: list[Path] = []

    sfx_dir = AUDIO_ROOT / "sfx"
    amb_dir = AUDIO_ROOT / "ambience"
    rad_dir = AUDIO_ROOT / "radio"
    dsp_dir = AUDIO_ROOT / "dispatch"

    sfx_map = {
        sfx_dir / "engine_loop.wav": gen_engine_loop(),
        sfx_dir / "tire_screech.wav": gen_tire_screech(),
        sfx_dir / "nitro_whoosh.wav": gen_nitro_whoosh(),
        sfx_dir / "collision_impact.wav": gen_collision_impact(),
        sfx_dir / "hk_police_siren.wav": gen_hk_police_siren(),
        sfx_dir / "ui_cash_chime.wav": gen_ui_cash_chime(),
        sfx_dir / "ui_heist_alert.wav": gen_ui_heist_alert(),
        amb_dir / "harbour_night.wav": gen_harbour_night(),
        amb_dir / "rain_loop.wav": gen_rain_loop(),
        rad_dir / "radio_victoria_synth.wav": gen_synth_radio(12.0, 120.0, 65.41, [1.0, 1.189, 1.498, 2.0], 1.5),
        rad_dir / "radio_kowloon_midnight.wav": gen_synth_radio(12.0, 100.0, 55.00, [1.0, 1.335, 1.498, 1.782], 1.1),
        rad_dir / "radio_peak_drift_fm.wav": gen_synth_radio(12.0, 136.0, 73.42, [1.0, 1.498, 1.782, 2.0], 1.9),
    }

    for p, buf in sfx_map.items():
        write_wav(p, buf)
        generated.append(p)

    dispatch_lines = {
        "dispatch_star_1.wav": "Control to patrol units, suspect spotted, one star alert.",
        "dispatch_star_2.wav": "All nearby cruisers, active pursuit, initiate flanking maneuvers.",
        "dispatch_star_3.wav": "Tactical units deployed, highway containment across North Shore.",
        "dispatch_star_4.wav": "Attention all units, Island lockdown, pursuit helicopter airborne.",
        "dispatch_star_5.wav": "Code red maximum heat, full Hong Kong Island encirclement.",
        "dispatch_district_central.wav": "Suspect heading through Central waterfront.",
        "dispatch_district_wan_chai.wav": "Units converge on Wan Chai neon district.",
        "dispatch_district_causeway_bay.wav": "Pursuit entering Causeway Bay.",
        "dispatch_district_victoria_peak.wav": "Suspect ascending Victoria Peak switchbacks.",
    }
    for idx, (fname, line) in enumerate(dispatch_lines.items()):
        p = dsp_dir / fname
        gen_dispatch_clip(p, line, seed=300 + idx)
        generated.append(p)

    total_kb = sum(p.stat().st_size for p in generated) / 1024.0
    print(f"Generated {len(generated)} WAV assets ({total_kb:.1f} KB total) in {AUDIO_ROOT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
