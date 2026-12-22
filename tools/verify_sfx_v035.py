#!/usr/bin/env python3
"""v0.3.5 audio QA: verify gentle splish-splash WAVs (and the retired river_ambience)
are 16-bit PCM, unclipped, DC-free, click-free at both ends, and free of harsh
>2.5 kHz static or <180 Hz rumble."""
import os
import wave
import numpy as np

D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sfx")
FILES = ["gentle_splish_1.wav", "gentle_splish_2.wav", "gentle_splash_1.wav", "gentle_splash_2.wav", "river_ambience.wav"]
ok = True
for nm in FILES:
    w = wave.open(os.path.join(D, nm))
    n = w.getnframes()
    sr = w.getframerate()
    x = np.frombuffer(w.readframes(n), dtype="<i2").astype(float) / 32767.0
    X = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(n, 1.0 / sr)
    tot = max(X.sum(), 1e-20)
    lo = 100.0 * X[f < 180].sum() / tot if x.any() else 0.0
    hi = 100.0 * X[f >= 2500].sum() / tot if x.any() else 0.0
    peak = float(np.abs(x).max())
    dc = float(x.mean())
    checks = {
        "16-bit": w.getsampwidth() == 2,
        "mono": w.getnchannels() == 1,
        "no-clip": peak < 0.85,
        "dc~0": abs(dc) < 0.002,
        "start==0": x[0] == 0.0,
        "end==0": x[-1] == 0.0,
        "low<180Hz<2%": lo < 2.0,
        "high>2.5kHz<2%": hi < 2.0,
    }
    if nm != "river_ambience.wav":
        checks["duration 0.2-0.48s"] = 0.2 <= n / sr <= 0.48
        checks["audible peak>0.3"] = peak > 0.3
    good = all(checks.values())
    ok = ok and good
    print(f"{'PASS' if good else 'FAIL'} {nm}: {sr} Hz, {n/sr:.2f}s, peak {peak:.3f}, dc {dc:+.5f}, "
          f"<180Hz {lo:.2f}%, >2.5kHz {hi:.2f}%  " + ", ".join(k for k, v in checks.items() if not v))
print("ALL PASS" if ok else "SOME FAILED")
raise SystemExit(0 if ok else 1)
