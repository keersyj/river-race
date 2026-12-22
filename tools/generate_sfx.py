#!/usr/bin/env python3
"""Procedural natural acoustic SFX generator for Keersy River Race v0.3.1.
Generates 27 crisp, organic 16-bit PCM 22050 Hz mono WAV files into assets/sfx/.
Uses filtered pink/brown/bandpass noise, resonant cavities, water bubbles, and
warm harmonic acoustic envelopes (zero harsh 8-bit square waves).
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sfx")


def write_wav(name: str, samples: list[float], peak: float = 0.88) -> str:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name)
    mx = max((abs(x) for x in samples), default=1.0)
    scale = (peak / mx) if mx > 1e-6 else 1.0
    data = bytearray()
    for x in samples:
        v = max(-1.0, min(1.0, x * scale))
        data.extend(struct.pack("<h", int(v * 32767.0)))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(data))
    return path


def one_pole_lp(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * max(cutoff_hz, 1.0))
    dt = 1.0 / SR
    a = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += a * (x - y)
        out[i] = y
    return out


def one_pole_hp(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * max(cutoff_hz, 1.0))
    dt = 1.0 / SR
    a = rc / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    prev_x = 0.0
    for i, x in enumerate(samples):
        y = a * (y + x - prev_x)
        prev_x = x
        out[i] = y
    return out


def bandpass(samples: list[float], lo_hz: float, hi_hz: float) -> list[float]:
    return one_pole_lp(one_pole_hp(samples, lo_hz), hi_hz)


def pink_noise(n: int, rng: random.Random) -> list[float]:
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    out = [0.0] * n
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        out[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11
        b6 = w * 0.115926
    return out


def make_seamless_loop(samples: list[float], fade_sec: float = 0.35) -> list[float]:
    fade_n = min(int(fade_sec * SR), len(samples) // 3)
    n = len(samples) - fade_n
    out = samples[:n]
    for i in range(fade_n):
        t = i / float(fade_n)
        # Equal-power crossfade tail into head for click-free looping
        w_head = math.sin(t * math.pi * 0.5)
        w_tail = math.cos(t * math.pi * 0.5)
        out[i] = out[i] * w_head + samples[n + i] * w_tail
    return out


def add_bubble(buf: list[float], start_s: float, dur_s: float, f0: float, f1: float, amp: float) -> None:
    i0 = int(start_s * SR)
    m = int(dur_s * SR)
    phase = 0.0
    for k in range(m):
        idx = i0 + k
        if idx >= len(buf):
            break
        u = k / float(max(m - 1, 1))
        freq = f0 + (f1 - f0) * (u ** 1.4)
        phase += 2.0 * math.pi * freq / SR
        env = math.sin(u * math.pi) ** 1.3
        buf[idx] += math.sin(phase) * env * amp


def gen_loops() -> None:
    rng = random.Random(3201)

    # 1. river_ambience.wav — soft, airy, gentle babbling stream (ZERO low-end diesel growl!)
    dur = 4.2
    n_raw = int((dur + 0.45) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    # Double high-pass above ~520 Hz so zero 50-250 Hz chug or rumble remains
    silky = one_pole_hp(bandpass(pn, 650.0, 3400.0), 520.0)
    air = one_pole_hp(bandpass(wn, 1400.0, 5200.0), 900.0)
    # Very slow, non-periodic-feeling organic drift from filtered noise (no rhythmic LFO throb)
    drift = one_pole_lp(pink_noise(n_raw, rng), 0.7)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        d = 0.88 + 0.16 * max(-1.0, min(1.0, drift[i] * 2.5))
        raw[i] = (silky[i] * 0.88 + air[i] * 0.34) * d
    # Delicate sparkling water-lap micro-ripples & tiny babble droplets
    for _ in range(42):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.03, 0.065), rng.uniform(620, 1250), rng.uniform(1150, 2200), rng.uniform(0.010, 0.026))
    raw = one_pole_hp(raw, 480.0)
    write_wav("river_ambience.wav", make_seamless_loop(raw, 0.45), peak=0.58)

    # 2. rapids_roar.wav — bright, frothy, bubbly whitewater surge (no low-end chug)
    dur = 3.6
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    body = one_pole_hp(bandpass(pn, 420.0, 2600.0), 340.0)
    froth = bandpass(wn, 1800.0, 6800.0)
    drift = one_pole_lp(pink_noise(n_raw, rng), 1.2)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        d = 0.86 + 0.18 * max(-1.0, min(1.0, drift[i] * 2.4))
        raw[i] = (body[i] * 0.92 + froth[i] * 0.56) * d
    for _ in range(28):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.035, 0.07), rng.uniform(520, 1050), rng.uniform(1000, 1950), rng.uniform(0.016, 0.036))
    write_wav("rapids_roar.wav", make_seamless_loop(raw, 0.4), peak=0.76)

    # 3. waterfall_roar.wav — clear, unmistakable foaming cascading waterfall (bright 1-7 kHz spray + smooth rushing body)
    dur = 4.0
    n_raw = int((dur + 0.45) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    rush = one_pole_hp(bandpass(pn, 320.0, 1800.0), 260.0)
    cascade = bandpass(wn, 1100.0, 5200.0)
    mist_spray = bandpass(wn, 2800.0, 7400.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        raw[i] = rush[i] * 0.88 + cascade[i] * 0.82 + mist_spray[i] * 0.46
    for _ in range(36):
        add_bubble(raw, rng.uniform(0.04, dur), rng.uniform(0.025, 0.055), rng.uniform(700, 1400), rng.uniform(1350, 2600), rng.uniform(0.014, 0.032))
    write_wav("waterfall_roar.wav", make_seamless_loop(raw, 0.45), peak=0.90)

    # 4. whirlpool_swirl.wav — bright, watery vortex rush (smooth, zero diesel throb)
    dur = 3.5
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    swirl = one_pole_hp(bandpass(pn, 380.0, 2100.0), 320.0)
    hiss = bandpass(wn, 1600.0, 5600.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        t = i / SR
        rot = 0.78 + 0.22 * math.sin(2.0 * math.pi * 0.95 * t)
        raw[i] = swirl[i] * 0.95 * rot + hiss[i] * 0.48 * (1.12 - 0.18 * rot)
    for _ in range(24):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.04, 0.08), rng.uniform(420, 860), rng.uniform(900, 1650), rng.uniform(0.020, 0.042))
    write_wav("whirlpool_swirl.wav", make_seamless_loop(raw, 0.4), peak=0.76)

    # 5. underwater_loop.wav — soft muffled watery stillness + rising bubble stream
    dur = 3.5
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    muff = bandpass(pn, 110.0, 320.0)
    raw = [muff[i] * 1.15 for i in range(n_raw)]
    for _ in range(38):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.05, 0.13), rng.uniform(220, 460), rng.uniform(520, 980), rng.uniform(0.035, 0.085))
    write_wav("underwater_loop.wav", make_seamless_loop(raw, 0.4), peak=0.74)


def gen_one_shots() -> None:
    rng = random.Random(3102)

    # 6. paddle_stroke.wav — gentle, crisp, light watery "splish / splash"
    n = int(0.28 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    mid = one_pole_hp(bandpass(pn, 520.0, 2600.0), 420.0)
    sparkle = bandpass(wn, 1900.0, 6200.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        u = i / float(n)
        # Soft blade-entry splish followed by airy sweep
        env = math.sin(min(u / 0.22, 1.0) * math.pi * 0.5) * math.exp(-u * 5.2)
        out[i] = (mid[i] * 0.95 + sparkle[i] * 0.58) * env
    # 4 delicate watery droplet chirps for unmistakable "splish" character
    add_bubble(out, 0.015, 0.040, 540.0, 1180.0, 0.065)
    add_bubble(out, 0.055, 0.038, 720.0, 1480.0, 0.052)
    add_bubble(out, 0.095, 0.035, 860.0, 1650.0, 0.036)
    add_bubble(out, 0.135, 0.030, 980.0, 1850.0, 0.025)
    write_wav("paddle_stroke.wav", out, peak=0.72)

    # 7. jump_hop.wav — quick water-lift whoosh & light spray
    n = int(0.38 * SR)
    pn = pink_noise(n, rng)
    sw = bandpass(pn, 380.0, 3200.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        u = i / float(n)
        freq = 160.0 + 340.0 * (u ** 0.7)
        phase += 2.0 * math.pi * freq / SR
        env = (u ** 0.4) * math.exp(-u * 5.2)
        out[i] = sw[i] * env * 1.1 + math.sin(phase) * math.exp(-u * 7.5) * 0.22
    write_wav("jump_hop.wav", out, peak=0.80)

    # 8-10. splash_small, splash_medium, splash_big — crisp wet water-slap + bright spray hiss + sparkling droplet plops
    for fname, dur, slap_amp, body_cut, n_drops in [
        ("splash_small.wav", 0.52, 0.34, 3400.0, 16),
        ("splash_medium.wav", 0.82, 0.48, 3000.0, 26),
        ("splash_big.wav", 1.35, 0.62, 2600.0, 42),
    ]:
        n = int(dur * SR)
        pn = pink_noise(n, rng)
        wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
        slap = bandpass(wn, 600.0, 4800.0)
        body = one_pole_hp(bandpass(pn, 320.0, body_cut), 260.0)
        spray = bandpass(wn, 1500.0, 7800.0)
        out = [0.0] * n
        phase = 0.0
        for i in range(n):
            t = i / SR
            u = i / float(n)
            freq = 210.0 * math.exp(-t * 14.0) + 65.0
            phase += 2.0 * math.pi * freq / SR
            plunge = math.sin(phase) * math.exp(-t * 18.0) * slap_amp * 0.55
            env_slap = math.exp(-t * 28.0)
            env_b = (1.0 - math.exp(-t * 65.0)) * math.exp(-u * 3.5)
            env_s = (1.0 - math.exp(-t * 40.0)) * math.exp(-u * 2.5)
            out[i] = plunge + slap[i] * env_slap * slap_amp * 1.45 + body[i] * env_b * 1.15 + spray[i] * env_s * 0.88
        for _ in range(n_drops):
            add_bubble(out, rng.uniform(0.03, dur * 0.78), rng.uniform(0.025, 0.06), rng.uniform(520, 1150), rng.uniform(1150, 2350), rng.uniform(0.035, 0.075))
        write_wav(fname, out, peak=0.92)

    # 11. dive_plunge.wav — deep resonant plunge + bubble burst
    n = int(0.75 * SR)
    pn = pink_noise(n, rng)
    low = one_pole_lp(pn, 420.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = i / float(n)
        freq = 165.0 * math.exp(-t * 4.5) + 48.0
        phase += 2.0 * math.pi * freq / SR
        out[i] = math.sin(phase) * math.exp(-t * 5.5) * 0.65 + low[i] * (1.0 - math.exp(-t * 30.0)) * math.exp(-u * 3.2) * 1.3
    for _ in range(18):
        add_bubble(out, rng.uniform(0.08, 0.62), rng.uniform(0.04, 0.10), rng.uniform(220, 480), rng.uniform(560, 1100), rng.uniform(0.04, 0.09))
    write_wav("dive_plunge.wav", out, peak=0.86)

    # 12. dive_surface.wav — bright water-break splash
    n = int(0.55 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    mid = bandpass(pn, 350.0, 3400.0)
    hi = bandpass(wn, 2000.0, 6800.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        u = i / float(n)
        env = (1.0 - math.exp(-t * 45.0)) * math.exp(-u * 4.0)
        out[i] = (mid[i] * 1.0 + hi[i] * 0.55) * env
    for _ in range(10):
        add_bubble(out, rng.uniform(0.02, 0.35), 0.045, rng.uniform(500, 900), rng.uniform(1100, 1900), 0.04)
    write_wav("dive_surface.wav", out, peak=0.84)

    # 13. capsize.wav — big wet overturning splash + sparkling slosh & bubbles
    n = int(1.30 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    slap = bandpass(wn, 500.0, 4400.0)
    mid = one_pole_hp(bandpass(pn, 320.0, 2800.0), 260.0)
    hi = bandpass(wn, 1600.0, 7400.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = i / float(n)
        f = 150.0 * math.exp(-t * 6.0) + 58.0
        phase += 2.0 * math.pi * f / SR
        hull_dunk = math.sin(phase) * math.exp(-t * 9.0) * 0.38
        slosh = (1.0 - math.exp(-t * 38.0)) * math.exp(-u * 2.5) * (0.78 + 0.22 * math.sin(2.0 * math.pi * 3.0 * t))
        out[i] = hull_dunk + slap[i] * math.exp(-t * 16.0) * 0.85 + (mid[i] * 1.15 + hi[i] * 0.78) * slosh
    for _ in range(34):
        add_bubble(out, rng.uniform(0.06, 1.12), rng.uniform(0.035, 0.085), rng.uniform(360, 820), rng.uniform(860, 1950), rng.uniform(0.035, 0.08))
    write_wav("capsize.wav", out, peak=0.92)

    # 14. climb_back.wav — wet scramble & hull thump when climbing back aboard
    n = int(0.70 * SR)
    pn = pink_noise(n, rng)
    mid = bandpass(pn, 300.0, 2600.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        u = i / float(n)
        # Two quick wet scrambles + upbeat wooden board thump at 0.38s
        s1 = math.exp(-((t - 0.12) / 0.10) ** 2)
        s2 = math.exp(-((t - 0.36) / 0.12) ** 2)
        thump = math.sin(2.0 * math.pi * 155.0 * max(t - 0.35, 0.0)) * math.exp(-max(t - 0.35, 0.0) * 18.0) if t > 0.35 else 0.0
        out[i] = mid[i] * (s1 * 0.9 + s2 * 1.1) + thump * 0.45
    write_wav("climb_back.wav", out, peak=0.82)

    # 15. mine_explode.wav — punchy blast boom + huge roaring water plume splash!
    n = int(1.50 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    boom_n = one_pole_lp(pn, 180.0)
    plume = bandpass(pn, 180.0, 2400.0)
    spray = bandpass(wn, 1800.0, 6500.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = i / float(n)
        f = 125.0 * math.exp(-t * 11.0) + 28.0
        phase += 2.0 * math.pi * f / SR
        sub_blast = math.tanh(math.sin(phase) * 2.2) * math.exp(-t * 5.8) * 0.85
        crack = wn[i] * math.exp(-t * 42.0) * 0.75
        water_plume = (plume[i] * 1.25 + spray[i] * 0.42) * (1.0 - math.exp(-t * 16.0)) * math.exp(-max(t - 0.12, 0.0) * 2.4)
        out[i] = sub_blast + crack + boom_n[i] * math.exp(-t * 3.8) * 1.3 + water_plume
    write_wav("mine_explode.wav", out, peak=0.92)

    # 16. boat_bump.wav — funny rubbery cartoon "BOING!" + crisp wet splash tail!
    n = int(0.58 * SR)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    spray = bandpass(wn, 1400.0, 6800.0)
    slap = bandpass(wn, 500.0, 3200.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        # Classic springy upward pitch-bent cartoon BOING with bouncy vibrato
        f_base = 155.0 + 235.0 * (1.0 - math.exp(-t * 9.5))
        vib = 1.0 + 0.16 * math.sin(2.0 * math.pi * 19.5 * t) * math.exp(-t * 3.8)
        phase += 2.0 * math.pi * (f_base * vib) / SR
        env_b = (1.0 - math.exp(-t * 120.0)) * math.exp(-t * 5.0)
        boing = (
            math.sin(phase) * 0.85
            + math.sin(2.0 * phase) * 0.42 * math.exp(-t * 3.0)
            + math.sin(3.0 * phase) * 0.24 * math.exp(-t * 5.0)
            + math.sin(4.0 * phase) * 0.12 * math.exp(-t * 7.0)
        ) * env_b
        wet = slap[i] * math.exp(-t * 22.0) * 0.45 + spray[i] * (1.0 - math.exp(-t * 45.0)) * math.exp(-t * 7.5) * 0.48
        out[i] = math.tanh(boing * 1.15) * 0.86 + wet
    for _ in range(10):
        add_bubble(out, rng.uniform(0.05, 0.36), rng.uniform(0.025, 0.05), rng.uniform(550, 1100), rng.uniform(1200, 2200), rng.uniform(0.03, 0.06))
    write_wav("boat_bump.wav", out, peak=0.94)

    # 17. boat_ram.wav — big, deep, hilarious heavy cartoon "B-B-BOING!!" + big wet splash!
    n = int(0.76 * SR)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    spray = bandpass(wn, 1200.0, 7200.0)
    slap = bandpass(wn, 420.0, 3400.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        f_base = 108.0 + 185.0 * (1.0 - math.exp(-t * 7.8))
        vib = 1.0 + 0.22 * math.sin(2.0 * math.pi * 14.5 * t) * math.exp(-t * 3.0)
        phase += 2.0 * math.pi * (f_base * vib) / SR
        env_b = (1.0 - math.exp(-t * 110.0)) * math.exp(-t * 3.8)
        boing = (
            math.sin(phase) * 0.90
            + math.sin(2.0 * phase) * 0.48 * math.exp(-t * 2.5)
            + math.sin(3.0 * phase) * 0.28 * math.exp(-t * 4.2)
            + math.sin(4.0 * phase) * 0.16 * math.exp(-t * 6.0)
        ) * env_b
        wet = slap[i] * math.exp(-t * 16.0) * 0.62 + spray[i] * (1.0 - math.exp(-t * 35.0)) * math.exp(-t * 5.2) * 0.65
        out[i] = math.tanh(boing * 1.25) * 0.88 + wet
    for _ in range(16):
        add_bubble(out, rng.uniform(0.06, 0.52), rng.uniform(0.03, 0.06), rng.uniform(480, 980), rng.uniform(1050, 2100), rng.uniform(0.04, 0.075))
    write_wav("boat_ram.wav", out, peak=0.95)

    # 17b. shallow_scrape.wav — gentle sandy/pebbly hull bottom drag + soft water lap
    n = int(0.45 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    grit = bandpass(wn, 900.0, 4200.0)
    sand = one_pole_hp(bandpass(pn, 450.0, 1800.0), 380.0)
    out = [0.0] * n
    for i in range(n):
        u = i / float(n)
        env = math.sin(u * math.pi) ** 0.8
        # Subtle pebbly grain modulation
        grain = 0.72 + 0.28 * math.sin(2.0 * math.pi * 24.0 * (i / SR) + 1.5 * math.sin(2.0 * math.pi * 7.0 * (i / SR)))
        out[i] = (sand[i] * 0.75 + grit[i] * 0.55 * grain) * env
    write_wav("shallow_scrape.wav", out, peak=0.66)

    # 18. boost_whoosh.wav — energetic hydro-surge whoosh
    n = int(0.85 * SR)
    pn = pink_noise(n, rng)
    lo = bandpass(pn, 220.0, 1400.0)
    hi = bandpass(pn, 1200.0, 4800.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = i / float(n)
        f = 180.0 + 420.0 * math.sin(min(u * 1.4, 1.0) * math.pi * 0.5)
        phase += 2.0 * math.pi * f / SR
        env = math.sin(min(u / 0.25, 1.0) * math.pi * 0.5) * math.exp(-max(u - 0.18, 0.0) * 3.4)
        out[i] = (lo[i] * 0.9 + hi[i] * (0.4 + 0.6 * u)) * env + math.sin(phase) * env * 0.16
    write_wav("boost_whoosh.wav", out, peak=0.84)

    # 19. hook_latch.wav — metallic grapple zip & clank
    n = int(0.45 * SR)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    zip_n = bandpass(wn, 1400.0, 5200.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        z = zip_n[i] * math.exp(-((t - 0.07) / 0.06) ** 2) * 0.55
        clank = 0.0
        if t >= 0.14:
            tc = t - 0.14
            clank = (math.sin(2.0 * math.pi * 880.0 * tc) * 0.45
                     + math.sin(2.0 * math.pi * 1340.0 * tc) * 0.35
                     + math.sin(2.0 * math.pi * 2180.0 * tc) * 0.25) * math.exp(-tc * 18.0)
        out[i] = z + clank
    write_wav("hook_latch.wav", out, peak=0.86)

    # 20. anchor_drop.wav — heavy iron chain rattle & deep water plunk
    n = int(0.75 * SR)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    pn = pink_noise(n, rng)
    rattle = bandpass(wn, 900.0, 4200.0)
    plunk_n = one_pole_lp(pn, 550.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        # Chain links rattling 0..0.32s
        links = max(0.0, math.sin(2.0 * math.pi * 22.0 * t)) * math.exp(-t * 5.5) if t < 0.36 else 0.0
        # Deep water plunk at 0.26s
        plunk = 0.0
        if t >= 0.26:
            tp = t - 0.26
            f = 150.0 * math.exp(-tp * 8.0) + 52.0
            phase += 2.0 * math.pi * f / SR
            plunk = math.sin(phase) * math.exp(-tp * 7.5) * 0.7 + plunk_n[i] * math.exp(-tp * 5.5) * 0.9
        out[i] = rattle[i] * links * 0.65 + plunk
    write_wav("anchor_drop.wav", out, peak=0.86)

    # 21. unhook_clear.wav — crisp release pop & chime
    n = int(0.35 * SR)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        pop = math.sin(2.0 * math.pi * (320.0 + 520.0 * t) * t) * math.exp(-t * 24.0) * 0.65
        chime = (math.sin(2.0 * math.pi * 660.0 * t) + 0.5 * math.sin(2.0 * math.pi * 990.0 * t)) * math.exp(-t * 10.0) * 0.45
        out[i] = pop + chime
    write_wav("unhook_clear.wav", out, peak=0.82)

    # 22-24. Warm pleasant arcade chimes: powerup_pickup, trick_land, dive_dodge
    def make_chime(fname: str, notes: list[tuple[float, float, float]], dur: float) -> None:
        n = int(dur * SR)
        out = [0.0] * n
        for start_s, freq, amp in notes:
            i0 = int(start_s * SR)
            for i in range(i0, n):
                t = (i - i0) / SR
                env = (1.0 - math.exp(-t * 90.0)) * math.exp(-t * 7.5)
                sig = math.sin(2.0 * math.pi * freq * t) + 0.32 * math.sin(2.0 * math.pi * freq * 2.0 * t) + 0.12 * math.sin(2.0 * math.pi * freq * 3.0 * t)
                out[i] += sig * env * amp
        write_wav(fname, out, peak=0.80)

    make_chime("powerup_pickup.wav", [(0.0, 523.25, 0.55), (0.08, 659.25, 0.55), (0.16, 783.99, 0.65)], 0.48)
    make_chime("trick_land.wav", [(0.0, 587.33, 0.50), (0.07, 739.99, 0.55), (0.14, 880.00, 0.60), (0.21, 1174.66, 0.70)], 0.58)
    make_chime("dive_dodge.wav", [(0.0, 440.0, 0.50), (0.09, 659.25, 0.55), (0.18, 987.77, 0.70)], 0.55)

    # 25-27. countdown_beep, countdown_go, finish_fanfare
    make_chime("countdown_beep.wav", [(0.0, 440.0, 0.75)], 0.28)
    make_chime("countdown_go.wav", [(0.0, 523.25, 0.55), (0.0, 783.99, 0.55), (0.04, 1046.50, 0.75)], 0.55)
    make_chime("finish_fanfare.wav", [
        (0.00, 523.25, 0.55),
        (0.14, 659.25, 0.55),
        (0.28, 783.99, 0.60),
        (0.42, 1046.50, 0.78),
        (0.42, 659.25, 0.42),
        (0.42, 783.99, 0.42),
    ], 1.45)



# ==============================================================================
# v0.3.5 - Gentle discrete "splish... splash..." water laps (NO continuous noise!)
# ==============================================================================
# Real gentle water laps are mostly upward-chirping bubble/droplet plops (Minnaert
# bubble acoustics) plus a very brief, silky, band-limited water-lap whoosh.
# Every clip is short, fades cleanly 0 -> 0 at both ends, has no harsh >2.5 kHz
# hiss and no <180 Hz rumble, so it stays warm and pleasant on a phone speaker.


def _raised_cosine_fade(samples: list[float], fade_in_s: float, fade_out_s: float) -> list[float]:
    n = len(samples)
    fi = max(1, min(int(fade_in_s * SR), n // 2))
    fo = max(1, min(int(fade_out_s * SR), n // 2))
    out = list(samples)
    for i in range(fi):
        out[i] *= 0.5 - 0.5 * math.cos(math.pi * i / fi)
    for i in range(fo):
        out[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / fo)
    out[0] = 0.0
    out[-1] = 0.0
    return out


def _soft_band(samples: list[float], lo_hz: float, hi_hz: float) -> list[float]:
    # Cascaded one-pole filters -> gentle rolloff, no ringing.
    s = samples
    for _ in range(2):
        s = one_pole_hp(s, lo_hz)
    for _ in range(3):
        s = one_pole_lp(s, hi_hz)
    return s


def _lap_whoosh(buf: list[float], rng: random.Random, start_s: float, dur_s: float,
                lo_hz: float, hi_hz: float, amp: float, swell: float = 0.35) -> None:
    """Silky band-limited water-lap whoosh with a smooth raised-cosine swell envelope."""
    n = int(dur_s * SR)
    noise = _soft_band([rng.uniform(-1.0, 1.0) for _ in range(n)], lo_hz, hi_hz)
    i0 = int(start_s * SR)
    for k in range(n):
        idx = i0 + k
        if idx >= len(buf):
            break
        u = k / float(max(n - 1, 1))
        if u < swell:
            env = 0.5 - 0.5 * math.cos(math.pi * u / swell)
        else:
            env = 0.5 + 0.5 * math.cos(math.pi * (u - swell) / (1.0 - swell))
        buf[idx] += noise[k] * env * amp


def _plop(buf: list[float], start_s: float, dur_s: float, f0: float, f1: float, amp: float) -> None:
    """Upward-chirping sine bubble/droplet plop with a smooth Hann envelope."""
    i0 = int(start_s * SR)
    m = int(dur_s * SR)
    phase = 0.0
    for k in range(m):
        idx = i0 + k
        if idx >= len(buf):
            break
        u = k / float(max(m - 1, 1))
        freq = f0 + (f1 - f0) * (u ** 1.3)
        phase += 2.0 * math.pi * freq / SR
        env = math.sin(math.pi * u) ** 1.2
        buf[idx] += math.sin(phase) * env * amp


def _finish_gentle(name: str, buf: list[float], peak: float) -> None:
    buf = _soft_band(buf, 190.0, 2300.0)
    buf = _raised_cosine_fade(buf, 0.012, 0.05)
    mean = sum(buf) / max(len(buf), 1)
    buf = [x - mean for x in buf]
    buf = _raised_cosine_fade(buf, 0.006, 0.02)
    write_wav(name, buf, peak=peak)


def gen_gentle_laps() -> None:
    rng = random.Random(3505)

    # gentle_splish_1 - light single "splish": small lap + two rising droplet plops
    n = int(0.26 * SR)
    b = [0.0] * n
    _lap_whoosh(b, rng, 0.0, 0.22, 380.0, 1050.0, 0.55, 0.30)
    _plop(b, 0.012, 0.040, 450.0, 1050.0, 0.95)
    _plop(b, 0.070, 0.034, 620.0, 1250.0, 0.45)
    _finish_gentle("gentle_splish_1.wav", b, peak=0.50)

    # gentle_splish_2 - softer, lower "splish" with a tiny trailing droplet
    n = int(0.30 * SR)
    b = [0.0] * n
    _lap_whoosh(b, rng, 0.0, 0.26, 350.0, 950.0, 0.50, 0.34)
    _plop(b, 0.010, 0.046, 320.0, 780.0, 1.00)
    _plop(b, 0.085, 0.036, 520.0, 1100.0, 0.40)
    _plop(b, 0.140, 0.030, 700.0, 1300.0, 0.22)
    _finish_gentle("gentle_splish_2.wav", b, peak=0.48)

    # gentle_splash_1 - fuller "splash": broader lap + bubble plops
    n = int(0.40 * SR)
    b = [0.0] * n
    _lap_whoosh(b, rng, 0.0, 0.36, 350.0, 1100.0, 0.70, 0.28)
    _plop(b, 0.010, 0.052, 260.0, 620.0, 1.00)
    _plop(b, 0.060, 0.042, 430.0, 980.0, 0.62)
    _plop(b, 0.125, 0.036, 600.0, 1240.0, 0.38)
    _plop(b, 0.190, 0.032, 760.0, 1400.0, 0.22)
    _finish_gentle("gentle_splash_1.wav", b, peak=0.55)

    # gentle_splash_2 - rounded "splash" with a second smaller lap
    n = int(0.44 * SR)
    b = [0.0] * n
    _lap_whoosh(b, rng, 0.0, 0.30, 360.0, 1050.0, 0.62, 0.30)
    _lap_whoosh(b, rng, 0.17, 0.25, 380.0, 1000.0, 0.30, 0.35)
    _plop(b, 0.012, 0.055, 300.0, 720.0, 0.95)
    _plop(b, 0.075, 0.040, 480.0, 1040.0, 0.55)
    _plop(b, 0.185, 0.038, 560.0, 1180.0, 0.36)
    _finish_gentle("gentle_splash_2.wav", b, peak=0.53)

    # river_ambience.wav - v0.3.5: retired continuous noise drone. Kept on disk (asset
    # compatibility) as digital silence; sfx_manager.gd never plays it.
    write_wav("river_ambience.wav", [0.0] * int(1.0 * SR), peak=0.0)


if __name__ == "__main__":
    import sys
    if "--gentle-only" in sys.argv:
        # v0.3.5: only (re)generate the gentle splish-splash laps + silent river_ambience.
        gen_gentle_laps()
    else:
        gen_loops()
        gen_one_shots()
        gen_gentle_laps()
    files = sorted(f for f in os.listdir(OUT_DIR) if f.endswith(".wav"))
    total_bytes = sum(os.path.getsize(os.path.join(OUT_DIR, f)) for f in files)
    print(f"Generated {len(files)} WAV files in {OUT_DIR} ({total_bytes / (1024*1024):.2f} MB total)")
