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
    rng = random.Random(3101)

    # 1. river_ambience.wav — natural rushing river water + gentle babble
    dur = 4.0
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    low = one_pole_lp(pn, 380.0)
    mid = bandpass(pn, 320.0, 1800.0)
    high = bandpass(pn, 1600.0, 4600.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        t = i / SR
        mod_m = 0.78 + 0.22 * math.sin(2.0 * math.pi * 0.65 * t + 0.4 * math.sin(2.0 * math.pi * 1.3 * t))
        mod_h = 0.65 + 0.35 * math.sin(2.0 * math.pi * 1.75 * t + 1.1)
        raw[i] = low[i] * 0.95 + mid[i] * 0.70 * mod_m + high[i] * 0.26 * mod_h
    for _ in range(28):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.04, 0.09), rng.uniform(360, 720), rng.uniform(760, 1250), rng.uniform(0.015, 0.035))
    write_wav("river_ambience.wav", make_seamless_loop(raw, 0.4), peak=0.72)

    # 2. rapids_roar.wav — frothy turbulent whitewater surge
    dur = 3.5
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    low = one_pole_lp(pn, 520.0)
    mid = bandpass(pn, 450.0, 2600.0)
    froth = bandpass(wn, 2000.0, 6500.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        t = i / SR
        surge = 0.76 + 0.24 * math.sin(2.0 * math.pi * 1.1 * t) * math.cos(2.0 * math.pi * 0.45 * t)
        raw[i] = (low[i] * 1.05 + mid[i] * 0.92 + froth[i] * 0.30) * surge
    write_wav("rapids_roar.wav", make_seamless_loop(raw, 0.4), peak=0.80)

    # 3. waterfall_roar.wav — deep thunderous cascading waterfall roar
    dur = 4.0
    n_raw = int((dur + 0.45) * SR)
    pn = pink_noise(n_raw, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n_raw)]
    sub = one_pole_lp(one_pole_lp(pn, 140.0), 160.0)
    body = bandpass(pn, 120.0, 950.0)
    spray = bandpass(wn, 1400.0, 5200.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        t = i / SR
        swell = 0.88 + 0.12 * math.sin(2.0 * math.pi * 0.5 * t)
        raw[i] = (sub[i] * 1.9 + body[i] * 1.05 + spray[i] * 0.28) * swell
    write_wav("waterfall_roar.wav", make_seamless_loop(raw, 0.45), peak=0.86)

    # 4. whirlpool_swirl.wav — swirling vortex rush with periodic rotational whoosh
    dur = 3.5
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    low = one_pole_lp(pn, 300.0)
    swirl = bandpass(pn, 260.0, 1650.0)
    hiss = bandpass(pn, 1400.0, 4200.0)
    raw = [0.0] * n_raw
    for i in range(n_raw):
        t = i / SR
        rot = 0.58 + 0.42 * math.sin(2.0 * math.pi * 1.45 * t)
        rot2 = 0.65 + 0.35 * math.sin(2.0 * math.pi * 2.9 * t + 0.8)
        raw[i] = low[i] * 1.15 + swirl[i] * 0.95 * rot + hiss[i] * 0.32 * rot2
    write_wav("whirlpool_swirl.wav", make_seamless_loop(raw, 0.4), peak=0.78)

    # 5. underwater_loop.wav — deep muffled watery rumble + rising bubble stream
    dur = 3.5
    n_raw = int((dur + 0.4) * SR)
    pn = pink_noise(n_raw, rng)
    muff = one_pole_lp(one_pole_lp(pn, 220.0), 260.0)
    raw = [muff[i] * 1.5 for i in range(n_raw)]
    for _ in range(36):
        add_bubble(raw, rng.uniform(0.05, dur), rng.uniform(0.05, 0.13), rng.uniform(180, 420), rng.uniform(480, 920), rng.uniform(0.03, 0.08))
    write_wav("underwater_loop.wav", make_seamless_loop(raw, 0.4), peak=0.78)


def gen_one_shots() -> None:
    rng = random.Random(3102)

    # 6. paddle_stroke.wav — crisp water dip & sweep
    n = int(0.32 * SR)
    pn = pink_noise(n, rng)
    mid = bandpass(pn, 260.0, 2200.0)
    hi = bandpass(pn, 1800.0, 5200.0)
    out = [0.0] * n
    for i in range(n):
        u = i / float(n)
        env = math.sin(min(u / 0.28, 1.0) * math.pi * 0.5) * math.exp(-u * 4.5)
        dip = math.sin(2.0 * math.pi * (145.0 - 55.0 * u) * (i / SR)) * math.exp(-u * 12.0) * 0.28
        out[i] = (mid[i] * 1.05 + hi[i] * 0.48) * env + dip
    write_wav("paddle_stroke.wav", out, peak=0.78)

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

    # 8-10. splash_small, splash_medium, splash_big
    for fname, dur, thump_f, thump_amp, body_cut, n_drops in [
        ("splash_small.wav", 0.55, 130.0, 0.32, 2600.0, 10),
        ("splash_medium.wav", 0.85, 105.0, 0.52, 2200.0, 18),
        ("splash_big.wav", 1.40, 78.0, 0.78, 1800.0, 28),
    ]:
        n = int(dur * SR)
        pn = pink_noise(n, rng)
        wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
        body = bandpass(pn, 140.0, body_cut)
        spray = bandpass(wn, 1600.0, 6200.0)
        out = [0.0] * n
        phase = 0.0
        for i in range(n):
            t = i / SR
            u = i / float(n)
            freq = thump_f * math.exp(-t * 9.0) + 32.0
            phase += 2.0 * math.pi * freq / SR
            thump = math.sin(phase) * math.exp(-t * 14.0) * thump_amp
            env_b = (1.0 - math.exp(-t * 55.0)) * math.exp(-u * 3.6)
            env_s = (1.0 - math.exp(-t * 28.0)) * math.exp(-u * 2.8)
            out[i] = thump + body[i] * env_b * 1.2 + spray[i] * env_s * 0.45
        for _ in range(n_drops):
            add_bubble(out, rng.uniform(0.06, dur * 0.75), rng.uniform(0.03, 0.07), rng.uniform(450, 950), rng.uniform(950, 1800), rng.uniform(0.02, 0.05))
        write_wav(fname, out, peak=0.88)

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

    # 13. capsize.wav — rolling hull dunk + heavy overturning splash + wet slosh
    n = int(1.35 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    low = one_pole_lp(pn, 340.0)
    mid = bandpass(pn, 250.0, 2400.0)
    hi = bandpass(wn, 1600.0, 5600.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = i / float(n)
        # Double-wave slosh as hull flips and rider splashes in
        f = 95.0 * math.exp(-t * 3.5) + 42.0
        phase += 2.0 * math.pi * f / SR
        hull_dunk = math.sin(phase) * math.exp(-t * 6.5) * 0.55
        slosh = (1.0 - math.exp(-t * 25.0)) * math.exp(-u * 2.4) * (0.75 + 0.25 * math.sin(2.0 * math.pi * 2.8 * t))
        out[i] = hull_dunk + (low[i] * 1.2 + mid[i] * 0.95 + hi[i] * 0.38) * slosh
    for _ in range(22):
        add_bubble(out, rng.uniform(0.15, 1.15), rng.uniform(0.05, 0.11), rng.uniform(240, 580), rng.uniform(620, 1300), rng.uniform(0.03, 0.07))
    write_wav("capsize.wav", out, peak=0.88)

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

    # 16. boat_bump.wav — wooden/hollow hull thud + water slap
    n = int(0.32 * SR)
    pn = pink_noise(n, rng)
    slap = bandpass(pn, 400.0, 2800.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        thud = (math.sin(2.0 * math.pi * 135.0 * t) + 0.5 * math.sin(2.0 * math.pi * 245.0 * t)) * math.exp(-t * 22.0)
        out[i] = thud * 0.70 + slap[i] * math.exp(-t * 16.0) * 0.65
    write_wav("boat_bump.wav", out, peak=0.84)

    # 17. boat_ram.wav — heavy crunch & resonant hull impact (Heavy Ram / big collision)
    n = int(0.55 * SR)
    pn = pink_noise(n, rng)
    wn = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    crunch = bandpass(wn, 220.0, 3200.0)
    slap = bandpass(pn, 140.0, 1600.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        thud = math.tanh((math.sin(2.0 * math.pi * 92.0 * t) + 0.6 * math.sin(2.0 * math.pi * 188.0 * t)) * 1.6) * math.exp(-t * 12.0)
        out[i] = thud * 0.75 + crunch[i] * math.exp(-t * 24.0) * 0.55 + slap[i] * math.exp(-t * 8.0) * 0.85
    write_wav("boat_ram.wav", out, peak=0.90)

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


if __name__ == "__main__":
    gen_loops()
    gen_one_shots()
    files = sorted(f for f in os.listdir(OUT_DIR) if f.endswith(".wav"))
    total_bytes = sum(os.path.getsize(os.path.join(OUT_DIR, f)) for f in files)
    print(f"Generated {len(files)} WAV files in {OUT_DIR} ({total_bytes / (1024*1024):.2f} MB total)")
