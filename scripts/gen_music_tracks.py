#!/usr/bin/env python3
"""Generate 8 real instrumental loop tracks (WAV 22050Hz mono 16-bit) for FLAREX music.
Procedural synthesis: kick/snare/hat drums + bass + chord pads + lead arps in distinct styles.
Output: /home/z/my-project/reelzo/assets/music/track_XX_<name>.wav
"""
import numpy as np, wave, os

SR = 22050
OUT = "/home/z/my-project/reelzo/assets/music"
os.makedirs(OUT, exist_ok=True)

def note(freq, dur, vol=0.5, decay=2.0, shape="sine"):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    if shape == "sine":
        w = np.sin(2 * np.pi * freq * t)
    elif shape == "square":
        w = np.sign(np.sin(2 * np.pi * freq * t)) * 0.7
    elif shape == "saw":
        w = 2 * ((freq * t) % 1) - 1
    elif shape == "tri":
        w = 2 * np.abs(2 * ((freq * t) % 1) - 1) - 1
    env = np.exp(-decay * t)
    return w * env * vol

def kick(dur=0.28, vol=0.9):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 120 * np.exp(-t * 18) + 40
    w = np.sin(2 * np.pi * np.cumsum(f) / SR)
    return w * np.exp(-t * 12) * vol

def snare(dur=0.16, vol=0.5):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    noise = np.random.default_rng(7).uniform(-1, 1, len(t))
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30)
    return (noise * np.exp(-t * 22) * 0.7 + body) * vol

def hat(dur=0.05, vol=0.25):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    noise = np.random.default_rng(3).uniform(-1, 1, len(t))
    hp = noise - np.convolve(noise, np.ones(8) / 8, mode="same")
    return hp * np.exp(-t * 60) * vol

def bass(freq, dur, vol=0.55):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    w = np.sin(2 * np.pi * freq * t) + 0.4 * np.sin(4 * np.pi * freq * t) + 0.2 * np.sign(np.sin(2 * np.pi * freq * t))
    return w * np.exp(-t * 3.5) * vol

def pad(chord_freqs, dur, vol=0.16):
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    w = np.zeros(len(t))
    for f in chord_freqs:
        w += np.sin(2 * np.pi * f * t + np.random.default_rng(int(f)).uniform(0, 6))
        w += 0.3 * np.sin(4 * np.pi * f * t)
    attack = np.minimum(t / (dur * 0.25), 1)
    release = np.minimum((dur - t) / (dur * 0.3), 1)
    return w * attack * release * vol

N = {"C": 261.63, "C#": 277.18, "D": 293.66, "D#": 311.13, "E": 329.63, "F": 349.23,
     "F#": 369.99, "G": 392.00, "G#": 415.30, "A": 440.0, "A#": 466.16, "B": 493.88}
def freq(name, octave=4):
    return N[name] * (2 ** (octave - 4))

def mix_track(bars, bpm, drum, bassline, chords, lead=None, swing=0.0):
    beat = 60.0 / bpm
    bar_dur = beat * 4
    total = bars * bar_dur
    buf = np.zeros(int(SR * total) + SR)
    put = lambda sig, at: buf.__setitem__(
        slice(int(at * SR), min(int(at * SR) + len(sig), len(buf))),
        buf[int(at * SR):min(int(at * SR) + len(sig), len(buf))] + sig[: max(0, len(buf) - int(at * SR))])
    for b in range(bars):
        t0 = b * bar_dur
        # drums
        for step, pat in drum.items():
            at = t0 + step * beat + (swing * beat * 0.5 if step % 2 else 0)
            if pat == "k": put(kick(), at)
            elif pat == "s": put(snare(), at)
            elif pat == "h": put(hat(), at)
            elif pat == "o": put(hat(0.12, 0.3), at)
        # bass
        for step, semis in bassline.items():
            if semis is None: continue
            ch_items = list(chords.values())
            chord0 = ch_items[b % len(ch_items)]
            nm, oc = chord0[0]
            f = freq(nm, oc - 1) * (2 ** (semis / 12.0))
            put(bass(f, beat * 0.9), t0 + step * beat)
        # pads (whole bar)
        ch = chords.get(b % max(1, len(chords)) if isinstance(chords, dict) else 0)
        return_chords = chords
        # chords: dict bar_index -> (list of (name,oct)) ; reuse per 4 bars
        for bf, chord in (return_chords.items() if isinstance(return_chords, dict) else []):
            if bf == b % len(return_chords):
                sig = pad([freq(n, o) for n, o in chord], bar_dur)
                put(sig, t0)
        # lead
        if lead:
            for step, seq in lead.items():
                for k, (nm, oc, ln) in enumerate(seq):
                    if nm is None: continue
                    put(note(freq(nm, oc), beat * ln, 0.22, 1.5, "tri"), t0 + step * beat + k * 0.001)
    # normalize + fade
    buf = buf[: int(SR * total)]
    m = np.max(np.abs(buf)) or 1.0
    buf = buf / m * 0.82
    fade = int(SR * 0.8)
    buf[-fade:] *= np.linspace(1, 0, fade)
    buf[: int(SR * 0.05)] *= np.linspace(0, 1, int(SR * 0.05))
    return buf

def save(name, buf):
    path = os.path.join(OUT, name)
    with wave.open(path, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((buf * 32767).astype(np.int16).tobytes())
    print(f"{name}: {os.path.getsize(path)/1e6:.1f}MB")

# ---- 1. Neon Drive (synthwave, 110bpm, Am) ----
dr = {0: "k", 0.5: "h", 1: "s", 1.5: "h", 2: "k", 2.5: "h", 3: "s", 3.5: "h"}
bl = {0: 0, 0.75: 0, 1.5: 3, 2: 0, 2.75: -2, 3.5: 3}
ch = {0: [("A", 3), ("C", 4), ("E", 4)], 1: [("F", 3), ("A", 3), ("C", 4)],
      2: [("C", 3), ("E", 4), ("G", 4)], 3: [("G", 3), ("B", 3), ("D", 4)]}
ld = {0.0: [("E", 5, 1)], 1.0: [("C", 5, 1)], 2.0: [("A", 4, 1), ("B", 4, 1)], 3.0: [("G", 4, 2)]}
save("track_01_neon_drive.wav", mix_track(16, 110, dr, bl, ch, ld))

# ---- 2. Mumbai Nights (lofi, 82bpm, Dm) ----
dr = {0: "k", 0.75: "h", 1: "s", 1.75: "h", 2: "k", 2.5: "k", 3: "s", 3.5: "h"}
bl = {0: 0, 1: 0, 2: 5, 3: 3}
ch = {0: [("D", 3), ("F", 3), ("A", 3)], 1: [("A#", 2), ("D", 3), ("F", 3)],
      2: [("G", 2), ("A#", 3), ("D", 4)], 3: [("A", 2), ("C", 4), ("E", 4)]}
save("track_02_mumbai_nights.wav", mix_track(16, 82, dr, bl, ch, swing=0.18))

# ---- 3. Dhoom Beat (trap, 140bpm, Em) ----
dr = {0: "k", 0.5: "h", 0.75: "h", 1: "k", 1.5: "h", 2: "k", 2.25: "k", 2.5: "h", 3: "s", 3.5: "h", 3.75: "h"}
bl = {0: 0, 1.5: 0, 2: 0, 3.5: -3}
ch = {0: [("E", 2), ("G", 3), ("B", 3)], 1: [("E", 2), ("G", 3), ("B", 3)],
      2: [("C", 2), ("E", 3), ("G", 3)], 3: [("D", 2), ("F#", 3), ("A", 3)]}
save("track_03_dhoom_beat.wav", mix_track(16, 140, dr, bl, ch))

# ---- 4. Chandni Melody (romantic, 96bpm, C) ----
dr = {0: "k", 1: "h", 2: "s", 2.5: "h", 3: "h"}
bl = {0: 0, 1.5: 4, 2: 5, 3: 2}
ch = {0: [("C", 3), ("E", 3), ("G", 3)], 1: [("A", 2), ("C", 3), ("E", 3)],
      2: [("F", 2), ("A", 3), ("C", 4)], 3: [("G", 2), ("B", 3), ("D", 4)]}
ld = {0.0: [("E", 5, 2)], 2.0: [("D", 5, 1), ("C", 5, 1)], 3.0: [("G", 4, 1)]}
save("track_04_chandni_melody.wav", mix_track(16, 96, dr, bl, ch, ld))

# ---- 5. Stadium Anthem (EDM, 128bpm, F) ----
dr = {0: "k", 0.5: "h", 1: "k", 1.5: "h", 2: "k", 2.5: "h", 3: "s", 3.5: "h", 3.75: "o"}
bl = {0: 0, 0.5: 0, 1: 0, 1.5: 0, 2: 0, 2.5: 0, 3: 0, 3.5: 7}
ch = {0: [("F", 3), ("A", 3), ("C", 4)], 1: [("F", 3), ("A", 3), ("C", 4)],
      2: [("A#", 2), ("D", 4), ("F", 4)], 3: [("C", 3), ("E", 4), ("G", 4)]}
ld = {0.0: [("F", 5, 0.5), ("G", 5, 0.5)], 1.0: [("A", 5, 1)], 2.0: [("C", 6, 1)], 3.0: [("A", 5, 1)]}
save("track_05_stadium_anthem.wav", mix_track(16, 128, dr, bl, ch, ld))

# ---- 6. Retro Radio (funk, 104bpm, G) ----
dr = {0: "k", 0.75: "h", 1: "s", 1.5: "h", 2: "k", 2.25: "h", 3: "s", 3.5: "h"}
bl = {0: 0, 0.5: 7, 0.75: 0, 1.5: 5, 2: 0, 2.5: 7, 3: 10, 3.5: 12}
ch = {0: [("G", 3), ("B", 3), ("D", 4)], 1: [("E", 3), ("G", 3), ("B", 3)],
      2: [("C", 3), ("E", 3), ("G", 3)], 3: [("D", 3), ("F#", 3), ("A", 3)]}
save("track_06_retro_radio.wav", mix_track(16, 104, dr, bl, ch))

# ---- 7. Desi Bass (bhangra-fusion, 100bpm, Bm) ----
dr = {0: "k", 0.5: "h", 1: "k", 1.25: "k", 1.5: "h", 2: "s", 2.5: "h", 3: "k", 3.5: "h"}
bl = {0: 0, 0.75: 3, 1.5: 5, 2: 0, 2.75: 3, 3.5: 7}
ch = {0: [("B", 2), ("D", 4), ("F#", 4)], 1: [("G", 2), ("B", 3), ("D", 4)],
      2: [("A", 2), ("C#", 4), ("E", 4)], 3: [("F#", 2), ("A", 3), ("C#", 4)]}
ld = {0.0: [("B", 5, 0.5), ("A", 5, 0.5)], 1.0: [("F#", 5, 1)], 3.0: [("D", 5, 1)]}
save("track_07_desi_bass.wav", mix_track(16, 100, dr, bl, ch, ld))

# ---- 8. Cloud Chill (ambient, 76bpm, Am) ----
dr = {0: "k", 2: "s", 1: "h", 3: "h"}
bl = {0: 0, 2: 0}
ch = {0: [("A", 3), ("C", 4), ("E", 4)], 1: [("E", 3), ("B", 3), ("G", 4)],
      2: [("F", 3), ("C", 4), ("A", 4)], 3: [("G", 3), ("D", 4), ("B", 4)]}
ld = {0.5: [("E", 5, 2)], 2.5: [("C", 5, 2)]}
save("track_08_cloud_chill.wav", mix_track(16, 76, dr, bl, ch, ld))

print("DONE — 8 tracks")

# ---- 9. Rainy Lofi (mu3 Brishti Hote Chai): soft rain + lofi chords ----
def rain(dur, vol=0.30, seed=11):
    rng = np.random.default_rng(seed)
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    noise = rng.uniform(-1, 1, len(t))
    # lowpass-ish: moving average twice
    lp = np.convolve(noise, np.ones(12) / 12, mode="same")
    lp = np.convolve(lp, np.ones(6) / 6, mode="same")
    # gentle amplitude wobble
    wob = 0.8 + 0.2 * np.sin(2 * np.pi * 0.13 * t)
    return lp * wob * vol

def droplets(dur, n=42, seed=5, vol=0.18):
    rng = np.random.default_rng(seed)
    buf = np.zeros(int(SR * dur))
    for _ in range(n):
        at = rng.uniform(0, dur - 0.09)
        f0 = rng.uniform(900, 2400)
        tl = np.linspace(0, 0.09, int(SR * 0.09), endpoint=False)
        sig = np.sin(2 * np.pi * (f0 + 600 * np.exp(-tl * 40)) * tl) * np.exp(-tl * 45) * vol
        i = int(at * SR)
        buf[i:i + len(sig)] += sig[: max(0, len(buf) - i)]
    return buf

def track_09():
    dur = 40
    buf = rain(dur, 0.26) + droplets(dur, 50)
    beat = 60 / 72
    bars = 6
    chords = [[("D", 3), ("F", 3), ("A", 3)], [("A#", 2), ("D", 3), ("F", 3)],
              [("G", 2), ("A#", 3), ("D", 4)], [("A", 2), ("C", 4), ("E", 4)]]
    for b in range(bars):
        t0 = b * beat * 4
        chord = chords[b % 4]
        sig = pad([freq(nm, oc) for nm, oc in chord], beat * 4, 0.14)
        i = int(t0 * SR)
        buf[i:i + len(sig)] += sig[: max(0, len(buf) - i)]
        kb = bass(freq(chord[0][0], chord[0][1] - 1), beat * 3, 0.32)
        j = int((t0 + beat * 0.5) * SR)
        buf[j:j + len(kb)] += kb[: max(0, len(buf) - j)]
    return buf

def track_10():
    dur = 38
    return rain(dur, 0.34, seed=23) + droplets(dur, 70, seed=9, vol=0.2)

save("track_09_rainy_lofi.wav", track_09())
save("track_10_rainy_asmr.wav", track_10())

# ---- ringtone: 2.4s pleasant dual-tone loop ----
def ringtone():
    dur = 2.4
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros(len(t))
    for (f1, f2), t0 in [((784, 988), 0.0), ((698, 880), 0.5), ((784, 988), 1.0), ((698, 880), 1.5)]:
        seg = np.zeros(len(t))
        i = int(t0 * SR); j = int((t0 + 0.42) * SR)
        tl = t[: j - i]
        seg[: j - i] = (np.sin(2 * np.pi * f1 * tl) + np.sin(2 * np.pi * f2 * tl)) / 2
        env = np.minimum(1, np.minimum(tl / 0.03, (0.42 - tl) / 0.06).clip(0, 1))
        seg[: j - i] *= env
        sig += seg
    return sig * 0.5

save("ring_flarex.wav", ringtone())
print("EXTRA DONE")
