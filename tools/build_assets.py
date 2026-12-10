#!/usr/bin/env python3
"""
CLI Asset Pipeline for gd-godot-yard-rally:
  Race & UI SFX via NumPy DSP + SoX + FFmpeg:
    - sfx_checkpoint.ogg
    - sfx_miss.ogg
    - sfx_pickup.ogg
    - sfx_go.ogg
    - sfx_lap.ogg
    - sfx_finish.ogg
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "audio"
AUDIO_DIR.mkdir(parents=True, exist_ok=True)

_PKG_ROOT = ROOT.parents[4] / "packages" / "python" / "pypi-agentic-asset-pipeline"
if _PKG_ROOT.is_dir() and str(_PKG_ROOT) not in sys.path:
    sys.path.insert(0, str(_PKG_ROOT))

from agentic_asset_pipeline import save_dsp_ogg


def generate_sfx() -> None:
    if not shutil.which("ffmpeg"):
        print("Skipping SFX: ffmpeg missing")
        return

    sr = 44100

    def _save(name: str, samples: np.ndarray, sox_fx: list[str] | None = None) -> None:
        out = save_dsp_ogg(AUDIO_DIR / f"{name}.ogg", samples, sox_fx=sox_fx, sr=sr)
        print("  -> SFX:", out.name)

    # 1. Checkpoint passed (crisp high double-blip)
    t = np.linspace(0, 0.14, int(sr * 0.14), endpoint=False)
    f = np.where(t < 0.05, 740.0, 987.77)
    t_seg = np.where(t < 0.05, t, t - 0.05)
    sig = np.sin(2 * np.pi * f * t) * np.exp(-t_seg * 26.0) * 0.75
    _save("sfx_checkpoint", sig, ["reverb", "18", "35", "65"])

    # 2. Checkpoint missed (low warning buzz)
    t = np.linspace(0, 0.24, int(sr * 0.24), endpoint=False)
    sq = np.sign(np.sin(2 * np.pi * 185.0 * t)) * 0.45 + np.sin(2 * np.pi * 180.0 * t) * 0.45
    _save("sfx_miss", sq * np.exp(-t * 9.0) * 0.7, ["lowpass", "1200", "reverb", "20", "40", "70"])

    # 3. Pickup / Nitro collected (bright ascending powerup sweep)
    t = np.linspace(0, 0.24, int(sr * 0.24), endpoint=False)
    freq = 520.0 + 760.0 * (t / 0.24) ** 0.8
    sig = (np.sin(2 * np.pi * np.cumsum(freq) / sr) + 0.3 * np.sin(4 * np.pi * np.cumsum(freq) / sr)) * np.exp(-t * 10.0) * 0.75
    _save("sfx_pickup", sig, ["reverb", "25", "45", "80"])

    # 4. Race GO! (energetic arcade start horn / chord)
    t = np.linspace(0, 0.36, int(sr * 0.36), endpoint=False)
    sig = (np.sin(2 * np.pi * 659.25 * t) + 0.7 * np.sin(2 * np.pi * 987.77 * t) + 0.4 * np.sin(2 * np.pi * 1318.5 * t)) / 2.1
    env = np.minimum(t / 0.015, 1.0) * np.exp(-t * 6.5)
    _save("sfx_go", np.tanh(sig * 1.4) * env * 0.85, ["reverb", "30", "50", "85"])

    # 5. Lap completed (two-tone ascending bell)
    t = np.linspace(0, 0.28, int(sr * 0.28), endpoint=False)
    f = np.where(t < 0.10, 587.33, 880.0)
    t_seg = np.where(t < 0.10, t, t - 0.10)
    sig = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t)) * np.exp(-t_seg * 12.0) * 0.75
    _save("sfx_lap", sig, ["reverb", "30", "50", "80"])

    # 6. Race finish (checkered flag fanfare chord)
    t = np.linspace(0, 0.52, int(sr * 0.52), endpoint=False)
    chord = (
        np.sin(2 * np.pi * 523.25 * t)
        + np.sin(2 * np.pi * 659.25 * t)
        + np.sin(2 * np.pi * 783.99 * t)
        + 0.6 * np.sin(2 * np.pi * 1046.5 * t)
    ) / 3.6
    env = np.minimum(t / 0.02, 1.0) * np.exp(-t * 4.5)
    _save("sfx_finish", chord * env * 0.85, ["reverb", "40", "60", "90"])


if __name__ == "__main__":
    print("Building Yard Rally SFX assets...")
    generate_sfx()
    print("Done.")
