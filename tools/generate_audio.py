"""Procedural audio generator for IRONLINE. No external samples are used."""
from __future__ import annotations

import math
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
RNG = np.random.default_rng(12017)


def t(duration: float) -> np.ndarray:
    return np.arange(int(SR * duration), dtype=np.float64) / SR


def spectral_gate(x: np.ndarray, low: float, high: float, softness: float = 0.25) -> np.ndarray:
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    lo = 1.0 / (1.0 + np.exp(-(f - low) / max(1.0, low * softness)))
    hi = 1.0 / (1.0 + np.exp((f - high) / max(1.0, high * softness)))
    return np.fft.irfft(spec * lo * hi, n=len(x))


def fade(x: np.ndarray, attack: float = 0.003, release: float = 0.02) -> np.ndarray:
    n = len(x)
    a = min(n // 2, max(1, int(attack * SR)))
    r = min(n // 2, max(1, int(release * SR)))
    env = np.ones(n)
    env[:a] = np.linspace(0.0, 1.0, a) ** 0.7
    env[-r:] = np.linspace(1.0, 0.0, r) ** 1.3
    return x * env


def norm(x: np.ndarray, peak: float = 0.92) -> np.ndarray:
    m = float(np.max(np.abs(x))) or 1.0
    return (x / m * peak).astype(np.float64)


def save(name: str, x: np.ndarray, peak: float = 0.92) -> None:
    x = norm(x, peak)
    pcm = np.clip(x * 32767.0, -32768, 32767).astype("<i2")
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def noise(duration: float) -> np.ndarray:
    return RNG.standard_normal(int(SR * duration))


def gun_shot(duration: float, body_freq: float, crack: float, tail: float, low: float, high: float) -> np.ndarray:
    tt = t(duration)
    transient = spectral_gate(noise(duration), 900, 9000) * np.exp(-tt * (45.0 / crack))
    body = spectral_gate(noise(duration), 120, 1400) * np.exp(-tt * 18.0)
    thump = np.sin(2.0 * np.pi * (body_freq * tt + (body_freq * 0.7) * (1 - np.exp(-tt * 18.0)) / 18.0))
    thump *= np.exp(-tt * 22.0) * 1.25
    decay = np.exp(-tt * (5.0 / tail))
    rumble = spectral_gate(noise(duration), low, high) * decay * 0.6
    x = transient * 0.9 + body * 0.7 + thump + rumble
    x = np.tanh(x * 1.8) * 0.72
    return fade(x, 0.001, min(0.12, duration * 0.3))


def blip(freq: float, duration: float, decay: float = 18.0, harmonic: float = 0.25) -> np.ndarray:
    tt = t(duration)
    x = np.sin(2 * np.pi * freq * tt) + harmonic * np.sin(4 * np.pi * freq * tt)
    return fade(x * np.exp(-tt * decay), 0.002, duration * 0.4)


def make_all() -> None:
    save("rifle_shot.wav", gun_shot(0.55, 115.0, 0.075, 0.34, 45, 3600))
    save("lmg_shot.wav", gun_shot(0.68, 86.0, 0.065, 0.46, 34, 2600))
    save("dmr_shot.wav", gun_shot(0.7, 130.0, 0.05, 0.48, 50, 5000))
    save("pistol_shot.wav", gun_shot(0.36, 170.0, 0.045, 0.21, 80, 4500), 0.82)
    save("hull_hit.wav", gun_shot(0.7, 190.0, 0.035, 0.5, 160, 3200), 0.85)

    # Rocket motor and impact
    dur = 1.2
    tt = t(dur)
    whoosh = spectral_gate(noise(dur), 220, 3200) * (np.exp(-tt * 2.2) * (1 - np.exp(-tt * 40)))
    rumble = spectral_gate(noise(dur), 40, 420) * np.exp(-tt * 3.1)
    save("rocket_fire.wav", np.tanh((whoosh * 1.3 + rumble) * 1.6), 0.9)

    dur = 2.2
    tt = t(dur)
    crack = spectral_gate(noise(dur), 500, 7000) * np.exp(-tt * 22.0)
    body = spectral_gate(noise(dur), 55, 950) * np.exp(-tt * 4.3)
    sub = np.sin(2 * np.pi * (48 * tt + 22 * (1 - np.exp(-tt * 8)) / 8)) * np.exp(-tt * 4.5)
    debris = spectral_gate(noise(dur), 1100, 5500) * np.exp(-tt * 7.5) * (0.25 + 0.75 * np.abs(np.sin(tt * 23.0)))
    save("explosion.wav", np.tanh((crack + body * 1.5 + sub * 1.4 + debris * 0.28) * 1.7), 0.98)

    # Weapon handling
    dur = 0.17
    tt = t(dur)
    click = spectral_gate(noise(dur), 1400, 7000) * np.exp(-tt * 65)
    metal = np.sin(2 * np.pi * 820 * tt) * np.exp(-tt * 42) * 0.6
    save("reload_out.wav", fade(click + metal, 0.001, 0.03), 0.62)
    tt = t(0.2)
    click = spectral_gate(noise(0.2), 900, 5200) * np.exp(-tt * 52)
    metal = (np.sin(2 * np.pi * 510 * tt) + 0.5 * np.sin(2 * np.pi * 1280 * tt)) * np.exp(-tt * 35)
    save("reload_in.wav", fade(click + metal * 0.8, 0.001, 0.03), 0.7)
    save("dry_fire.wav", fade(spectral_gate(noise(0.12), 1800, 6800) * np.exp(-t(0.12) * 80), 0.001, 0.02), 0.4)
    save("weapon_switch.wav", fade(spectral_gate(noise(0.24), 500, 4200) * np.exp(-t(0.24) * 20), 0.005, 0.06), 0.42)
    save("hitmarker.wav", blip(1650, 0.09, 55, 0.3), 0.7)
    save("kill_confirm.wav", blip(880, 0.34, 11, 0.55), 0.6)
    save("headshot.wav", blip(1250, 0.42, 12, 0.7) + 0.4 * blip(1850, 0.42, 17), 0.68)
    save("ui_hover.wav", blip(420, 0.07, 46, 0.12), 0.28)
    save("ui_click.wav", blip(720, 0.12, 32, 0.28), 0.45)
    save("capture_tick.wav", blip(480, 0.16, 28, 0.18), 0.42)
    save("capture_complete.wav", blip(392, 0.8, 5, 0.35) + 0.5 * blip(587.33, 0.8, 6, 0.3) + 0.25 * blip(784, 0.8, 7, 0.2), 0.55)
    save("ticket_loss.wav", blip(155, 0.7, 6, 0.6), 0.55)
    save("deploy.wav", blip(330, 0.65, 5, 0.4) + 0.5 * blip(495, 0.65, 6, 0.3), 0.55)
    save("heal.wav", blip(523.25, 0.8, 4, 0.25) + 0.5 * blip(659.25, 0.8, 5, 0.2) + 0.25 * blip(783.99, 0.8, 6, 0.2), 0.5)
    save("rally.wav", blip(350, 0.6, 5, 0.4) + 0.55 * blip(700, 0.6, 7, 0.3), 0.55)
    save("radio_beep.wav", blip(1120, 0.14, 34, 0.15), 0.35)
    save("radio_beep_double.wav", np.concatenate([blip(1040, 0.12, 32, 0.1), np.zeros(int(0.06 * SR)), blip(1320, 0.14, 30, 0.1)]), 0.38)

    # Footsteps on packed earth / gravel
    for i, cutoff in enumerate((680, 840, 760, 920)):
        tt = t(0.22)
        n = spectral_gate(noise(0.22), 90, cutoff) * np.exp(-tt * 28.0) * (1 - np.exp(-tt * 75.0))
        crunch = spectral_gate(noise(0.22), 1300, 3600) * np.exp(-tt * 50) * 0.3
        save(f"footstep_{i + 1}.wav", fade(n + crunch, 0.012, 0.05), 0.38)

    # Flesh impact is a muted thud, useful for hit confirmation.
    tt = t(0.18)
    thud = np.sin(2 * np.pi * (95 * tt - 100 * tt * tt)) * np.exp(-tt * 30) + spectral_gate(noise(0.18), 250, 1400) * np.exp(-tt * 50) * 0.6
    save("hit_flesh.wav", fade(thud, 0.002, 0.04), 0.66)

    # Ambient wind bed: 24 seconds, band-limited, slowly modulated.
    dur = 24.0
    tt = t(dur)
    base = spectral_gate(noise(dur), 70, 850)
    whistle = spectral_gate(noise(dur), 800, 2100)
    slow = 0.45 + 0.25 * np.sin(2 * np.pi * tt / 12.0) + 0.12 * np.sin(2 * np.pi * tt / 5.3 + 1.2)
    x = base * slow + whistle * (0.16 + 0.08 * np.sin(2 * np.pi * tt / 8.0 + 0.6))
    # Equal-power crossfade for a seamless loop.
    xf = int(SR * 1.6)
    alpha = np.linspace(0, 1, xf)
    x[:xf] = x[:xf] * np.sqrt(alpha) + x[-xf:] * np.sqrt(1 - alpha)
    x = x[:-xf]
    save("ambient_wind.wav", x, 0.32)

    # Low engine growl bed for vehicles.
    dur = 2.0
    tt = t(dur)
    engine = sum((1.0 / h) * np.sin(2 * np.pi * 46.0 * h * tt + 0.15 * h * np.sin(2 * np.pi * 3.0 * tt)) for h in range(1, 9))
    engine = np.tanh(engine * 0.55 + spectral_gate(noise(dur), 80, 520) * 0.18)
    save("vehicle_engine.wav", fade(engine, 0.1, 0.1), 0.42)

    # Cinematic menu score, 40 seconds. Sparse minor-key pads and distant pulse.
    dur = 40.0
    tt = t(dur)
    chords = [
        (73.42, 110.0, 146.83, 174.61, 220.0),
        (58.27, 87.31, 116.54, 146.83, 174.61),
        (65.41, 98.0, 130.81, 164.81, 196.0),
        (55.0, 82.41, 110.0, 138.59, 164.81),
    ]
    music = np.zeros_like(tt)
    for i, chord in enumerate(chords):
        start = i * 10.0
        env = np.clip((tt - start + 1.6) / 2.6, 0, 1) * np.clip((start + 11.6 - tt) / 2.6, 0, 1)
        env = env * env * (3 - 2 * env)
        for fi, f in enumerate(chord):
            amp = 0.19 / (1 + fi * 0.22)
            music += amp * env * np.sin(2 * np.pi * f * tt + 0.35 * np.sin(2 * np.pi * 0.071 * tt + fi))
            music += amp * 0.28 * env * np.sin(2 * np.pi * f * 2.003 * tt + 0.2 * np.sin(2 * np.pi * 0.047 * tt + fi * 1.3))
            music += amp * 0.10 * env * np.sin(2 * np.pi * f * 3.997 * tt)
    # slow sub pulse every 2.5 s
    pulse_env = np.exp(-((tt % 2.5) * 3.2)) * (1 - np.exp(-(tt % 2.5) * 80))
    music += 0.24 * np.sin(2 * np.pi * 36.71 * tt) * pulse_env
    air = spectral_gate(noise(dur), 200, 1800) * (0.04 + 0.03 * np.sin(2 * np.pi * tt / 20.0))
    music += air
    xf = int(SR * 2.0)
    alpha = np.linspace(0, 1, xf)
    music[:xf] = music[:xf] * np.sqrt(alpha) + music[-xf:] * np.sqrt(1 - alpha)
    music = music[:-xf]
    save("music_menu.wav", music, 0.55)

    # Deployment tension bed, 24 seconds, tighter pulse and muted high strings.
    dur = 24.0
    tt = t(dur)
    bed = np.zeros_like(tt)
    for f, amp in ((55.0, 0.22), (82.41, 0.14), (110.0, 0.10), (130.81, 0.08), (329.63, 0.025)):
        bed += amp * np.sin(2 * np.pi * f * tt + 0.2 * np.sin(2 * np.pi * 0.0833 * tt))
    step = tt % 0.6667
    drum_env = np.exp(-step * 14.0)
    drum = np.sin(2 * np.pi * (58.0 * step + 38.0 * (1 - np.exp(-step * 18)) / 18)) * drum_env
    bed += drum * 0.48
    hat_env = np.exp(-(((tt + 0.3333) % 0.6667)) * 42.0)
    bed += spectral_gate(noise(dur), 2500, 6500) * hat_env * 0.045
    xf = int(SR * 1.2)
    alpha = np.linspace(0, 1, xf)
    bed[:xf] = bed[:xf] * np.sqrt(alpha) + bed[-xf:] * np.sqrt(1 - alpha)
    bed = bed[:-xf]
    save("music_deploy.wav", bed, 0.48)

    print(f"Generated {len(list(OUT.glob('*.wav')))} audio files in {OUT}")


if __name__ == "__main__":
    make_all()
