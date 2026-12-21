#!/usr/bin/env python3
"""Draws Kindling's app icon (Design/AppIcon.png, 1024x1024) from Ember's idle pixel art.
Run: python3 scripts/make-icon.py"""
import json, math, pathlib, struct, zlib
root = pathlib.Path(__file__).resolve().parent.parent
d = json.loads((root / "Design/ember-cozy.json").read_text())
ramp = {"A": "#B8321F", "B": "#E8532E", "C": "#FF9A3D", "D": "#FFD66B"}
fixed = {"O": "#2A1A1F", "E": "#1E1418", "W": "#FFFFFF", "M": "#5A1E1E", "K": "#FF7A8A"}
colors = {**fixed, **ramp, **{k: v for k, v in d.get("colors", {}).items()}}
def rgb(h): h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

N = 1024
img = [[(0, 0, 0, 0)] * N for _ in range(N)]
# Rounded-square tile with a warm night gradient, per macOS icon proportions.
m, r = 100, 185
top, bot = rgb("#3A1E2E"), rgb("#1B1220")
for y in range(m, N - m):
    t = (y - m) / (N - 2 * m)
    base = tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3))
    for x in range(m, N - m):
        cx = min(max(x, m + r), N - m - r); cy = min(max(y, m + r), N - m - r)
        dist = math.hypot(x - cx, y - cy)
        if dist > r + 0.5: continue
        a = 255 if dist < r - 0.5 else int(255 * (r + 0.5 - dist))
        # Warm glow behind Ember.
        g = max(0.0, 1 - math.hypot(x - 512, y - 560) / 380) ** 2
        c = tuple(min(255, int(base[i] + g * (rgb("#FF6A2A")[i] - base[i]) * 0.55)) for i in range(3))
        img[y][x] = c + (a,)

frame = d["frames"]["idle"]
s = 22
ox = (N - len(frame[0]) * s) // 2
oy = (N - len(frame) * s) // 2 - 20
for fy, row in enumerate(frame):
    for fx, ch in enumerate(row):
        if ch == "." or ch not in colors: continue
        c = rgb(colors[ch]) + (255,)
        for y in range(oy + fy * s, oy + (fy + 1) * s):
            for x in range(ox + fx * s, ox + (fx + 1) * s):
                img[y][x] = c

raw = b"".join(b"\x00" + bytes(v for p in row for v in p) for row in img)
def chunk(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
(root / "Design/AppIcon.png").write_bytes(png)
print("wrote Design/AppIcon.png")
