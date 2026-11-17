#!/usr/bin/env python3
"""
Generate minimalist, futuristic system lifecycle WAV assets for Hyprland.

Synthesizes 5 cohesive 48 kHz 16-bit stereo PCM WAV files in ~/.config/sounds/system/:
  - startup.wav   : Warm rising Dmaj9 chord bloom (system active)
  - login.wav     : Crisp ascending two-tone confirmation (session unlocked)
  - logout.wav    : Gentle descending two-tone disconnect (graceful exit)
  - shutdown.wav  : Grounding three-note descending cadence (power off)
  - restart.wav   : Recognizable dip-and-lift transition (reboot cycle)
"""

from __future__ import annotations

import math
import os
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 48000
LEAD_SILENCE_S = 0.04   # Allows idle PipeWire/Bluetooth sinks to wake cleanly
TRAIL_SILENCE_S = 0.15  # Allows PipeWire ringbuffer to drain before process exit
TARGET_PEAK = 0.24      # ~ -12.4 dBFS: gentle, refined, nighttime-safe level


def synth_note(
    buf_l: list[float],
    buf_r: list[float],
    freq: float,
    start_s: float,
    dur_s: float,
    amp: float,
    pan: float = 0.0,
    attack_s: float = 0.022,
    drift: float = 0.0,
) -> None:
    """Add a warm, stereo-shimmered soft synth chime note into L/R sample buffers."""
    start_idx = int((LEAD_SILENCE_S + start_s) * SAMPLE_RATE)
    n_samples = int(dur_s * SAMPLE_RATE)
    fade_out_s = min(0.08, dur_s * 0.25)

    # Constant-power stereo pan (-1.0 left .. +1.0 right)
    angle = (max(-1.0, min(1.0, pan)) + 1.0) * (math.pi / 4.0)
    gain_l = math.cos(angle)
    gain_r = math.sin(angle)

    phase_l = 0.0
    phase_r = 0.0
    # Slight stereo micro-detune gives organic spaciousness without harshness
    detune_hz = 0.45

    for i in range(n_samples):
        idx = start_idx + i
        if idx >= len(buf_l):
            break

        t = i / SAMPLE_RATE
        prog = t / dur_s

        # Smooth cosine attack to eliminate onset clicks
        if t < attack_s:
            att = 0.5 * (1.0 - math.cos(math.pi * (t / attack_s)))
        else:
            att = 1.0

        # Smooth exponential body decay + end cosine taper to zero
        decay = math.exp(-4.2 * prog)
        rem = dur_s - t
        if rem < fade_out_s:
            tail = 0.5 * (1.0 - math.cos(math.pi * (rem / fade_out_s)))
        else:
            tail = 1.0

        env = att * decay * tail

        # Optional subtle pitch drift (used gently on shutdown tail)
        f_inst = freq * (1.0 + drift * (prog * prog))
        phase_l += (2.0 * math.pi * (f_inst - detune_hz)) / SAMPLE_RATE
        phase_r += (2.0 * math.pi * (f_inst + detune_hz)) / SAMPLE_RATE

        # Soft additive voice: pure fundamental + faster-decaying warm 2nd & subtle 3rd
        h2_env = math.exp(-7.5 * prog)
        h3_env = math.exp(-11.0 * prog)

        sig_l = (
            math.sin(phase_l)
            + 0.14 * h2_env * math.sin(2.0 * phase_l)
            + 0.03 * h3_env * math.sin(3.0 * phase_l)
        )
        sig_r = (
            math.sin(phase_r)
            + 0.14 * h2_env * math.sin(2.0 * phase_r)
            + 0.03 * h3_env * math.sin(3.0 * phase_r)
        )

        buf_l[idx] += amp * env * gain_l * sig_l
        buf_r[idx] += amp * env * gain_r * sig_r


def render_wav(path: Path, audible_dur_s: float, notes: list[dict]) -> None:
    """Render a list of note definitions into a normalized 16-bit stereo WAV."""
    total_s = LEAD_SILENCE_S + audible_dur_s + TRAIL_SILENCE_S
    total_samples = int(total_s * SAMPLE_RATE)
    buf_l = [0.0] * total_samples
    buf_r = [0.0] * total_samples

    for n in notes:
        synth_note(buf_l, buf_r, **n)

    peak = max(max((abs(x) for x in buf_l), default=0.0), max((abs(x) for x in buf_r), default=0.0))
    scale = (TARGET_PEAK / peak) if peak > 1e-6 else 1.0

    pcm = bytearray()
    for l_val, r_val in zip(buf_l, buf_r):
        sl = max(-32767, min(32767, int(round(l_val * scale * 32767.0))))
        sr = max(-32767, min(32767, int(round(r_val * scale * 32767.0))))
        pcm.extend(struct.pack("<hh", sl, sr))

    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm)


def main() -> None:
    out_dir = Path(os.environ.get("HOME", "/home/delata")) / ".config/sounds/system"

    sounds = {
        # 1. Startup / Session Ready: Warm rising Dmaj9 bloom
        "startup.wav": (
            0.96,
            [
                {"freq": 293.66, "start_s": 0.00, "dur_s": 0.58, "amp": 0.42, "pan": -0.20, "attack_s": 0.025},
                {"freq": 440.00, "start_s": 0.11, "dur_s": 0.60, "amp": 0.46, "pan":  0.12, "attack_s": 0.022},
                {"freq": 659.25, "start_s": 0.22, "dur_s": 0.68, "amp": 0.42, "pan": -0.08, "attack_s": 0.020},
                {"freq": 739.99, "start_s": 0.31, "dur_s": 0.65, "amp": 0.28, "pan":  0.20, "attack_s": 0.024},
            ],
        ),
        # 2. Login: Subtle two-tone ascending confirmation
        "login.wav": (
            0.55,
            [
                {"freq": 440.00, "start_s": 0.00, "dur_s": 0.38, "amp": 0.42, "pan": -0.14, "attack_s": 0.018},
                {"freq": 739.99, "start_s": 0.09, "dur_s": 0.46, "amp": 0.45, "pan":  0.14, "attack_s": 0.018},
            ],
        ),
        # 3. Logout: Soft descending two-tone disconnect
        "logout.wav": (
            0.60,
            [
                {"freq": 659.25, "start_s": 0.00, "dur_s": 0.40, "amp": 0.40, "pan":  0.14, "attack_s": 0.018},
                {"freq": 440.00, "start_s": 0.12, "dur_s": 0.48, "amp": 0.42, "pan": -0.14, "attack_s": 0.020},
                {"freq": 293.66, "start_s": 0.12, "dur_s": 0.48, "amp": 0.16, "pan":  0.00, "attack_s": 0.024},
            ],
        ),
        # 4. Shutdown: Gentle grounding descending cadence
        "shutdown.wav": (
            0.98,
            [
                {"freq": 739.99, "start_s": 0.00, "dur_s": 0.42, "amp": 0.35, "pan":  0.16, "attack_s": 0.020},
                {"freq": 587.33, "start_s": 0.13, "dur_s": 0.46, "amp": 0.40, "pan": -0.10, "attack_s": 0.020},
                {"freq": 440.00, "start_s": 0.26, "dur_s": 0.56, "amp": 0.40, "pan":  0.08, "attack_s": 0.022},
                {"freq": 293.66, "start_s": 0.36, "dur_s": 0.62, "amp": 0.36, "pan":  0.00, "attack_s": 0.026, "drift": -0.015},
            ],
        ),
        # 5. Restart: Recognizable dip-and-lift transition
        "restart.wav": (
            0.80,
            [
                {"freq": 659.25, "start_s": 0.00, "dur_s": 0.36, "amp": 0.38, "pan": -0.16, "attack_s": 0.018},
                {"freq": 493.88, "start_s": 0.12, "dur_s": 0.36, "amp": 0.35, "pan":  0.04, "attack_s": 0.018},
                {"freq": 739.99, "start_s": 0.24, "dur_s": 0.56, "amp": 0.44, "pan":  0.16, "attack_s": 0.020},
            ],
        ),
    }

    for filename, (audible_s, notes) in sounds.items():
        out_path = out_dir / filename
        render_wav(out_path, audible_s, notes)
        print(f"Generated {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
